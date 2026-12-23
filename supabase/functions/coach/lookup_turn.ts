// One request of a chat turn whose app can answer lookups: ask the model, and
// return a reply or a checked request for data.
//
// The calls it makes are handed in, so every path here is tested without a
// provider or a database. The caller has already passed the gate once, for the
// first call.
//
// What a refused round costs: one more model call, told to answer with what it
// has. A fixed sentence would be free, and would be words we wrote in the
// coach's mouth in reply to a question nobody read. That call passes the gate
// and is charged like any other, so a turn is never more than three.

import type { RecordedUsage } from "./limits.ts";
import {
  asksToLookUp,
  checkRound,
  type Lookup,
  type LookupState,
  lookupsUsed,
  mayAsk,
} from "./lookups.ts";
import { chatLookupSurface, renderChat, type SurfaceSpec } from "./surfaces.ts";
import type { StoreStatus } from "./usage_store.ts";

/** What one model call came to. index.ts's `callProvider` returns this. */
export type ModelAnswer =
  | { ok: true; parsed: Record<string, unknown>; usage: RecordedUsage }
  | {
    ok: false;
    status: number;
    error: string;
    usage: RecordedUsage;
    outcome: string;
  };

/**
 * The least time worth starting a second model call with.
 *
 * The two calls of a refused round share the request's one deadline. A reply is
 * a few seconds' work for the models this runs on, and ten leaves room for a
 * slow one. With less, the call would most likely be cut off, and the runner
 * would pay rate allowance for the same error they get without it.
 */
export const MIN_SECOND_CALL_MS = 10_000;

/** The app is being asked for data. There is nothing to show the runner yet. */
interface AskBody {
  reply: null;
  intent: null;
  look_up: Lookup[];
}

export async function lookupTurn<Refusal>(opts: {
  state: LookupState;
  /** The runner's date, YYYY-MM-DD. */
  today: string;
  ask: (surface: SurfaceSpec) => Promise<ModelAnswer>;
  /** Writes one call to the ledger. `outcome` is a word, never content. */
  charge: (usage: RecordedUsage, outcome: string) => Promise<StoreStatus>;
  /** The gate, for a second call in this request. `null` lets it through. */
  refusal: () => Promise<Refusal | null>;
  /** What is left of the request's deadline for calling the model. */
  timeLeftMs: () => number;
}): Promise<{ status: number; body: unknown } | { refused: Refusal }> {
  const { state, ask, charge } = opts;

  const reply = async (answer: ModelAnswer) => {
    await charge(answer.usage, answer.ok ? "ok" : answer.outcome);
    if (!answer.ok) {
      return { status: answer.status, body: { error: answer.error } };
    }
    return {
      status: 200,
      body: {
        ...renderChat(answer.parsed) as Record<string, unknown>,
        looked_up: lookupsUsed(state),
      },
    };
  };

  const first = await ask(chatLookupSurface(state));
  // With its rounds spent the model had nowhere to ask. One that wrote a
  // `look_up` anyway is taken at its reply, so there is never a third round.
  if (!first.ok || !mayAsk(state) || !asksToLookUp(first.parsed)) {
    return reply(first);
  }

  const round = checkRound(first.parsed, state, opts.today);
  if (round.ok) {
    await charge(first.usage, "lookup");
    const body: AskBody = { reply: null, intent: null, look_up: round.value };
    return { status: 200, body };
  }

  // A fixed word and nothing the model wrote: its arguments are about somebody.
  console.log("coach lookup refused", round.refusal);
  const written = await charge(first.usage, "lookup_refused");
  // The next call would be judged without this one, so it does not happen.
  if (written !== "ok") {
    return { status: 503, body: { error: "coach_unavailable" } };
  }
  const refused = await opts.refusal();
  if (refused) return { refused };
  // What a call cut off by the deadline comes back as, without its ledger row.
  if (opts.timeLeftMs() < MIN_SECOND_CALL_MS) {
    return { status: 502, body: { error: "coach_upstream" } };
  }
  return reply(await ask(chatLookupSurface(state, true)));
}
