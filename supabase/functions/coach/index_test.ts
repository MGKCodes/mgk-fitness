// The handler itself: what index.ts wires together, with every network call,
// the environment and the clock faked. The parts are tested in their own files.
//
// index.ts calls `Deno.serve` when it is imported, so that is stubbed first and
// the handler caught. Nothing here needs a permission.

import { assert, assertEquals } from "jsr:@std/assert@1";
import { AI_CONSENT_VERSION } from "./consent.ts";
import { LOOKUP_NAMES } from "./lookups.ts";
import { today } from "./surfaces.ts";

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

/** Sends one chat body through the real handler. */
async function post(body: Record<string, unknown>, script: Scripted[]) {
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
  };
  const reply = (value: unknown) =>
    Promise.resolve(new Response(JSON.stringify(value)));

  Date.now = () => clock;
  Deno.env.get = (k: string) => ENV[k];
  console.log = () => {};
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
          run_ai_consent: {
            version: AI_CONSENT_VERSION,
            at: "2026-12-01T00:00:00Z",
          },
        },
      });
    }
    if (url.includes("entitlements")) {
      return reply([{ product: "paid", status: "active", expires_at: null }]);
    }
    if (url.endsWith("/usage_window")) return reply([]);
    if (url.endsWith("/record_usage")) {
      outcomes.push(JSON.parse(String(init?.body)).p_outcome);
      return reply({});
    }
    assert(url.includes("openrouter.ai"), `unexpected call to ${url}`);
    calls.push({
      timeoutMs: timeouts.get(init!.signal!)!,
      body: JSON.parse(String(init?.body)),
    });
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
          surface: "chat",
          message: "how was Monday?",
          local_date: today(),
          ...body,
        }),
      }),
    );
    return { status: res.status, body: await res.json(), calls, outcomes };
  } finally {
    globalThis.fetch = real.fetch;
    Deno.env.get = real.env;
    Date.now = real.now;
    AbortSignal.timeout = real.timeout;
    console.log = real.log;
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
