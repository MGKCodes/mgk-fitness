// A whole lookup turn, with the real limiter and the real ledger client over a
// fake Postgres, and a scripted model.

import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { gate, type GateRefusal } from "./gate.ts";
import {
  configFromEnv,
  DEFAULT_LIMITS,
  type LimitConfig,
  type RecordedUsage,
} from "./limits.ts";
import { LOOKUP_NAMES, lookupState } from "./lookups.ts";
import {
  lookupTurn,
  MIN_SECOND_CALL_MS,
  type ModelAnswer,
} from "./lookup_turn.ts";
import {
  type Body,
  PROVIDER_ROUTING,
  providerRequest,
  type SurfaceSpec,
} from "./surfaces.ts";
import { UsageStore } from "./usage_store.ts";

const TODAY = "2026-12-23";
const USER = "00000000-0000-4000-8000-000000000001";
const USAGE: RecordedUsage = {
  promptTokens: 2000,
  completionTokens: 50,
  totalTokens: 2050,
  costCredits: 0.001,
  costEstimated: false,
};

const says = (parsed: Record<string, unknown>): ModelAnswer => ({
  ok: true,
  parsed,
  usage: USAGE,
});
const REPLY = says({
  reply: " You ran it well. ",
  intent: { kind: "none", request: null },
});
const asks = (...look_up: unknown[]) =>
  says({ reply: "", intent: { kind: "none", request: null }, look_up });
const RUN = { name: "get_run", date: "2026-12-21" };
const BAD = { name: "get_run", date: "2026-02-31" };

/** `coach.usage` behind the two RPCs, able to fail the ways Postgres does. */
class Ledger {
  rows: { at: string; surface: string; cost_credits: number }[] = [];
  outcomes: string[] = [];
  written: string[] = [];
  readStatus = 200;
  writeStatus = 200;

  fetch = (url: string, init?: RequestInit): Promise<Response> => {
    const args = JSON.parse(String(init?.body));
    if (url.endsWith("/usage_window")) {
      return Promise.resolve(
        new Response(JSON.stringify(this.rows), { status: this.readStatus }),
      );
    }
    if (this.writeStatus === 200) {
      this.written.push(String(init?.body));
      this.outcomes.push(args.p_outcome);
      this.rows.push({
        at: new Date().toISOString(),
        surface: args.p_surface,
        cost_credits: args.p_cost_credits,
      });
    }
    return Promise.resolve(new Response("{}", { status: this.writeStatus }));
  };
}

/** What index.ts does with one request, less HTTP and the provider. */
async function send(
  ledger: Ledger,
  body: Body,
  model: ModelAnswer[],
  limits: LimitConfig = DEFAULT_LIMITS,
  timeLeftMs = 60_000,
) {
  const store = new UsageStore("http://db", "key", ledger.fetch);
  const sent: SurfaceSpec[] = [];
  const refusal = () => gate(store, USER, "chat", limits);
  const first = await refusal();
  if (first) return { refused: first, sent };
  const state = lookupState(body, TODAY);
  assert(typeof state !== "string");
  const turn = await lookupTurn<GateRefusal>({
    state,
    today: TODAY,
    ask: (surface) => {
      sent.push(surface);
      const next = model.shift();
      assert(next, "the model was called more often than expected");
      return Promise.resolve(next);
    },
    charge: (usage, outcome) => store.record(USER, "chat", usage, outcome),
    refusal,
    timeLeftMs: () => timeLeftMs,
  });
  return { ...turn, sent };
}

const BODY: Body = {
  message: "how was Monday?",
  can_look_up: [...LOOKUP_NAMES],
};
const round = (date: string) => [{
  name: "get_run",
  arguments: { date },
  text: "8 km, easy.",
}];
const bodyOf = (turn: object) => (turn as { body: unknown }).body;

Deno.test("a reply that needed no lookup says it used none", async () => {
  const ledger = new Ledger();
  const turn = await send(ledger, BODY, [REPLY]);
  assertEquals(bodyOf(turn), {
    reply: "You ran it well.",
    intent: null,
    looked_up: [],
  });
  assertEquals(ledger.outcomes, ["ok"]);
});

Deno.test("two rounds, then an answer, and each call is charged", async () => {
  const ledger = new Ledger();
  const first = await send(ledger, BODY, [asks(RUN)]);
  assertEquals(bodyOf(first), {
    reply: null,
    intent: null,
    look_up: [{ name: "get_run", arguments: { date: "2026-12-21" } }],
  });

  const second = await send(ledger, {
    ...BODY,
    looked_up: [round("2026-12-21")],
  }, [asks({ name: "get_records" })]);
  assertEquals(bodyOf(second), {
    reply: null,
    intent: null,
    look_up: [{ name: "get_records", arguments: {} }],
  });

  const third = await send(ledger, {
    ...BODY,
    looked_up: [
      round("2026-12-21"),
      [{ name: "get_records", arguments: {}, text: "5 km in 24:10." }],
    ],
  }, [REPLY]);
  assertEquals(bodyOf(third), {
    reply: "You ran it well.",
    intent: null,
    looked_up: [
      { name: "get_run", arguments: { date: "2026-12-21" } },
      { name: "get_records", arguments: {} },
    ],
  });

  assertEquals(ledger.outcomes, ["lookup", "lookup", "ok"]);
  assertEquals(ledger.rows.map((r) => r.surface), ["chat", "chat", "chat"]);
  assertEquals(ledger.rows.map((r) => r.cost_credits), [0.001, 0.001, 0.001]);
});

Deno.test("a third round cannot be had, even by a model that writes one", async () => {
  const spent = {
    ...BODY,
    looked_up: [round("2026-12-21"), round("2026-12-20")],
  };
  const turn = await send(new Ledger(), spent, [says({
    reply: "Here is what I have.",
    intent: { kind: "none", request: null },
    look_up: [{ name: "get_records" }],
  })]);
  assertEquals(
    (bodyOf(turn) as Record<string, unknown>).reply,
    "Here is what I have.",
  );
  assert(!("look_up" in (bodyOf(turn) as object)));
  assert(!JSON.stringify(turn.sent[0].schema).includes("look_up"));
});

Deno.test("a refused round ends in a reply, for one more charged call", async () => {
  const bad: unknown[][] = [
    [BAD],
    [{ name: "get_moon" }],
    [{ name: "list_runs", from: "2020-01-01", to: TODAY }],
    ["2026-12-18", "2026-12-19", "2026-12-20", "2026-12-21"]
      .map((date) => ({ name: "get_run", date })),
  ];
  for (const look_up of bad) {
    const ledger = new Ledger();
    const turn = await send(ledger, BODY, [asks(...look_up), REPLY]);
    assertEquals(bodyOf(turn), {
      reply: "You ran it well.",
      intent: null,
      looked_up: [],
    });
    assertEquals(ledger.outcomes, ["lookup_refused", "ok"]);
    // The second call has nowhere to ask, and keeps the routing.
    assertEquals(turn.sent.length, 2);
    assert(!JSON.stringify(turn.sent[1].schema).includes("look_up"));
    const request = providerRequest({
      model: "m",
      surface: turn.sent[1],
      body: BODY,
    });
    assertEquals(request.provider, PROVIDER_ROUTING);
  }
});

Deno.test("a refusal in the second round answers from what the first found", async () => {
  const body = { ...BODY, looked_up: [round("2026-12-21")] };
  const turn = await send(new Ledger(), body, [asks(BAD), REPLY]);
  assertEquals(
    (bodyOf(turn) as { looked_up: unknown[] }).looked_up.length,
    1,
  );
  assertStringIncludes(
    turn.sent[1].messages(body).at(-1)!.content,
    "8 km, easy.",
  );
});

// ---- the limiter ------------------------------------------------------------

const oneLeft = (ledger: Ledger) => {
  for (let i = 0; i < DEFAULT_LIMITS.perSurface.chat.max - 1; i++) {
    ledger.rows.push({
      at: new Date().toISOString(),
      surface: "chat",
      cost_credits: 0,
    });
  }
};

Deno.test("a lookup round uses the runner's allowance like any message", async () => {
  const ledger = new Ledger();
  oneLeft(ledger);
  await send(ledger, BODY, [asks(RUN)]);
  // The answers come back, and there is no allowance left to hear them.
  const next = await send(
    ledger,
    { ...BODY, looked_up: [round("2026-12-21")] },
    [],
  );
  assert("refused" in next && next.refused && "denial" in next.refused);
  assertEquals(next.refused.denial.error, "rate_limited");
  assertEquals(next.refused.denial.scope, "chat");
});

Deno.test("the call after a refused round is limited with that round counted", async () => {
  const ledger = new Ledger();
  oneLeft(ledger);
  const turn = await send(ledger, BODY, [asks(BAD)]);
  assert("refused" in turn && turn.refused && "denial" in turn.refused);
  assertEquals(turn.refused.denial.error, "rate_limited");
  assertEquals(ledger.outcomes, ["lookup_refused"], "what was spent is counted");
});

Deno.test("the spend cap binds between the two calls of one request", async () => {
  const limits = configFromEnv(
    (k) => k === "COACH_DAILY_SPEND_LIMIT" ? "0.001" : undefined,
    "standard",
  );
  const turn = await send(new Ledger(), BODY, [asks(BAD)], limits);
  assert("refused" in turn && turn.refused && "denial" in turn.refused);
  assertEquals(turn.refused.denial.error, "spend_cap_reached");
});

Deno.test("a limiter that cannot be read refuses every round", async () => {
  for (
    const [status, error] of [
      [500, "coach_unavailable"],
      [404, "coach_not_configured"],
    ] as const
  ) {
    for (const looked_up of [[], [round("2026-12-21")]]) {
      const ledger = new Ledger();
      ledger.readStatus = status;
      const turn = await send(ledger, { ...BODY, looked_up }, []);
      assert("refused" in turn && turn.refused && "body" in turn.refused);
      assertEquals(turn.refused.body.error, error);
      assertEquals(turn.sent.length, 0, "no token was spent");
    }
  }
});

Deno.test("a limiter that fails between the two calls stops the second", async () => {
  const unwritten = new Ledger();
  unwritten.writeStatus = 500;
  const turn = await send(unwritten, BODY, [asks(BAD)]);
  assertEquals((turn as { status: number }).status, 503);
  assertEquals(bodyOf(turn), { error: "coach_unavailable" });
  assertEquals(turn.sent.length, 1);

  const unread = new Ledger();
  const store = new UsageStore("http://db", "key", unread.fetch);
  const state = lookupState(BODY, TODAY);
  assert(typeof state !== "string");
  let calls = 0;
  const stopped = await lookupTurn<GateRefusal>({
    state,
    today: TODAY,
    ask: () => {
      calls++;
      unread.readStatus = 500;
      return Promise.resolve(asks(BAD));
    },
    charge: (usage, outcome) => store.record(USER, "chat", usage, outcome),
    refusal: () => gate(store, USER, "chat", DEFAULT_LIMITS),
    timeLeftMs: () => 60_000,
  });
  assertEquals(stopped, { refused: { body: { error: "coach_unavailable" } } });
  assertEquals(calls, 1);
});

Deno.test("a second call with no time to finish is not made, or counted", async () => {
  const ledger = new Ledger();
  const late = await send(
    ledger,
    BODY,
    [asks(BAD)],
    DEFAULT_LIMITS,
    MIN_SECOND_CALL_MS - 1,
  );
  assertEquals((late as { status: number }).status, 502);
  assertEquals(bodyOf(late), { error: "coach_upstream" });
  assertEquals(late.sent.length, 1);
  assertEquals(ledger.outcomes, ["lookup_refused"]);

  const inTime = await send(
    new Ledger(),
    BODY,
    [asks(BAD), REPLY],
    DEFAULT_LIMITS,
    MIN_SECOND_CALL_MS,
  );
  assertEquals((inTime as { status: number }).status, 200);
});

Deno.test("an accepted round is returned even when it could not be counted", async () => {
  // As chat's reply always has been: the model has answered. Only a further
  // call, which would be judged without it, is stopped (the 503 above).
  const ledger = new Ledger();
  ledger.writeStatus = 500;
  const turn = await send(ledger, BODY, [asks(RUN)]);
  assertEquals((turn as { status: number }).status, 200);
  assertEquals((bodyOf(turn) as { look_up: unknown[] }).look_up.length, 1);
  assertEquals(ledger.outcomes, []);
});

Deno.test("a failed call is charged and comes back as its error", async () => {
  const failed: ModelAnswer = {
    ok: false,
    status: 502,
    error: "coach_malformed",
    usage: USAGE,
    outcome: "malformed",
  };
  for (const script of [[failed], [asks(BAD), failed]]) {
    const ledger = new Ledger();
    const calls = script.length;
    const turn = await send(ledger, BODY, script);
    assertEquals((turn as { status: number }).status, 502);
    assertEquals(bodyOf(turn), { error: "coach_malformed" });
    assertEquals(ledger.outcomes.length, calls);
    assertEquals(ledger.outcomes.at(-1), "malformed");
  }
});

Deno.test("nothing said, asked or answered reaches a log or the ledger", async () => {
  const lines: string[] = [];
  const real = { log: console.log, error: console.error };
  console.log = (...a: unknown[]) => void lines.push(a.map(String).join(" "));
  console.error = console.log;
  const ledger = new Ledger();
  try {
    await send(ledger, BODY, [asks(RUN)]);
    await send(ledger, { ...BODY, looked_up: [round("2026-12-21")] }, [
      asks({ name: "get_run", date: "2026-02-31" }),
      REPLY,
    ]);
  } finally {
    Object.assign(console, real);
  }
  assertEquals(lines, ["coach lookup refused bad_date"]);
  const out = [...lines, ...ledger.written].join("\n");
  for (const secret of ["Monday", "8 km", "2026-12-21", "2026-02-31", "well"]) {
    assert(!out.includes(secret), secret);
  }
});
