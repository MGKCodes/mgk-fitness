/**
 * What the coach knows, read at request time.
 *
 * The rows are authored as files under `supabase/knowledge/` and synced into
 * `coach.knowledge`, so correcting a claim is a file edit and a sync rather
 * than a function deploy. Reading it here rather than taking it from the
 * request body is the same rule Lift's other inputs follow: the training log
 * and the memory are read as the caller and OVERWRITE whatever the client
 * sent, because prompt content a client supplies is prompt content a client
 * controls.
 *
 * **Absent is a normal state.** An empty table, a failed read or a timeout all
 * produce an empty string, and every surface that uses this treats guidance as
 * optional. The rules that are actually enforced live in the instructions and
 * in the app's validator; this makes the coach better informed, not correct.
 */

const READ_TIMEOUT_MS = 4000;

/** How much may reach a prompt that is given everything: guidance and the
 *  claims behind it. A ceiling so a runaway table cannot push the real context
 *  out of the window. It was 8,000 while there were nine documents; the
 *  twenty-four of December 2026 come to about 26,000, and what does not fit
 *  is dropped silently. `supabase/knowledge/sync_test.ts` fails when the files
 *  outgrow this, so the limit is raised on purpose or a document is cut. */
export const MAX_GUIDANCE_CHARS = 28000;

/**
 * How much reaches a conversation, where it is paid for on every turn.
 *
 * **Guidance only.** A claim is written for whoever maintains the guidance:
 * sample sizes, intervals, what would follow if it were wrong. A coach
 * mid-answer needs what to do and what to say, which is what a guidance
 * document is, and a quarter of the length.
 */
export const MAX_CHAT_GUIDANCE_CHARS = 8000;

export interface KnowledgeRow {
  id: string;
  kind: string;
  title: string;
  body: string;
}

/**
 * Rows to the block that goes in a system prompt.
 *
 * **Guidance first, whatever order the rows arrive in.** Guidance is what to
 * DO; a claim is the evidence behind it. When the limit bites, the citations
 * are what should go. The read asked for `kind.asc` and was documented as
 * guidance-first, but "claim" sorts before "guidance", so the claims led and
 * the guidance was what the limit would have cut: in December 2026 the nine
 * rows came to 7,775 of the 8,000 characters, one paragraph from dropping how
 * to prescribe sets and reps. Ordered here, where a test can see it.
 */
export function renderGuidance(
  rows: readonly KnowledgeRow[],
  limit: number = MAX_GUIDANCE_CHARS,
): string {
  const ordered = [
    ...rows.filter((r) => r.kind === "guidance"),
    ...rows.filter((r) => r.kind !== "guidance"),
  ];
  const out: string[] = [];
  let used = 0;
  for (const r of ordered) {
    const title = typeof r.title === "string" ? r.title.trim() : "";
    const body = typeof r.body === "string" ? r.body.trim() : "";
    if (!title || !body) continue;
    const block = `## ${title}\n${body}`;
    // Whole documents or nothing. Half a claim is worse than none of it: the
    // qualifications are usually in the second half, and the confident part is
    // usually the first.
    if (used + block.length > limit) break;
    out.push(block);
    used += block.length + 2;
  }
  return out.join("\n\n");
}

export class Knowledge {
  constructor(
    private readonly baseUrl: string,
    private readonly anonKey: string,
    private readonly authHeader: string,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  /**
   * Guidance and claims for one app, shared rows included.
   *
   * `guidance` first, then `claim`: guidance is what to DO and is written for
   * this purpose, where a claim is the evidence behind it and matters more to
   * whoever maintains the guidance than to the coach mid-answer. If the limit
   * bites, losing the citations is better than losing the instructions. That
   * order is [renderGuidance]'s; the `order` below only makes the read
   * repeatable.
   */
  async forApp(
    app: string,
    only: { kind?: "guidance" | "claim"; limit?: number } = {},
  ): Promise<string> {
    try {
      const res = await this.fetchFn(
        `${this.baseUrl}/rest/v1/knowledge` +
          `?select=id,kind,title,body&app=in.(all,${encodeURIComponent(app)})` +
          (only.kind ? `&kind=eq.${only.kind}` : "") +
          `&order=kind.asc,id.asc`,
        {
          headers: {
            "Accept-Profile": "coach",
            "apikey": this.anonKey,
            "Authorization": this.authHeader,
          },
          signal: AbortSignal.timeout(READ_TIMEOUT_MS),
        },
      );
      if (!res.ok) {
        console.error("coach knowledge read failed", res.status);
        return "";
      }
      const rows = await res.json().catch(() => null);
      return renderGuidance(Array.isArray(rows) ? rows : [], only.limit);
    } catch (e) {
      // Never fatal. A coach with no house guidance still answers; a coach that
      // refuses to answer because a reference table was slow does not.
      console.error("coach knowledge read error", String(e));
      return "";
    }
  }
}
