// The handler itself: what index.ts wires together, with every network call,
// the environment and the clock faked. The parts are tested in their own files.
//
// index.ts calls `Deno.serve` when it is imported, so that is stubbed first and
// the handler caught. Nothing here needs a permission.

import { assert, assertEquals } from "jsr:@std/assert@1";
import { AI_CONSENT_VERSION } from "./consent.ts";
import { DEFAULT_LIMITS, SURFACE_NAMES } from "./limits.ts";
import { LOOKUP_NAMES } from "./lookups.ts";
import { SURFACES, today } from "./surfaces.ts";

type Handler = (req: Request) => Promise<Response>;
let handler: Handler | undefined;
const realServe = Deno.serve;
Object.defineProperty(Deno, "serve", {
  configurable: true,
  writable: true,
  value: (h: Handler) => void (handler = h),
});
await import("./index.ts");
Object.defineProperty(Deno, "serve", {
  configurable: true,
  writable: true,
  value: realServe,
});

const ENV: Record<string, string> = {
  SUPABASE_URL: "http://supabase",
  SUPABASE_ANON_KEY: "anon",
  SUPABASE_SERVICE_ROLE_KEY: "service",
  OPENROUTER_API_KEY: "key",
  COACH_MODEL: "m",
};

/** One scripted model answer, and how long the model took over it. */
interface Scripted {
  parsed: unknown;
  tookMs?: number;
}

/** What a test may change about the account, or about the provider. */
interface World {
  product?: string;
  status?: string;
  /** Calls already in the ledger. */
  used?: { at: string; surface: string; cost_credits: number }[];
  consent?: unknown;
  /** Lift's answer, which is a key of its own. */
  liftConsent?: unknown;
  /** Thrown instead of an answer, as `fetch` does when time runs out. */
  providerFails?: Error;
}

/** Sends one body, a chat unless it names a surface, through the real handler. */
async function post(
  body: Record<string, unknown>,
  script: Scripted[],
  world: World = {},
) {
  const logged: string[] = [];
  const calls: { timeoutMs: number; body: Record<string, unknown> }[] = [];
  const outcomes: string[] = [];
  const timeouts = new WeakMap<AbortSignal, number>();
  let clock = Date.now();

  const real = {
    fetch: globalThis.fetch,
    env: Deno.env.get,
    now: Date.now,
    timeout: AbortSignal.timeout,
    log: console.log,
    error: console.error,
  };
  const reply = (value: unknown) =>
    Promise.resolve(new Response(JSON.stringify(value)));

  Date.now = () => clock;
  Deno.env.get = (k: string) => ENV[k];
  console.log = (...said: unknown[]) => void logged.push(said.join(" "));
  console.error = console.log;
  AbortSignal.timeout = (ms: number) => {
    const signal = new AbortController().signal;
    timeouts.set(signal, ms);
    return signal;
  };
  globalThis.fetch = (input, init) => {
    const url = String(input);
    if (url.includes("/auth/v1/user")) {
      return reply({
        id: "u1",
        user_metadata: {
          run_ai_consent: "consent" in world ? world.consent : {
            version: AI_CONSENT_VERSION,
            at: "2026-12-01T00:00:00Z",
          },
          lift_ai_consent: world.liftConsent,
        },
      });
    }
    if (url.includes("entitlements")) {
      return reply([{
        product: world.product ?? "paid",
        status: world.status ?? "active",
        expires_at: null,
      }]);
    }
    if (url.endsWith("/usage_window")) return reply(world.used ?? []);
    if (url.endsWith("/record_usage")) {
      outcomes.push(JSON.parse(String(init?.body)).p_outcome);
      return reply({});
    }
    assert(url.includes("openrouter.ai"), `unexpected call to ${url}`);
    calls.push({
      timeoutMs: timeouts.get(init!.signal!)!,
      body: JSON.parse(String(init?.body)),
    });
    if (world.providerFails) return Promise.reject(world.providerFails);
    const next = script.shift();
    assert(next, "the model was called more often than expected");
    clock += next.tookMs ?? 0;
    return reply({
      usage: { prompt_tokens: 1, completion_tokens: 1, cost: 0.0001 },
      choices: [{ message: { content: JSON.stringify(next.parsed) } }],
    });
  };

  try {
    const res = await handler!(
      new Request("http://coach", {
        method: "POST",
        headers: { Authorization: "Bearer jwt" },
        body: JSON.stringify({
          ...(body.surface
            ? {}
            : { surface: "chat", message: "how was Monday?" }),
          local_date: today(),
          ...body,
        }),
      }),
    );
    return {
      status: res.status,
      body: await res.json(),
      calls,
      outcomes,
      logged: logged.join("\n"),
    };
  } finally {
    globalThis.fetch = real.fetch;
    Deno.env.get = real.env;
    Date.now = real.now;
    AbortSignal.timeout = real.timeout;
    console.log = real.log;
    console.error = real.error;
  }
}

const NONE = { kind: "none", request: null };
const REPLY = { reply: "Steady.", intent: NONE };
const asking = (look_up: unknown[]) => ({ reply: "", intent: NONE, look_up });
const CAN = { can_look_up: [...LOOKUP_NAMES] };

Deno.test("the handler returns a request for data, and charges it", async () => {
  const sent = await post(CAN, [{ parsed: asking([{ name: "get_records" }]) }]);
  assertEquals(sent.status, 200);
  assertEquals(sent.body, {
    reply: null,
    intent: null,
    look_up: [{ name: "get_records", arguments: {} }],
  });
  assertEquals(sent.outcomes, ["lookup"]);
  assert(JSON.stringify(sent.calls[0].body).includes("look_up"));
});

Deno.test("the handler answers an old app as it always did", async () => {
  const sent = await post({}, [{ parsed: REPLY }]);
  assertEquals(sent.body, { reply: "Steady.", intent: null });
  assertEquals(sent.outcomes, ["ok"]);
  assertEquals(sent.calls[0].timeoutMs, 75_000);
  assert(!JSON.stringify(sent.calls[0].body).includes("look_up"));
});

Deno.test("two calls in one request share one deadline", async () => {
  const sent = await post(CAN, [
    { parsed: asking([{ name: "nope" }]), tookMs: 30_000 },
    { parsed: REPLY },
  ]);
  assertEquals(sent.body, { reply: "Steady.", intent: null, looked_up: [] });
  assertEquals(sent.calls.map((c) => c.timeoutMs), [75_000, 45_000]);
  assertEquals(sent.outcomes, ["lookup_refused", "ok"]);
});

Deno.test("a slow first call leaves no second one", async () => {
  const sent = await post(CAN, [
    { parsed: asking([{ name: "nope" }]), tookMs: 70_000 },
  ]);
  assertEquals(sent.status, 502);
  assertEquals(sent.body, { error: "coach_upstream" });
  assertEquals(sent.calls.length, 1);
  assertEquals(sent.outcomes, ["lookup_refused"]);
});

Deno.test("a history that was never asked for is a 400 that costs nothing", async () => {
  const sent = await post({ ...CAN, looked_up: [[]] }, []);
  assertEquals(sent.status, 400);
  assertEquals(sent.body, { error: "bad_request" });
  assertEquals(sent.outcomes, []);
});

// ---- the words on Run's screens ---------------------------------------------

/** Each surface as an app sends it, what the model says, and what comes back. */
const SCREENS = {
  run_review: {
    sent: { facts: "They ran 8 km in 44:08.", effort: null },
    said: { headline: "Steady.", first: "You ran 8 km.", second: "Good." },
    got: { headline: "Steady.", detail: "You ran 8 km. Good." },
  },
  today_line: {
    sent: { session: "Easy run, 8 km." },
    said: { line: "Keep it gentle." },
    got: { line: "Keep it gentle." },
  },
  plan_line: {
    sent: { week: "They have run 8 km this week." },
    said: { line: "Most of the week is ahead of you." },
    got: { line: "Most of the week is ahead of you." },
  },
  check_in: {
    sent: { week: "They ran 13 km that week." },
    said: { text: "You ran 13 km.", offer_change: true },
    got: { text: "You ran 13 km.", offer_change: true },
  },
} as const;
type Screen = keyof typeof SCREENS;

const yesTo = (version: number) => ({ version, at: "2026-12-23T00:00:00Z" });
/** An account that has agreed to what these four send. */
const AGREED: World = { consent: yesTo(2) };

for (const surface of Object.keys(SCREENS) as Screen[]) {
  const { sent, said, got } = SCREENS[surface];
  const body = { surface, ...sent };

  Deno.test(`${surface}: answered, charged once, in twenty seconds`, async () => {
    for (const product of ["paid", "premium"]) {
      const res = await post(body, [{ parsed: said }], { ...AGREED, product });
      assertEquals([res.status, res.body], [200, got]);
      assertEquals(res.outcomes, ["ok"]);
      assertEquals(res.calls.map((c) => c.timeoutMs), [20_000]);
    }
  });

  Deno.test(`${surface}: refused before any spending`, async () => {
    const used = (cost: number, n: number) =>
      Array.from({ length: n }, () => ({
        at: new Date(Date.now() - 60_000).toISOString(),
        surface,
        cost_credits: cost,
      }));
    const { max } = DEFAULT_LIMITS.perSurface[surface];
    const cases: [World, number, string, string?][] = [
      [{ product: "free" }, 402, "not_entitled"],
      [{ status: "expired" }, 402, "not_entitled"],
      [{ consent: undefined }, 403, "consent_required"],
      // Agreed to the conversation, which is every account until R1.
      [{ consent: yesTo(1) }, 403, "consent_required"],
      [{ consent: yesTo(1), liftConsent: yesTo(2) }, 403, "consent_required"],
      [{ used: used(0, max) }, 429, "rate_limited", surface],
      [{ used: used(5, 1) }, 429, "spend_cap_reached", "monthly_spend"],
    ];
    for (const [world, status, error, scope] of cases) {
      const res = await post(body, [], { ...AGREED, ...world });
      assertEquals([res.status, res.body.error], [status, error]);
      assertEquals(res.body.scope, scope);
      assertEquals([res.calls, res.outcomes], [[], []]);
    }
    const last = await post(body, [{ parsed: said }], {
      ...AGREED,
      used: used(0, max - 1),
    });
    assertEquals(last.status, 200, "the last of the allowance is still allowed");
  });

  Deno.test(`${surface}: out of time is a 502 that is counted`, async () => {
    const res = await post(body, [], {
      ...AGREED,
      providerFails: new DOMException("Signal timed out.", "TimeoutError"),
    });
    assertEquals([res.status, res.body], [502, { error: "coach_upstream" }]);
    assertEquals(res.outcomes, ["unreachable"]);
  });

  Deno.test(`${surface}: an answer it cannot use is a 502, and nothing is logged`, async () => {
    const key = Object.keys(said)[0];
    const bad = { ...said, [key]: "**SECRET-ANSWER**" };
    const res = await post(body, [{ parsed: bad }], AGREED);
    assertEquals([res.status, res.body], [502, { error: "coach_malformed" }]);
    assertEquals(res.outcomes, ["malformed"]);
    assert(res.logged.includes(surface), "the call itself is logged");
    for (const kept of ["SECRET-ANSWER", "They", "km", "Easy"]) {
      assert(!res.logged.includes(kept), `${kept} reached a log`);
    }
  });
}

Deno.test("a chat keeps the whole of its deadline", async () => {
  const sent = await post({}, [{ parsed: REPLY }]);
  assertEquals(sent.calls[0].timeoutMs, 75_000);
});

Deno.test("a yes to the first question still opens everything it did", async () => {
  // The request passes the consent check and stops at the next one, the
  // entitlement, so nothing after it has to be scripted for each surface.
  const said = { message: "hi", request: "hi", transcript: [{ text: "hi" }] };
  for (const surface of SURFACE_NAMES.filter((name) => !(name in SCREENS))) {
    const lift = SURFACES[surface].app === "lift";
    const world = (version: number | null): World => {
      const answer = version === null ? undefined : yesTo(version);
      return {
        status: "expired",
        consent: lift ? undefined : answer,
        liftConsent: lift ? answer : undefined,
      };
    };
    for (const version of [1, 2]) {
      const res = await post({ surface, ...said }, [], world(version));
      assertEquals(res.body, { error: "not_entitled" }, surface);
    }
    const none = await post({ surface, ...said }, [], world(null));
    assertEquals([none.status, none.body], [
      403,
      { error: "consent_required" },
    ], surface);
  }
});
