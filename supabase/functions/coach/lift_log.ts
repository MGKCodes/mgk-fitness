// The lifting log, read for the coach and flattened into something small enough
// to send on every turn.
//
// **Read as the CALLER, never as service role.** The whole point of the two
// clients in index.ts is that RLS — not this file — decides which sessions the
// coach can see. A coach that can read somebody else's log is one bypass away
// from being the worst bug in the product, and reading under the user's own JWT
// makes that bypass impossible rather than merely unlikely.
//
// It is also why the client cannot send its own brief for `lift_chat`, the way
// Run's app does. Run's brief carries numbers the app computes and the database
// does not hold, so the client is its source. Lift's is the log, and a log the
// client narrates is a log the client can invent.
//
// Split like usage_store.ts: the read is impure and behind an injectable
// `fetch`, the rendering is pure and unit-tested.
//
// PRIVACY: this file does not log. What passes through it is somebody's
// training history.

/** How many sessions the coach is given set by set. */
export const RECENT_WORKOUTS = 10;

/**
 * How many sessions are read, and so how far back a trend can reach.
 *
 * More than are written out. Ten sessions is two or three weeks for somebody
 * training four days, which is enough to see what they did and not enough to
 * see whether anything is moving; forty is about ten weeks of it. The older
 * thirty are never sent set by set, only as what [renderLiftTrends] works out
 * from them.
 */
export const TREND_WORKOUTS = 40;

/** How many lifts get a line of their own, most-trained first. */
export const TREND_LIFTS = 8;

/** How many of a lift's sessions are listed before the first stands for them. */
const TOPS_SHOWN = 5;

/**
 * What the two renderings may come to together.
 *
 * `surfaces.ts` clips a brief at 8,000 characters from the END, and the trends
 * are at the end, so [renderLiftBrief] drops the oldest sessions written out
 * until the whole thing fits rather than let a lift's line be cut in half.
 */
export const MAX_LIFT_BRIEF_CHARS = 7600;

const READ_TIMEOUT_MS = 3000;

/**
 * PostgREST embeds `exercises` and their `sets` in one round trip.
 *
 * `set_type` comes from `20260807120000_lift_sync_columns.sql`. Until that
 * migration is applied the select is a 400 and the coach sees an empty log —
 * which reads exactly like a lifter who has logged nothing, so it is worth
 * knowing rather than debugging.
 */
const SELECT =
  "name,started_at,exercises(name,sets(reps,weight_kg,set_type,is_completed))";

export class LiftLog {
  constructor(
    private readonly baseUrl: string,
    private readonly anonKey: string,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  /**
   * The caller's recent sessions, newest first, and what has been worked out
   * from a longer stretch of them, already rendered. See [renderLiftBrief].
   *
   * A failed read returns an empty string rather than throwing: the coach can
   * still answer, and `liftChatMessages` says plainly that there is nothing
   * logged. Refusing the turn because the log would not load would be a worse
   * trade than answering without it.
   */
  async recent(authHeader: string, now: Date = new Date()): Promise<string> {
    try {
      const url = `${this.baseUrl}/rest/v1/workouts?select=${SELECT}` +
        `&deleted_at=is.null&is_template=eq.false` +
        `&order=started_at.desc&limit=${TREND_WORKOUTS}`;
      const res = await this.fetchFn(url, {
        headers: {
          // `lift` is not the first exposed schema, so PostgREST needs telling.
          "Accept-Profile": "lift",
          "apikey": this.anonKey,
          "Authorization": authHeader,
        },
        signal: AbortSignal.timeout(READ_TIMEOUT_MS),
      });
      if (!res.ok) {
        console.error("coach lift log read failed", res.status);
        return "";
      }
      return renderLiftBrief(await res.json().catch(() => null), now);
    } catch (e) {
      console.error("coach lift log read error", String(e));
      return "";
    }
  }
}

/**
 * What the active plan's row is read for: its name and days, and what the
 * lifter said when it was built.
 */
const PLAN_SELECT =
  "split,day_order,available_weekdays,goal,equipment,injury_notes";

/**
 * The caller's active plan, rendered, or "" when there is none.
 *
 * **Why the chat coach reads it.** The intake asks somebody their goal, their
 * kit and what hurts, and until 2026-10-07 every answer was dropped the moment
 * the plan was built -- so the coach that then answered "my shoulder is sore"
 * had never heard about the shoulder they described ten minutes earlier. The
 * app now keeps those answers on the plan; this is how the coach hears them.
 *
 * Same rules as [LiftLog.recent]: as the caller, so RLS decides, and a failed
 * read is an absent plan rather than a refused turn.
 */
export async function readLiftPlan(
  baseUrl: string,
  anonKey: string,
  authHeader: string,
  fetchFn: typeof fetch = fetch,
): Promise<string> {
  try {
    const url = `${baseUrl}/rest/v1/plans?select=${PLAN_SELECT}` +
      `&status=eq.active&limit=1`;
    const res = await fetchFn(url, {
      headers: {
        "Accept-Profile": "lift",
        "apikey": anonKey,
        "Authorization": authHeader,
      },
      signal: AbortSignal.timeout(READ_TIMEOUT_MS),
    });
    if (!res.ok) {
      console.error("coach lift plan read failed", res.status);
      return "";
    }
    return renderLiftPlan(await res.json().catch(() => null));
  } catch (e) {
    console.error("coach lift plan read error", String(e));
    return "";
  }
}

const WEEKDAYS = ["", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

/** The ways "no injuries" arrives: the intake's sentinel and the option. */
const NOTHING_TO_WORK_AROUND =
  /^(none|nothing|no|n\/a|nothing to work around|no injuries)\.?$/i;

/**
 * The plan as a few short lines. A line is left out when its answer is, so a
 * declined question reads as not said rather than as "null".
 */
export function renderLiftPlan(payload: unknown): string {
  const row = Array.isArray(payload) ? payload[0] : null;
  if (typeof row !== "object" || row === null) return "";
  const p = row as Record<string, unknown>;

  const days = asList(p.available_weekdays)
    .map((d) => (typeof d === "number" ? WEEKDAYS[d] ?? "" : ""))
    .filter((d) => d !== "");
  const order = asList(p.day_order).filter((d): d is string =>
    typeof d === "string" && d !== ""
  );

  const lines: string[] = [];
  const name = str(p.split);
  if (name) {
    const on = days.length ? ` on ${days.join(", ")}` : "";
    const shape = order.length ? ` (${order.join(", ")})` : "";
    lines.push(`Plan: ${name}${on}${shape}`);
  }
  if (str(p.goal)) lines.push(`Training for: ${str(p.goal)}`);
  if (str(p.equipment)) lines.push(`Trains with: ${str(p.equipment)}`);
  // "none" is what the intake records for nothing to work around, so it is
  // not asked again. Read back as a constraint it would be one nobody has.
  const injuries = str(p.injury_notes).trim();
  if (injuries && !NOTHING_TO_WORK_AROUND.test(injuries)) {
    lines.push(`Working around: ${injuries}`);
  }
  return lines.join("\n");
}

function asList(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

/**
 * Flattens the log into prose.
 *
 * **Working sets only, and no warm-ups** — the same definition of "counts" the
 * app uses, because a coach that reads a warm-up as a top set will prescribe
 * from it.
 *
 * A session whose sets are all warm-ups or all unticked is dropped entirely
 * rather than listed with nothing under it. An empty heading is not a fact
 * about someone's training; it is a session they opened and abandoned, and a
 * model handed a row of them will find a pattern in it.
 */
export function renderLiftLog(payload: unknown): string {
  const rows = Array.isArray(payload) ? payload : [];

  const sessions: string[] = [];
  for (const raw of rows) {
    if (typeof raw !== "object" || raw === null) continue;
    const w = raw as Record<string, unknown>;

    const lines: string[] = [];
    for (const e of asArray(w.exercises)) {
      const sets = asArray(e.sets).filter((s) =>
        s.is_completed === true && s.set_type !== "warmup"
      );
      if (sets.length === 0) continue;
      lines.push(
        `  ${str(e.name) || "(unnamed)"}: ${sets.map(set).join(", ")}`,
      );
    }
    if (lines.length === 0) continue;

    const date = str(w.started_at).slice(0, 10);
    sessions.push(`${date} ${str(w.name)}`.trim() + `\n${lines.join("\n")}`);
  }

  return sessions.join("\n");
}

/**
 * Everything the coach is handed about a lifter's training: the newest
 * sessions set by set, then what the app worked out from all of them.
 *
 * [payload] is the read as it came back, newest first.
 */
export function renderLiftBrief(
  payload: unknown,
  now: Date = new Date(),
): string {
  const rows = Array.isArray(payload) ? payload : [];
  const trends = renderLiftTrends(rows, now);

  for (let keep = RECENT_WORKOUTS;; keep--) {
    const brief = [renderLiftLog(rows.slice(0, keep)), trends]
      .filter((part) => part !== "")
      .join("\n\n");
    if (brief.length <= MAX_LIFT_BRIEF_CHARS || keep <= 1) return brief;
  }
}

const DAY_MS = 86_400_000;
const WEEK_MS = 7 * DAY_MS;

/** A session's best set of one lift, and when. */
type Top = { kg: number; reps: number; at: number };

/**
 * Heavier, or as heavy for more reps: the rule a personal best uses in the app
 * (`TopSet.beats`, ADR 0004), with the same gram of tolerance, so a weight
 * typed in pounds twice is the same weight twice.
 */
function beats(a: Top, b: Top): boolean {
  const d = a.kg - b.kg;
  if (Math.abs(d) < 0.001) return a.reps > b.reps;
  return d > 0;
}

/**
 * What the log adds up to: how often they have trained, and how the top set of
 * each lift they repeat has moved.
 *
 * ## Why code works this out
 *
 * The chat coach is told never to state a number the log does not contain, and
 * that rule is right: a model asked to count sessions or compare two sets gets
 * it wrong often enough that nobody can tell which answers to trust. But it
 * left the coach unable to say the things a coach is for. "Is my bench moving?"
 * could only be answered by reading ten sessions back at somebody. So the
 * arithmetic is done here, where a test can check it, and the coach is told
 * these figures are the log.
 *
 * ## The same rules as the app, on purpose
 *
 * A lift's top set in a session is its heaviest working set and the most reps
 * done at that weight (`TrainingStats.topSet`). "Without beating the one
 * before" is counted the way `SlotHistory.of` counts it, so the number here is
 * the number the plan screen shows as "not moved in N sessions". A coach that
 * said four where the app says six would be two sources of one fact. A
 * bodyweight set has no weight to have gone past, so it is in no top set, as
 * in the app.
 *
 * ## Elapsed time, not dates
 *
 * The coach is told the day of the week and not the date, so a date here
 * would be an invitation to do the subtraction this exists to take away from
 * it. And this runs in UTC, while Lift does not send the phone's date: "two
 * days ago" worked out from calendar dates is wrong for somebody training late
 * in the evening west of Greenwich. Hours, days and seven-day stretches
 * measured back from [now] are the same everywhere.
 */
export function renderLiftTrends(
  payload: unknown,
  now: Date = new Date(),
  limit: number = TREND_WORKOUTS,
): string {
  const rows = Array.isArray(payload) ? payload : [];

  type Session = { at: number; tops: Map<string, Lift> };
  type Lift = { name: string; top: Top };
  const sessions: Session[] = [];

  for (const raw of rows) {
    if (typeof raw !== "object" || raw === null) continue;
    const w = raw as Record<string, unknown>;
    const at = Date.parse(str(w.started_at));
    if (!Number.isFinite(at)) continue;

    // The same test `renderLiftLog` drops a session on: something ticked that
    // is not a warm-up. A session opened and abandoned is not training.
    let trained = false;
    const tops = new Map<string, Lift>();
    for (const e of asArray(w.exercises)) {
      const name = str(e.name).trim();
      for (const s of asArray(e.sets)) {
        if (s.is_completed !== true || s.set_type === "warmup") continue;
        trained = true;
        const kg = num(s.weight_kg);
        const reps = num(s.reps);
        if (name === "" || kg <= 0 || reps < 1) continue;
        const candidate = { kg, reps, at };
        const key = name.toLowerCase();
        const have = tops.get(key);
        if (!have || beats(candidate, have.top)) {
          tops.set(key, { name: have?.name ?? name, top: candidate });
        }
      }
    }
    if (trained) sessions.push({ at, tops });
  }
  if (sessions.length === 0) return "";
  sessions.sort((a, b) => b.at - a.at);

  const t = now.getTime();
  const oldest = sessions[sessions.length - 1];
  const lines: string[] = [
    `Worked out by the app from ${count(sessions.length, "session")}` +
    (sessions.length > 1 ? `, the oldest ${ago(t - oldest.at)}` : "") +
    `. Counted, not estimated:`,
    `- Last session ${ago(t - sessions[0].at)}.`,
  ];

  // Only when the read reaches back four weeks. A read cut off at [limit]
  // inside them would count a week short and call it a fact.
  if (rows.length < limit || t - oldest.at >= 4 * WEEK_MS) {
    const weeks = [0, 0, 0, 0];
    for (const s of sessions) {
      const i = Math.floor(Math.max(0, t - s.at) / WEEK_MS);
      if (i < weeks.length) weeks[i]++;
    }
    lines.push(
      `- Sessions in each of the last four weeks, oldest first: ` +
        `${weeks.reverse().join(", ")}. The last is the seven days up to now.`,
    );
  }

  // Each lift's top sets, newest first, as `SlotHistory.of` holds them.
  const lifts = new Map<string, { name: string; tops: Top[] }>();
  for (const s of sessions) {
    for (const [key, lift] of s.tops) {
      const have = lifts.get(key);
      if (have) have.tops.push(lift.top);
      else lifts.set(key, { name: lift.name, tops: [lift.top] });
    }
  }
  // One session of a lift is not a trend, and it is in the sessions above if
  // it is recent enough to matter.
  const repeated = [...lifts.values()]
    .filter((l) => l.tops.length >= 2)
    .sort((a, b) =>
      b.tops.length - a.tops.length || b.tops[0].at - a.tops[0].at ||
      a.name.localeCompare(b.name)
    );

  for (const lift of repeated.slice(0, TREND_LIFTS)) {
    const tops = lift.tops;
    let held = 0;
    while (held + 1 < tops.length && !beats(tops[held], tops[held + 1])) {
      held++;
    }
    // Oldest first, so the earliest time a weight was reached is the one kept.
    let best = tops[tops.length - 1];
    for (let i = tops.length - 2; i >= 0; i--) {
      if (beats(tops[i], best)) best = tops[i];
    }
    const shown = tops.slice(0, TOPS_SHOWN).reverse().map(topSet).join(", ");
    const first = tops[tops.length - 1];
    const run = tops.length > TOPS_SHOWN
      ? `the first was ${topSet(first)}, ${ago(t - first.at)}; ` +
        `the last ${TOPS_SHOWN}, oldest first: ${shown}`
      : `oldest first: ${shown}`;

    lines.push(
      `- ${lift.name}, top set in each of ${count(tops.length, "session")}, ` +
        `${run}. Best ${topSet(best)}, ${ago(t - best.at)}. ` +
        (held === 0
          ? "The last session beat the one before."
          : `${count(held, "session")} running without beating the one ` +
            `before.`),
    );
  }
  if (repeated.length > TREND_LIFTS) {
    lines.push(
      `- ${count(repeated.length - TREND_LIFTS, "more lift")} with a history ` +
        `not listed here.`,
    );
  }

  return lines.join("\n");
}

function topSet(top: Top): string {
  return set({ weight_kg: top.kg, reps: top.reps });
}

function count(n: number, noun: string): string {
  return `${n} ${noun}${n === 1 ? "" : "s"}`;
}

/**
 * How long ago: hours up to a day and a half, days up to a fortnight, weeks
 * after it. Coarser as it gets older, because "nine weeks ago" is what a
 * person would say and "64 days ago" is a number to trip over.
 */
function ago(ms: number): string {
  const hours = Math.max(0, ms) / 3_600_000;
  if (hours < 1) return "under an hour ago";
  if (hours < 36) return `${count(Math.round(hours), "hour")} ago`;
  const days = hours / 24;
  if (days < 14) return `${count(Math.round(days), "day")} ago`;
  return `${count(Math.round(days / 7), "week")} ago`;
}

/**
 * One set. A zero weight is rendered as "bodyweight" rather than "0kg" —
 * `lift.sets.weight_kg` defaults to 0 and that is what a chin-up is stored as,
 * so "0kg x8" would read to a model as a loaded lift the lifter failed to load.
 */
function set(s: Record<string, unknown>): string {
  const reps = num(s.reps);
  const weight = num(s.weight_kg);
  return weight > 0 ? `${weight}kg x${reps}` : `bodyweight x${reps}`;
}

function asArray(value: unknown): Record<string, unknown>[] {
  return Array.isArray(value)
    ? value.filter((v): v is Record<string, unknown> =>
      typeof v === "object" && v !== null
    )
    : [];
}

function str(value: unknown): string {
  return typeof value === "string" ? value : "";
}

function num(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}
