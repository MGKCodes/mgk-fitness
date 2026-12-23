// Unit tests for the coach limiter's decision logic.
//
// The point of keeping limits.ts pure is that every threshold and every window
// boundary can be asserted here without a database, a JWT, or a deployed
// function. Run from this directory:
//
//     deno test
//
// (Deno needs no permissions for these — there is no I/O in limits.ts.)

import { assert, assertAlmostEquals, assertEquals } from "jsr:@std/assert@1";

import type { Tier } from "./surfaces.ts";

import {
  configFromEnv,
  decide,
  DEFAULT_LIMITS,
  isSurface,
  type LimitConfig,
  lookbackSeconds,
  type Surface,
  usageFromResponse,
  type UsageRow,
} from "./limits.ts";

const NOW = Date.parse("2026-07-26T12:00:00.000Z");
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;

/// A tiny, explicit config so tests assert on numbers they can see rather than
/// on the shipped defaults (which are free to change).
const TEST_LIMITS: LimitConfig = {
  perSurface: {
    intake: { windowSeconds: 300, max: 3 },
    skeleton: { windowSeconds: 3600, max: 2 },
    week: { windowSeconds: 3600, max: 4 },
    adapt: { windowSeconds: 3600, max: 2 },
    chat: { windowSeconds: 300, max: 5 },
    summarise: { windowSeconds: 3600, max: 2 },
    log_run: { windowSeconds: 3600, max: 2 },
    edit_run: { windowSeconds: 3600, max: 2 },
    set_goal: { windowSeconds: 3600, max: 2 },
    run_review: { windowSeconds: 86_400, max: 2 },
    today_line: { windowSeconds: 86_400, max: 2 },
    plan_line: { windowSeconds: 86_400, max: 2 },
    check_in: { windowSeconds: 86_400, max: 2 },
    lift_chat: { windowSeconds: 300, max: 5 },
    lift_summarise: { windowSeconds: 3600, max: 2 },
    lift_plan: { windowSeconds: 3600, max: 6 },
    lift_intake: { windowSeconds: 300, max: 3 },
    lift_swap: { windowSeconds: 3600, max: 3 },
  },
  dailyRequests: { windowSeconds: 86_400, max: 10 },
  // One window in the fixture, so the existing single-cap assertions keep
  // testing exactly what they always did. Multi-window behaviour is asserted
  // separately below, against configs that declare more than one.
  spend: [{ windowSeconds: 86_400, credits: 1, scope: "daily_spend" }],
  fallbackCreditsPerMillionTokens: 2,
};

/// The ceiling for one named window, so a test names the window it means
/// rather than indexing into the array.
function credits(config: LimitConfig, scope: string): number | undefined {
  return config.spend.find((r) => r.scope === scope)?.credits;
}

/// The same lookup where a missing scope is a test bug rather than a value, so
/// the result can be compared arithmetically without narrowing at every site.
function creditsOf(config: LimitConfig, scope: string): number {
  const found = credits(config, scope);
  if (found === undefined) throw new Error(`no spend rule for ${scope}`);
  return found;
}

/// A tier's shipped ceilings, with nothing from the environment.
function shipped(tier: Tier): LimitConfig {
  return configFromEnv(() => undefined, tier);
}

/// `n` calls on `surface`, spaced `spacingMs` apart, the most recent
/// `offsetMs` before now.
function rows(
  surface: Surface,
  n: number,
  { offsetMs = 0, spacingMs = 1000, cost = 0 } = {},
): UsageRow[] {
  return Array.from({ length: n }, (_, i) => ({
    atMs: NOW - offsetMs - i * spacingMs,
    surface,
    costCredits: cost,
  }));
}

function denial(decision: ReturnType<typeof decide>) {
  assert(!decision.allowed, "expected the request to be refused");
  return decision;
}

// ---- surface guard ---------------------------------------------------------

Deno.test("isSurface accepts the wired surfaces and nothing else", () => {
  for (
    const s of ["intake", "skeleton", "week", "adapt", "chat", "summarise"]
  ) {
    assert(isSurface(s), `${s} should be a surface`);
  }
  for (
    const s of ["rationale", "checkin", "summarize", "", "INTAKE", null, 7, {}]
  ) {
    assert(!isSurface(s), `${JSON.stringify(s)} should not be a surface`);
  }
});

// ---- the happy path --------------------------------------------------------

Deno.test("a first-ever request is allowed", () => {
  assertEquals(decide("intake", [], NOW, TEST_LIMITS), { allowed: true });
});

Deno.test("usage below every ceiling is allowed", () => {
  const history = [
    ...rows("intake", 2, { offsetMs: MINUTE, cost: 0.01 }),
    ...rows("week", 3, { offsetMs: 10 * MINUTE, cost: 0.05 }),
  ];
  assertEquals(decide("intake", history, NOW, TEST_LIMITS), { allowed: true });
});

// ---- per-surface rate limiting ---------------------------------------------

Deno.test("a surface is limited at its own max, not a shared one", () => {
  // Two skeletons is skeleton's whole hourly allowance...
  const history = rows("skeleton", 2, { offsetMs: MINUTE });
  const refused = denial(decide("skeleton", history, NOW, TEST_LIMITS));
  assertEquals(refused.error, "rate_limited");
  assertEquals(refused.scope, "skeleton");

  // ...but it must not touch a cheap intake turn. This is the whole reason the
  // limits are per surface: one flat number either strangles plan generation or
  // leaves chat wide open.
  assertEquals(decide("intake", history, NOW, TEST_LIMITS), { allowed: true });
});

Deno.test("calls that have aged out of the window do not count", () => {
  // Three intake turns, but all older than the five-minute window.
  const history = rows("intake", 3, { offsetMs: 6 * MINUTE });
  assertEquals(decide("intake", history, NOW, TEST_LIMITS), { allowed: true });
});

Deno.test("the window slides — there is no boundary that doubles the allowance", () => {
  // Two turns just about to expire, one fresh: still three in the window.
  const history = [
    ...rows("intake", 2, { offsetMs: 299_000, spacingMs: 500 }),
    ...rows("intake", 1, { offsetMs: 0 }),
  ];
  assertEquals(
    denial(decide("intake", history, NOW, TEST_LIMITS)).error,
    "rate_limited",
  );

  // One second later the two oldest have left and the request fits.
  assertEquals(decide("intake", history, NOW + 2000, TEST_LIMITS), {
    allowed: true,
  });
});

Deno.test("retry_after is when the request would actually fit", () => {
  // Exactly at the limit: the oldest call must leave the window.
  const history = rows("intake", 3, { offsetMs: 60_000, spacingMs: 30_000 });
  const oldestAgeSeconds = 60 + 60; // third call is 120s old
  const refused = denial(decide("intake", history, NOW, TEST_LIMITS));
  assertEquals(refused.retryAfterSeconds, 300 - oldestAgeSeconds);
});

Deno.test("retry_after accounts for being several calls over the line", () => {
  // Five intake turns against a max of three: two must expire, so the wait is
  // until the third-oldest leaves — not the oldest.
  const history = rows("intake", 5, { offsetMs: 0, spacingMs: 10_000 });
  // Ages: 0s, 10s, 20s, 30s, 40s. Sorted oldest-first, index 5-3 = 2 is the 20s
  // one, which leaves the 300s window in 280s.
  const refused = denial(decide("intake", history, NOW, TEST_LIMITS));
  assertEquals(refused.retryAfterSeconds, 280);
});

Deno.test("retry_after is never zero or negative", () => {
  // A call right on the window edge would otherwise round to 0.
  const history = rows("intake", 3, { offsetMs: 299_999, spacingMs: 0 });
  const refused = denial(decide("intake", history, NOW, TEST_LIMITS));
  assert(refused.retryAfterSeconds >= 1, "retry must be at least a second");
});

Deno.test("a max of zero refuses without dividing by anything", () => {
  const config: LimitConfig = {
    ...TEST_LIMITS,
    perSurface: {
      ...TEST_LIMITS.perSurface,
      adapt: { windowSeconds: 3600, max: 0 },
    },
  };
  const refused = denial(decide("adapt", [], NOW, config));
  assertEquals(refused.error, "rate_limited");
  assertEquals(refused.retryAfterSeconds, 3600);
});

// ---- the daily request backstop --------------------------------------------

Deno.test("the daily ceiling catches a slow loop that dodges every window", () => {
  // Ten calls spread over the day: under every per-surface window, but the
  // whole daily allowance.
  const history = rows("week", 10, { offsetMs: HOUR, spacingMs: 2 * HOUR });
  const refused = denial(decide("intake", history, NOW, TEST_LIMITS));
  assertEquals(refused.error, "rate_limited");
  assertEquals(refused.scope, "daily_requests");
});

Deno.test("the daily ceiling counts every surface together", () => {
  const history = [
    ...rows("intake", 4, { offsetMs: 10 * HOUR, spacingMs: HOUR }),
    ...rows("week", 3, { offsetMs: 5 * HOUR, spacingMs: HOUR }),
    ...rows("adapt", 3, { offsetMs: 2 * HOUR, spacingMs: HOUR }),
  ];
  assertEquals(
    denial(decide("skeleton", history, NOW, TEST_LIMITS)).scope,
    "daily_requests",
  );
});

// ---- the spend cap ---------------------------------------------------------

Deno.test("spend under the cap is allowed", () => {
  const history = rows("week", 3, {
    offsetMs: HOUR,
    spacingMs: HOUR,
    cost: 0.3,
  });
  assertEquals(decide("week", history, NOW, TEST_LIMITS), { allowed: true });
});

Deno.test("reaching the spend cap refuses with its own error code", () => {
  const history = rows("week", 4, {
    offsetMs: HOUR,
    spacingMs: HOUR,
    cost: 0.25,
  });
  const refused = denial(decide("week", history, NOW, TEST_LIMITS));
  assertEquals(refused.error, "spend_cap_reached");
  assertEquals(refused.scope, "daily_spend");
});

Deno.test("the spend cap outranks a rate limit, so retry_after is honest", () => {
  // Both bind: three intake turns in five minutes AND the daily spend. Telling
  // the runner to come back in four minutes would be a lie, because the spend
  // cap still has hours to run.
  const history = rows("intake", 3, {
    offsetMs: MINUTE,
    spacingMs: 1000,
    cost: 0.5,
  });
  const refused = denial(decide("intake", history, NOW, TEST_LIMITS));
  assertEquals(refused.error, "spend_cap_reached");
  assert(
    refused.retryAfterSeconds > 20 * 3600,
    `expected the better part of a day, got ${refused.retryAfterSeconds}s`,
  );
});

Deno.test("spend clears when enough of the oldest cost ages out", () => {
  // 0.6 credits 23h ago, 0.6 credits an hour ago = 1.2, over the cap of 1.
  // Dropping the old one leaves 0.6, so the wait is until it turns 24h.
  const history: UsageRow[] = [
    { atMs: NOW - 23 * HOUR, surface: "week", costCredits: 0.6 },
    { atMs: NOW - 1 * HOUR, surface: "week", costCredits: 0.6 },
  ];
  const refused = denial(decide("week", history, NOW, TEST_LIMITS));
  assertEquals(refused.error, "spend_cap_reached");
  assertEquals(refused.retryAfterSeconds, 3600);
});

Deno.test("spend older than the rolling day does not count", () => {
  const history: UsageRow[] = [
    { atMs: NOW - 25 * HOUR, surface: "week", costCredits: 99 },
  ];
  assertEquals(decide("week", history, NOW, TEST_LIMITS), { allowed: true });
});

Deno.test("a cap of zero refuses everything for a full day", () => {
  const config: LimitConfig = {
    ...TEST_LIMITS,
    spend: [{ windowSeconds: 86_400, credits: 0, scope: "daily_spend" }],
  };
  const refused = denial(decide("week", [], NOW, config));
  assertEquals(refused.error, "spend_cap_reached");
  assertEquals(refused.retryAfterSeconds, 86_400);
});

Deno.test("a negative recorded cost cannot buy back budget", () => {
  const history: UsageRow[] = [
    { atMs: NOW - HOUR, surface: "week", costCredits: 1.5 },
    { atMs: NOW - MINUTE, surface: "week", costCredits: -5 },
  ];
  assertEquals(
    denial(decide("week", history, NOW, TEST_LIMITS)).error,
    "spend_cap_reached",
  );
});

// ---- config ----------------------------------------------------------------

Deno.test("lookback covers the longest window", () => {
  assertEquals(lookbackSeconds(TEST_LIMITS), 86_400);
  assert(
    lookbackSeconds(DEFAULT_LIMITS) >= 86_400,
    "must read back at least the spend period",
  );
});

Deno.test("env overrides are read", () => {
  const env: Record<string, string> = {
    COACH_DAILY_SPEND_LIMIT: "0.25",
    COACH_DAILY_REQUEST_LIMIT: "40",
    COACH_FALLBACK_CREDITS_PER_MTOK: "3.5",
  };
  const config = configFromEnv((k) => env[k], "standard");
  // The legacy un-suffixed key can only tighten, and 0.25 is above standard's
  // shipped 0.15, so the shipped value stands.
  assertEquals(credits(config, "daily_spend"), 0.15);
  assertEquals(config.dailyRequests.max, 40);
  assertEquals(config.fallbackCreditsPerMillionTokens, 3.5);
});

Deno.test("a junk env value keeps the default rather than becoming NaN", () => {
  // NaN is the dangerous direction: every comparison against it is false, so a
  // typo would silently allow unlimited spend.
  for (const junk of ["", "  ", "abc", "-1", "0", "NaN", "1e"]) {
    const config = configFromEnv(
      (k) => (k === "COACH_DAILY_SPEND_LIMIT_STANDARD" ? junk : undefined),
      "standard",
    );
    assertEquals(
      credits(config, "daily_spend"),
      credits(DEFAULT_LIMITS, "daily_spend"),
      `"${junk}" should have fallen back to the default`,
    );
  }
});

Deno.test("an unset environment yields the shipped defaults", () => {
  assertEquals(configFromEnv(() => undefined, "standard"), DEFAULT_LIMITS);
});

// ---- usage accounting ------------------------------------------------------

const ACCOUNTING = {
  creditsPerMillionTokens: 2,
  assumedTokensWhenUnknown: 4096,
};

Deno.test("a reported cost is used verbatim and not estimated", () => {
  const usage = usageFromResponse({
    prompt_tokens: 1200,
    completion_tokens: 800,
    total_tokens: 2000,
    cost: 0.00123,
  }, ACCOUNTING);
  assertEquals(usage.promptTokens, 1200);
  assertEquals(usage.completionTokens, 800);
  assertEquals(usage.totalTokens, 2000);
  assertEquals(usage.costCredits, 0.00123);
  assertEquals(usage.costEstimated, false);
});

Deno.test("a zero reported cost is still a reported cost", () => {
  // A free-tier model really can cost nothing. Estimating over the top of that
  // would invent spend that was never charged.
  const usage = usageFromResponse(
    { prompt_tokens: 10, completion_tokens: 5, cost: 0 },
    ACCOUNTING,
  );
  assertEquals(usage.costCredits, 0);
  assertEquals(usage.costEstimated, false);
});

Deno.test("total_tokens is derived when the provider omits it", () => {
  const usage = usageFromResponse(
    { prompt_tokens: 100, completion_tokens: 50, cost: 0.1 },
    ACCOUNTING,
  );
  assertEquals(usage.totalTokens, 150);
});

Deno.test("a missing cost is estimated from tokens, never treated as free", () => {
  // Otherwise a provider that does not report cost is a hole straight through
  // the spend cap.
  const usage = usageFromResponse(
    { prompt_tokens: 400_000, completion_tokens: 100_000 },
    ACCOUNTING,
  );
  assertEquals(usage.totalTokens, 500_000);
  assertAlmostEquals(usage.costCredits, 1.0, 1e-9); // 0.5M * 2 credits/M
  assertEquals(usage.costEstimated, true);
});

Deno.test("no usage block at all charges the surface's whole token budget", () => {
  for (const absent of [undefined, null, {}, "nope", 42]) {
    const usage = usageFromResponse(absent, ACCOUNTING);
    assertEquals(usage.totalTokens, 0);
    assertAlmostEquals(usage.costCredits, (4096 / 1e6) * 2, 1e-12);
    assertEquals(usage.costEstimated, true);
  }
});

Deno.test("nonsense token counts do not poison the arithmetic", () => {
  const usage = usageFromResponse({
    prompt_tokens: "many",
    completion_tokens: -7,
    total_tokens: Number.NaN,
    cost: "free",
  }, ACCOUNTING);
  assertEquals(usage.promptTokens, 0);
  assertEquals(usage.completionTokens, 0);
  assertEquals(usage.totalTokens, 0);
  assert(Number.isFinite(usage.costCredits), "cost must stay a real number");
  assertEquals(usage.costEstimated, true);
});

Deno.test("a negative reported cost is floored at zero", () => {
  const usage = usageFromResponse(
    { prompt_tokens: 10, completion_tokens: 10, cost: -3 },
    ACCOUNTING,
  );
  assertEquals(usage.costCredits, 0);
});

// ---- usage accounting under BYOK -------------------------------------------
//
// With our own provider key in OpenRouter, `cost` is only OpenRouter's fee and
// the provider's charge arrives as `cost_details.upstream_inference_cost`. The
// failure these are written against is the quiet one: every Claude call
// recorded as free, and a spend cap that never binds.

Deno.test("a call that is not BYOK is recorded exactly as before", () => {
  // OpenRouter reports the upstream figure as 0 or null when it billed the
  // call itself, and `cost` is then the whole charge. Nothing may change here,
  // or the switch would re-price every Gemini call already on the books.
  for (const upstream of [0, null]) {
    const usage = usageFromResponse({
      prompt_tokens: 1200,
      completion_tokens: 800,
      total_tokens: 2000,
      cost: 0.00123,
      is_byok: false,
      cost_details: { upstream_inference_cost: upstream },
    }, ACCOUNTING);
    assertEquals(usage.costCredits, 0.00123);
    assertEquals(usage.costEstimated, false);
  }
});

Deno.test("a BYOK call is charged what the provider billed, not OpenRouter's fee", () => {
  const usage = usageFromResponse({
    prompt_tokens: 1500,
    completion_tokens: 400,
    total_tokens: 1900,
    cost: 0,
    is_byok: true,
    cost_details: { upstream_inference_cost: 0.0004 },
  }, ACCOUNTING);
  assertEquals(usage.costCredits, 0.0004);
  assertEquals(usage.costEstimated, false);
});

Deno.test("a BYOK fee and the provider's charge are added together", () => {
  // Both are real money leaving the account, one to each party.
  const usage = usageFromResponse({
    prompt_tokens: 1500,
    completion_tokens: 400,
    cost: 0.00002,
    is_byok: true,
    cost_details: { upstream_inference_cost: 0.0004 },
  }, ACCOUNTING);
  assertAlmostEquals(usage.costCredits, 0.00042, 1e-12);
  assertEquals(usage.costEstimated, false);
});

Deno.test("an upstream figure that is null, absent or nonsense is ignored", () => {
  // A junk figure can neither buy back budget (negative) nor poison the sum.
  for (
    const details of [
      { upstream_inference_cost: null },
      { upstream_inference_cost: -0.5 },
      { upstream_inference_cost: Number.NaN },
      { upstream_inference_cost: Number.POSITIVE_INFINITY },
      { upstream_inference_cost: "0.0004" },
      {},
      null,
      "nope",
      undefined,
    ]
  ) {
    const usage = usageFromResponse(
      {
        prompt_tokens: 10,
        completion_tokens: 5,
        cost: 0.001,
        cost_details: details,
      },
      ACCOUNTING,
    );
    assertEquals(
      usage.costCredits,
      0.001,
      `${JSON.stringify(details)} must not change the cost`,
    );
    assertEquals(usage.costEstimated, false);
  }
});

Deno.test("a BYOK call whose flag went missing is still never free", () => {
  // Without `is_byok` the larger figure is taken, so a call OpenRouter billed
  // to our own key still costs what the provider charged.
  const usage = usageFromResponse({
    prompt_tokens: 10,
    completion_tokens: 5,
    cost: 0,
    cost_details: { upstream_inference_cost: 0.0004 },
  }, ACCOUNTING);
  assertEquals(usage.costCredits, 0.0004);
});

Deno.test("an ordinary call reporting its own cost upstream is counted once", () => {
  // What the 2026-10-09 probe saw on every call OpenRouter served on its own
  // credits: `is_byok` false and the upstream figure equal to `cost`. Adding
  // them priced each call twice; the figure must be the cost alone.
  const usage = usageFromResponse({
    prompt_tokens: 914,
    completion_tokens: 835,
    total_tokens: 1749,
    cost: 0.0005089,
    is_byok: false,
    cost_details: { upstream_inference_cost: 0.0005089 },
  }, ACCOUNTING);
  assertEquals(usage.costCredits, 0.0005089);
  assertEquals(usage.costEstimated, false);
});

Deno.test("an upstream cost with no cost beside it is estimated, never free", () => {
  // The provider's charge is real, but OpenRouter's fee is missing, so the row
  // is not a billed total. It is never recorded below what the provider took.
  const usage = usageFromResponse({
    prompt_tokens: 100,
    completion_tokens: 50,
    is_byok: true,
    cost_details: { upstream_inference_cost: 0.0004 },
  }, ACCOUNTING);
  // The token estimate is 150 / 1M * 2 = 0.0003, below what was billed.
  assertEquals(usage.costCredits, 0.0004);
  assertEquals(usage.costEstimated, true);
});

Deno.test("an upstream cost with no cost never undercuts the token estimate", () => {
  // The other way round: a tiny upstream figure on a big call must not price it
  // below what a missing `cost` was charged at before BYOK existed.
  const usage = usageFromResponse({
    prompt_tokens: 400_000,
    completion_tokens: 100_000,
    cost_details: { upstream_inference_cost: 0.0004 },
  }, ACCOUNTING);
  assertAlmostEquals(usage.costCredits, 1.0, 1e-9); // 0.5M * 2 credits/M
  assertEquals(usage.costEstimated, true);
});

// ---- the shipped defaults are sane ----------------------------------------

Deno.test("the shipped defaults permit a real onboarding conversation", () => {
  // Onboarding is four to five turns (INTAKE_INSTRUCTIONS), and a runner may
  // restart it. Six turns back to back must not be refused.
  let history: UsageRow[] = [];
  for (let i = 0; i < 6; i++) {
    const at = NOW + i * 15_000;
    assertEquals(
      decide("intake", history, at, DEFAULT_LIMITS),
      { allowed: true },
      `turn ${i + 1} should be allowed`,
    );
    history = [...history, {
      atMs: at,
      surface: "intake",
      costCredits: 0.0003,
    }];
  }
});

Deno.test("the shipped defaults permit a plan generation burst", () => {
  // One skeleton plus a first-time backfill of several weeks, each with the
  // validator's second attempt: PlanService retries twice before falling back.
  let history: UsageRow[] = [];
  const call = (surface: Surface, at: number) => {
    assertEquals(
      decide(surface, history, at, DEFAULT_LIMITS),
      { allowed: true },
      `${surface} at +${(at - NOW) / 1000}s should be allowed`,
    );
    history = [...history, { atMs: at, surface, costCredits: 0.002 }];
  };

  let t = NOW;
  for (let attempt = 0; attempt < 2; attempt++) call("skeleton", t += 5000);
  for (let week = 0; week < 6; week++) {
    for (let attempt = 0; attempt < 2; attempt++) call("week", t += 5000);
  }
});

Deno.test("the shipped defaults permit a real conversation", () => {
  // A runner typing every twenty-five seconds for five minutes. Chat is the
  // cheapest surface and the one they touch most, so the ceiling has to sit
  // above any human conversation pace or it becomes the product's speed limit.
  let history: UsageRow[] = [];
  for (let i = 0; i < 12; i++) {
    const at = NOW + i * 25_000;
    assertEquals(
      decide("chat", history, at, DEFAULT_LIMITS),
      { allowed: true },
      `message ${i + 1} should be allowed`,
    );
    history = [...history, { atMs: at, surface: "chat", costCredits: 0.0004 }];
  }
});

Deno.test("five questions that each take both lookup rounds fit in five minutes", () => {
  // A lookup round is a chat call, so a turn is up to three of them. This is
  // the deepest anybody can ask, and past it the runner is told to wait.
  let history: UsageRow[] = [];
  for (let i = 0; i < 15; i++) {
    const at = NOW + i * 15_000;
    assertEquals(
      decide("chat", history, at, DEFAULT_LIMITS),
      { allowed: true },
      `call ${i + 1} should be allowed`,
    );
    history = [...history, { atMs: at, surface: "chat", costCredits: 0.0004 }];
  }
  assertEquals(
    denial(decide("chat", history, NOW + 15 * 15_000, DEFAULT_LIMITS)).scope,
    "chat",
  );
});

Deno.test("a client looping the chat surface is stopped without touching the plan", () => {
  const history = rows("chat", 15, { spacingMs: 1000 });
  const refused = denial(decide("chat", history, NOW, DEFAULT_LIMITS));
  assertEquals(refused.error, "rate_limited");
  assertEquals(refused.scope, "chat");
  // A runner who has talked their way to the chat ceiling can still have a week
  // generated. That is the whole reason the limits are per surface.
  assertEquals(decide("week", history, NOW, DEFAULT_LIMITS), { allowed: true });
});

Deno.test("summarising after every turn hits the wall, by design", () => {
  // The rolling memory is regenerated when a conversation ends, not per turn.
  // Per-turn summarising is a re-encode of a re-encode, which is the failure the
  // surface exists to avoid, and it is also the most expensive way to use it.
  // Six an hour covers six conversations plus a retry.
  const history = rows("summarise", 6, { spacingMs: 60_000 });
  const refused = denial(decide("summarise", history, NOW, DEFAULT_LIMITS));
  assertEquals(refused.error, "rate_limited");
  assertEquals(refused.scope, "summarise");
  // And it never costs the runner the conversation itself.
  assertEquals(decide("chat", history, NOW, DEFAULT_LIMITS), { allowed: true });
});

Deno.test("a heavy but honest day of coaching fits under the daily backstop", () => {
  // Onboarding, a plan, a talkative day, and the memories written after it. The
  // 120/day ceiling exists for a client bug, not for a keen runner.
  //
  // Spend is lifted out of the way here ON PURPOSE. This test is about the
  // REQUEST backstop, and once the ceilings became per-tier the same day also
  // began tripping standard's daily *money* cap — two different limits failing
  // one assertion, which would have made this test lie about which one moved.
  // What that day costs, and which tiers admit it, is pinned separately below.
  const noMoneyCeiling: LimitConfig = {
    ...DEFAULT_LIMITS,
    spend: DEFAULT_LIMITS.spend.map((r) => ({ ...r, credits: 1_000 })),
  };
  const day: [Surface, number, number][] = [
    // surface, calls, minutes between them
    ["intake", 6, 0.5],
    ["skeleton", 2, 1],
    ["week", 12, 5],
    ["chat", 40, 5],
    ["summarise", 6, 30],
    ["adapt", 4, 15],
  ];

  let history: UsageRow[] = [];
  let at = NOW;
  let calls = 0;
  for (const [surface, count, spacingMinutes] of day) {
    for (let i = 0; i < count; i++) {
      assertEquals(
        decide(surface, history, at, noMoneyCeiling),
        { allowed: true },
        `${surface} call ${i + 1} should be allowed`,
      );
      history = [...history, { atMs: at, surface, costCredits: 0.002 }];
      at += spacingMinutes * MINUTE;
      calls++;
    }
  }

  assert(
    calls < DEFAULT_LIMITS.dailyRequests.max,
    `a real day is ${calls} calls; the backstop must sit above it`,
  );
  assert(at - NOW < 24 * HOUR, "the whole day must fall inside one window");
});

// ---- several spend windows at once ------------------------------------------
//
// The reason these exist: a daily cap alone silently authorises thirty times
// itself over a month, and a month is the unit a subscription is billed in.

const MULTI: LimitConfig = {
  ...TEST_LIMITS,
  spend: [
    { windowSeconds: 86_400, credits: 1, scope: "daily_spend" },
    { windowSeconds: 7 * 86_400, credits: 2, scope: "weekly_spend" },
    { windowSeconds: 30 * 86_400, credits: 3, scope: "monthly_spend" },
  ],
};

Deno.test("a month's worth of small days is stopped by the monthly ceiling", () => {
  // Twenty days at 0.2 each: never near the daily cap of 1, never near the
  // weekly cap of 2, comfortably past the monthly cap of 3. This is the case a
  // single daily cap cannot catch. (Deliberately clear of the cap rather than
  // exactly on it — summing 0.15 twenty times lands just under 3 in binary
  // floating point, which would test the arithmetic rather than the rule.)
  const history: UsageRow[] = Array.from({ length: 20 }, (_, i) => ({
    atMs: NOW - (i + 1) * 24 * HOUR,
    surface: "chat",
    costCredits: 0.2,
  }));
  const refused = denial(decide("chat", history, NOW, MULTI));
  assertEquals(refused.error, "spend_cap_reached");
  assertEquals(refused.scope, "monthly_spend");
});

Deno.test("the ceiling that clears last is the one reported", () => {
  // Breaches daily (1) and monthly (3) together. The daily window clears in
  // about a day; the monthly one holds for weeks, so reporting the daily
  // retry-after would send the runner back to a refusal.
  const history: UsageRow[] = [
    { atMs: NOW - 2 * HOUR, surface: "chat", costCredits: 1.2 },
    ...Array.from({ length: 10 }, (_, i) => ({
      atMs: NOW - (i + 2) * 24 * HOUR,
      surface: "chat",
      costCredits: 0.25,
    })),
  ];
  const refused = denial(decide("chat", history, NOW, MULTI));
  assertEquals(refused.scope, "monthly_spend");
  assert(
    refused.retryAfterSeconds > 86_400,
    `expected the monthly window, got ${refused.retryAfterSeconds}s`,
  );
});

Deno.test("spend outside every window does not count", () => {
  const history: UsageRow[] = [
    { atMs: NOW - 31 * 24 * HOUR, surface: "chat", costCredits: 99 },
  ];
  assertEquals(decide("chat", history, NOW, MULTI), { allowed: true });
});

Deno.test("lookback reaches the longest spend window, not just a day", () => {
  // If this ever regresses, the store reads too short a history and the long
  // ceilings silently stop binding. The SQL prune must outlive it too.
  assertEquals(lookbackSeconds(MULTI), 30 * 86_400);
  assert(lookbackSeconds(DEFAULT_LIMITS) >= 30 * 86_400);
});

Deno.test("each spend window has its own env override", () => {
  const env: Record<string, string> = {
    COACH_DAILY_SPEND_LIMIT_SHARP: "0.1",
    COACH_WEEKLY_SPEND_LIMIT_SHARP: "0.4",
    COACH_MONTHLY_SPEND_LIMIT_SHARP: "1.2",
  };
  const config = configFromEnv((k) => env[k], "sharp");
  assertEquals(credits(config, "daily_spend"), 0.1);
  assertEquals(credits(config, "weekly_spend"), 0.4);
  assertEquals(credits(config, "monthly_spend"), 1.2);
});

Deno.test("the shipped defaults are ordered day <= week <= month", () => {
  // Not arithmetic for its own sake: a monthly ceiling below the daily one
  // would make the daily ceiling unreachable and the config a lie.
  const by = (s: string) => credits(DEFAULT_LIMITS, s) ?? 0;
  assert(by("daily_spend") <= by("weekly_spend"), "day must not exceed week");
  assert(
    by("weekly_spend") <= by("monthly_spend"),
    "week must not exceed month",
  );
});

// ---- what a tier costs and buys (ADR-0029) ---------------------------------

Deno.test("each tier gets its own ceilings, and they climb with the price", () => {
  const free = shipped("free");
  const standard = shipped("standard");
  const sharp = shipped("sharp");

  for (const scope of ["daily_spend", "weekly_spend", "monthly_spend"]) {
    assert(
      creditsOf(free, scope) < creditsOf(standard, scope),
      `free must be under standard for ${scope}`,
    );
    assert(
      creditsOf(standard, scope) < creditsOf(sharp, scope),
      `standard must be under sharp for ${scope}`,
    );
  }
  assert(free.dailyRequests.max < standard.dailyRequests.max);
  assert(standard.dailyRequests.max < sharp.dailyRequests.max);
});

Deno.test("every monthly ceiling sits under what its tier actually earns", () => {
  // ADR-0015's whole argument, and the reason ADR-0029 does the VAT and Apple
  // arithmetic rather than picking round numbers. Net of 20% VAT and Apple's
  // 15%, converted at a pessimistic 1.20 USD/GBP.
  const netUsdPerMonth: Record<string, number> = {
    free: 0,
    standard: 0.85,
    sharp: 2.56,
  };
  for (const [tier, revenue] of Object.entries(netUsdPerMonth)) {
    const monthly = creditsOf(shipped(tier as Tier), "monthly_spend");
    if (revenue === 0) {
      // The free tier earns nothing, so there is no ratio to hold — only that
      // it stays small enough to be acquisition spend rather than a business.
      assert(monthly <= 0.1, "the free ceiling is acquisition cost, keep it small");
      continue;
    }
    assert(
      monthly < revenue,
      `${tier}: monthly ceiling ${monthly} must sit under net revenue ${revenue}`,
    );
    assert(
      monthly / revenue <= 0.8,
      `${tier}: ${monthly}/${revenue} leaves too little for everything else`,
    );
  }
});

Deno.test("an unknown tier gets the cheapest ceilings, never the dearest", () => {
  // Same direction as tierFor's fallback: a bug must not be able to bill at the
  // sharp rate. The default argument matters too — a caller that forgets to
  // pass a tier gets free, not standard.
  const free = shipped("free");
  assertEquals(configFromEnv(() => undefined), free);
  const bogus = shipped("enterprise" as Tier);
  assertEquals(creditsOf(bogus, "monthly_spend"), creditsOf(free, "monthly_spend"));
  assertEquals(bogus.dailyRequests.max, free.dailyRequests.max);
});

Deno.test("the legacy un-suffixed spend secret can only tighten", () => {
  // It predates tiers. Letting it win outright would hand the free tier
  // whatever number was chosen when there was only one config, which is the
  // direction that costs money.
  const tighter = configFromEnv(
    (k) => (k === "COACH_MONTHLY_SPEND_LIMIT" ? "0.05" : undefined),
    "sharp",
  );
  assertEquals(credits(tighter, "monthly_spend"), 0.05);

  const looser = configFromEnv(
    (k) => (k === "COACH_MONTHLY_SPEND_LIMIT" ? "99" : undefined),
    "free",
  );
  assertEquals(credits(looser, "monthly_spend"), 0.1);
});

Deno.test("a heavy day costs about £1's worth, and that is what £1 buys", () => {
  // The trade-off ADR-0029 records, as an assertion rather than a paragraph.
  // The day from the backstop test above: onboarding, a plan, forty chat turns
  // and the memories after it, at the 0.002/call this suite assumes throughout.
  const HEAVY_DAY_CALLS = 6 + 2 + 12 + 40 + 6 + 4;
  const cost = HEAVY_DAY_CALLS * 0.002;

  const dailyFor = (t: Tier) => creditsOf(shipped(t), "daily_spend");

  assert(cost > dailyFor("free"), "the free tier must not fund a day like this");
  assert(
    cost < dailyFor("standard"),
    `£1 should admit one heavy day: ${cost} vs ${dailyFor("standard")}`,
  );
  assert(
    creditsOf(shipped("sharp"), "monthly_spend") > cost * 3,
    "£3 should admit several such days in a month",
  );
});
