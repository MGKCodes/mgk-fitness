// Unit tests for the lifting log the coach is handed.
//
// Two things are being protected. One is that a warm-up never reaches the
// coach as a top set, because everything it says afterwards is derived from
// what it thinks the lifter can lift. The other is that the read is scoped by
// RLS rather than by this file.
//
//     deno test

import { assert, assertEquals } from "jsr:@std/assert@1";

import {
  LiftLog,
  MAX_LIFT_BRIEF_CHARS,
  readLiftPlan,
  RECENT_WORKOUTS,
  renderLiftBrief,
  renderLiftLog,
  renderLiftPlan,
  renderLiftTrends,
  TREND_LIFTS,
  TREND_WORKOUTS,
} from "./lift_log.ts";

function session(
  name: string,
  startedAt: string,
  exercises: unknown[],
): Record<string, unknown> {
  return { name, started_at: startedAt, exercises };
}

const working = (weight: number, reps: number) => ({
  reps,
  weight_kg: weight,
  set_type: "working",
  is_completed: true,
});

// ---- rendering --------------------------------------------------------------

Deno.test("a session renders as a date, a name, and its working sets", () => {
  assertEquals(
    renderLiftLog([
      session("Push", "2026-08-05T18:30:00+00:00", [
        { name: "Bench press", sets: [working(80, 5), working(82.5, 3)] },
      ]),
    ]),
    "2026-08-05 Push\n  Bench press: 80kg x5, 82.5kg x3",
  );
});

Deno.test("warm-ups and unticked sets are not training", () => {
  // The definition of "counts" has to match the app's, because a coach that
  // reads a warm-up as a top set will prescribe from it.
  assertEquals(
    renderLiftLog([
      session("Push", "2026-08-05T18:30:00Z", [
        {
          name: "Bench press",
          sets: [
            { ...working(40, 10), set_type: "warmup" },
            { ...working(80, 5), is_completed: false },
            working(80, 5),
          ],
        },
      ]),
    ]),
    "2026-08-05 Push\n  Bench press: 80kg x5",
  );
});

Deno.test("a session with nothing that counts is dropped entirely", () => {
  // Not listed with an empty body. An abandoned session is not a fact about
  // someone's training, and a model handed a run of them will find a pattern.
  assertEquals(
    renderLiftLog([
      session("Push", "2026-08-05T18:30:00Z", [
        {
          name: "Bench press",
          sets: [{ ...working(40, 10), set_type: "warmup" }],
        },
      ]),
      session("Pull", "2026-08-02T18:30:00Z", [
        { name: "Deadlift", sets: [working(140, 5)] },
      ]),
    ]),
    "2026-08-02 Pull\n  Deadlift: 140kg x5",
  );
});

Deno.test("a zero weight is bodyweight, not a failure to load the bar", () => {
  // `lift.sets.weight_kg` defaults to 0 and that is how a chin-up is stored.
  assertEquals(
    renderLiftLog([
      session("Pull", "2026-08-02T18:30:00Z", [
        { name: "Chin-up", sets: [working(0, 8)] },
      ]),
    ]),
    "2026-08-02 Pull\n  Chin-up: bodyweight x8",
  );
});

Deno.test("an unnamed session still renders its date and its sets", () => {
  assertEquals(
    renderLiftLog([
      session("", "2026-08-02T18:30:00Z", [
        { name: "Squat", sets: [working(100, 5)] },
      ]),
    ]),
    "2026-08-02\n  Squat: 100kg x5",
  );
});

Deno.test("malformed rows are dropped rather than rendered as nulls", () => {
  // Everything here has arrived over the wire. A "nullkg xnull" in the prompt
  // is a number the model will happily reason from.
  assertEquals(renderLiftLog(null), "");
  assertEquals(renderLiftLog("nope"), "");
  assertEquals(renderLiftLog([null, 3, "x"]), "");
  assertEquals(
    renderLiftLog([
      session("Push", "2026-08-05T18:30:00Z", [
        { name: "Bench press", sets: [{ ...working(80, 5), weight_kg: null }] },
      ]),
    ]),
    "2026-08-05 Push\n  Bench press: bodyweight x5",
  );
});

// ---- what the log adds up to -------------------------------------------------
//
// The coach may not do arithmetic on the log, so the arithmetic is done for it.
// What is protected here is that the figures are the app's own: the top set the
// app would name, and the count the plan screen shows.

const NOW = new Date("2026-12-21T18:00:00Z");
const HOUR = 3_600_000;
const DAY = 24 * HOUR;

/** A session [ms] before NOW, newest-first order being the caller's job. */
function ago(ms: number, exercises: unknown[], name = "Upper") {
  return session(name, new Date(NOW.getTime() - ms).toISOString(), exercises);
}

const bench = (...sets: unknown[]) => ({ name: "Bench press", sets });

Deno.test("how often they train is counted back from now, not off dates", () => {
  const out = renderLiftTrends([
    ago(14 * HOUR, [bench(working(80, 5))]),
    ago(3 * DAY, [bench(working(80, 5))]),
    ago(9 * DAY, [bench(working(80, 5))]),
    ago(30 * DAY, [bench(working(80, 5))]),
  ], NOW);

  const lines = out.split("\n");
  assertEquals(
    lines[0],
    "Worked out by the app from 4 sessions, the oldest 4 weeks ago. " +
      "Counted, not estimated:",
  );
  // Yesterday evening is fourteen hours ago wherever the phone is. "Today" or
  // "yesterday" would need the lifter's date, which Lift does not send.
  assertEquals(lines[1], "- Last session 14 hours ago.");
  // The session thirty days back is in none of the four weeks.
  assertEquals(
    lines[2],
    "- Sessions in each of the last four weeks, oldest first: 0, 0, 1, 2. " +
      "The last is the seven days up to now.",
  );
});

Deno.test("a lift's line is its top sets, its best, and how long since it moved", () => {
  // Newest first, as the read returns them. Tops, oldest first: 80x5, 82.5x5,
  // 85x5, 85x5, 85x4.
  const out = renderLiftTrends([
    ago(1 * DAY, [bench(working(85, 4), working(80, 6))]),
    ago(4 * DAY, [bench(working(85, 5))]),
    ago(8 * DAY, [bench(working(85, 5), working(85, 3))]),
    ago(11 * DAY, [bench(working(82.5, 5))]),
    ago(15 * DAY, [bench(working(80, 5))]),
  ], NOW);

  assert(
    out.includes(
      "- Bench press, top set in each of 5 sessions, oldest first: " +
        "80kg x5, 82.5kg x5, 85kg x5, 85kg x5, 85kg x4. " +
        // The first time 85 for 5 was done, not the time it was matched.
        "Best 85kg x5, 8 days ago. " +
        // SlotHistory.of's count: the latest did not beat the one before, nor
        // did that one. A lighter session is a hold, not a step back.
        "2 sessions running without beating the one before.",
    ),
    out,
  );
});

Deno.test("a lift that went up last time says so", () => {
  const out = renderLiftTrends([
    ago(1 * DAY, [bench(working(82.5, 5))]),
    ago(4 * DAY, [bench(working(80, 5))]),
  ], NOW);
  assert(out.includes("The last session beat the one before."), out);
});

Deno.test("as heavy for more reps is a lift that moved", () => {
  const out = renderLiftTrends([
    ago(1 * DAY, [bench(working(80, 6))]),
    ago(4 * DAY, [bench(working(80, 5))]),
  ], NOW);
  assert(out.includes("Best 80kg x6, 24 hours ago."), out);
  assert(out.includes("The last session beat the one before."), out);
});

Deno.test("the top set is the heaviest, and the most reps done at it", () => {
  // Two rows of one lift in a session, cased differently, are one lift.
  const out = renderLiftTrends([
    ago(1 * DAY, [
      bench(working(80, 8), working(90, 2)),
      { name: "bench PRESS", sets: [working(90, 3), working(85, 5)] },
    ]),
    ago(4 * DAY, [bench(working(87.5, 3))]),
  ], NOW);
  assert(out.includes("oldest first: 87.5kg x3, 90kg x3."), out);
});

Deno.test("warm-ups, unticked and bodyweight sets are in no top set", () => {
  const out = renderLiftTrends([
    ago(1 * DAY, [
      bench(
        { ...working(140, 5), set_type: "warmup" },
        { ...working(120, 5), is_completed: false },
        working(80, 5),
      ),
      { name: "Chin-up", sets: [working(0, 8)] },
    ]),
    ago(4 * DAY, [
      bench(working(77.5, 5)),
      { name: "Chin-up", sets: [working(0, 7)] },
    ]),
  ], NOW);
  assert(out.includes("oldest first: 77.5kg x5, 80kg x5."), out);
  assertEquals(out.includes("140"), false);
  assertEquals(out.includes("120"), false);
  // No weight to have gone past, so no line: the same as the app.
  assertEquals(out.includes("Chin-up"), false);
});

Deno.test("a lift done once has no trend to report", () => {
  const out = renderLiftTrends([
    ago(1 * DAY, [bench(working(80, 5)), {
      name: "Barbell row",
      sets: [working(60, 8)],
    }]),
    ago(4 * DAY, [bench(working(80, 5))]),
  ], NOW);
  assert(out.includes("- Bench press,"), out);
  assertEquals(out.includes("Barbell row"), false);
});

Deno.test("a long history is its first session and its last five", () => {
  const out = renderLiftTrends(
    [1, 4, 8, 11, 15, 18, 22].map((d, i) =>
      ago(d * DAY, [bench(working(90 - i * 2.5, 5))])
    ),
    NOW,
  );
  assert(
    out.includes(
      "top set in each of 7 sessions, the first was 75kg x5, 3 weeks ago; " +
        "the last 5, oldest first: 80kg x5, 82.5kg x5, 85kg x5, 87.5kg x5, " +
        "90kg x5.",
    ),
    out,
  );
});

Deno.test("only the most-trained lifts get a line, and the rest are counted", () => {
  const names = Array.from({ length: TREND_LIFTS + 3 }, (_, i) => `Lift ${i}`);
  const day = (d: number) =>
    ago(d * DAY, names.map((name) => ({ name, sets: [working(50, 8)] })));
  const out = renderLiftTrends([day(1), day(4)], NOW);

  assertEquals(
    out.split("\n").filter((l) => l.startsWith("- Lift ")).length,
    TREND_LIFTS,
  );
  assert(out.endsWith("- 3 more lifts with a history not listed here."), out);
});

Deno.test("a read cut short inside four weeks does not count the weeks", () => {
  // Forty sessions in twenty days: there may be more behind them, and a week
  // counted from a read that stopped early is a guess written as a fact.
  const rows = Array.from(
    { length: TREND_WORKOUTS },
    (_, i) => ago((i + 1) * 12 * HOUR, [bench(working(80, 5))]),
  );
  assertEquals(
    renderLiftTrends(rows, NOW).includes("last four weeks"),
    false,
  );
  // One fewer and the read reached the start of their log.
  assert(
    renderLiftTrends(rows.slice(1), NOW).includes("last four weeks"),
  );
});

Deno.test("a session nobody trained in is not a session", () => {
  const out = renderLiftTrends([
    ago(2 * HOUR, [bench({ ...working(80, 5), is_completed: false })]),
    ago(3 * DAY, [bench(working(80, 5))]),
  ], NOW);
  assert(out.startsWith("Worked out by the app from 1 session."), out);
  assert(out.includes("- Last session 3 days ago."), out);
});

Deno.test("nothing logged is nothing worked out", () => {
  assertEquals(renderLiftTrends([], NOW), "");
  assertEquals(renderLiftTrends(null, NOW), "");
  assertEquals(renderLiftBrief([], NOW), "");
  // A row with no date cannot be placed in time, so it is in no count.
  assertEquals(
    renderLiftTrends([session("Push", "", [bench(working(80, 5))])], NOW),
    "",
  );
});

Deno.test("the brief is the newest sessions, then what all of them add up to", () => {
  const rows = Array.from(
    { length: RECENT_WORKOUTS + 5 },
    (_, i) => ago((i + 1) * 2 * DAY, [bench(working(100 - i, 5))], `S${i}`),
  );
  const out = renderLiftBrief(rows, NOW);
  const [sessions, trends] = out.split("\n\n");

  // Set by set for the newest ten only.
  assertEquals(
    sessions.split("\n").filter((l) => !l.startsWith("  ")).length,
    10,
  );
  assert(sessions.includes(" S0\n"), sessions);
  assertEquals(sessions.includes(`S${RECENT_WORKOUTS}`), false);
  // But all fifteen are in the arithmetic.
  assert(trends.startsWith("Worked out by the app from 15 sessions"), trends);
  assert(trends.includes("top set in each of 15 sessions"), trends);
});

Deno.test("a long brief loses its oldest sessions, never the end of a line", () => {
  // surfaces.ts clips a brief from the end, which is where the trends are.
  const long = "A movement with a name that goes on for quite some time ";
  const rows = Array.from({ length: 12 }, (_, i) =>
    ago(
      (i + 1) * 2 * DAY,
      Array.from({ length: 12 }, (_, j) => ({
        name: `${long}${j}`,
        sets: [working(60, 8), working(60, 8), working(60, 8), working(60, 7)],
      })),
      `S${i}`,
    ));
  const out = renderLiftBrief(rows, NOW);

  assert(out.length <= MAX_LIFT_BRIEF_CHARS, String(out.length));
  assert(out.includes(" S0\n"), "the newest session is kept");
  assertEquals(out.includes(" S9\n"), false);
  assert(
    out.endsWith("more lifts with a history not listed here."),
    out.slice(-200),
  );
});

// ---- the read ---------------------------------------------------------------

Deno.test("the log is read as the caller, in the lift schema", () => {
  // The Authorization header is the CALLER's, not the service key: RLS decides
  // which sessions the coach can see, and a coach that can read somebody
  // else's log is one bypass away from being the worst bug in the product.
  let seen: { url: string; headers: Headers } | null = null;
  const log = new LiftLog("https://db", "anon-key", (url, init) => {
    seen = { url: String(url), headers: new Headers(init?.headers) };
    return Promise.resolve(
      new Response(
        JSON.stringify([
          session("Push", "2026-08-05T18:30:00Z", [
            { name: "Bench press", sets: [working(80, 5)] },
          ]),
        ]),
        { status: 200 },
      ),
    );
  });

  const now = new Date("2026-08-06T08:30:00Z");
  return log.recent("Bearer caller-jwt", now).then((rendered) => {
    assertEquals(
      rendered,
      "2026-08-05 Push\n  Bench press: 80kg x5\n\n" +
        "Worked out by the app from 1 session. Counted, not estimated:\n" +
        "- Last session 14 hours ago.\n" +
        "- Sessions in each of the last four weeks, oldest first: 0, 0, 0, 1. " +
        "The last is the seven days up to now.",
    );
    const call = seen!;
    assertEquals(call.headers.get("Authorization"), "Bearer caller-jwt");
    assertEquals(call.headers.get("apikey"), "anon-key");
    assertEquals(call.headers.get("Accept-Profile"), "lift");
    // Deleted sessions and templates are not training either.
    assert(call.url.includes("deleted_at=is.null"), call.url);
    assert(call.url.includes("is_template=eq.false"), call.url);
    assert(call.url.includes("order=started_at.desc"), call.url);
    // Further back than is written out, so a trend has something to be one of.
    assert(call.url.includes(`limit=${TREND_WORKOUTS}`), call.url);
  });
});

Deno.test("a failed log read answers without the log rather than refusing", () => {
  // The coach can still say something useful, and the prompt tells it to ask
  // rather than assume when it has nothing. Refusing the turn would be worse.
  const failing = new LiftLog(
    "https://db",
    "anon-key",
    () => Promise.resolve(new Response("nope", { status: 400 })),
  );
  const throwing = new LiftLog(
    "https://db",
    "anon-key",
    () => Promise.reject(new Error("socket")),
  );

  return Promise.all([
    failing.recent("Bearer caller-jwt"),
    throwing.recent("Bearer caller-jwt"),
  ]).then(([a, b]) => {
    assertEquals(a, "");
    assertEquals(b, "");
  });
});

// ---- the active plan -------------------------------------------------------

Deno.test("the plan reads as its name, its days and what they said", () => {
  const out = renderLiftPlan([{
    split: "Upper / Lower",
    day_order: ["Upper", "Lower", "Upper", "Lower"],
    available_weekdays: [1, 2, 4, 5],
    goal: "Bench 100kg",
    equipment: "A full gym",
    injury_notes: "Left shoulder, no overhead pressing",
  }]);
  assertEquals(
    out,
    "Plan: Upper / Lower on Mon, Tue, Thu, Fri (Upper, Lower, Upper, Lower)\n" +
      "Training for: Bench 100kg\n" +
      "Trains with: A full gym\n" +
      "Working around: Left shoulder, no overhead pressing",
  );
});

Deno.test("a declined answer is left out, not printed as null", () => {
  const out = renderLiftPlan([{
    split: "Full body",
    day_order: [],
    available_weekdays: [1, 3, 5],
    goal: null,
    equipment: null,
    injury_notes: null,
  }]);
  assertEquals(out, "Plan: Full body on Mon, Wed, Fri");
});

Deno.test("no plan is nothing at all", () => {
  assertEquals(renderLiftPlan([]), "");
  assertEquals(renderLiftPlan(null), "");
});

Deno.test("the plan is read as the caller, active only", async () => {
  let seen: Request | undefined;
  const fake = (input: RequestInfo | URL, init?: RequestInit) => {
    seen = new Request(input, init);
    return Promise.resolve(
      new Response(JSON.stringify([{ split: "Push / Pull / Legs" }])),
    );
  };
  const out = await readLiftPlan(
    "https://x.supabase.co",
    "anon",
    "Bearer user-jwt",
    fake as typeof fetch,
  );
  assertEquals(out, "Plan: Push / Pull / Legs");
  assert(seen);
  assertEquals(seen.headers.get("Authorization"), "Bearer user-jwt");
  assertEquals(seen.headers.get("Accept-Profile"), "lift");
  assert(seen.url.includes("status=eq.active"));
});

Deno.test("a plan that will not load is no plan, not a refused turn", async () => {
  const fake = () => Promise.resolve(new Response("nope", { status: 500 }));
  assertEquals(
    await readLiftPlan("https://x", "anon", "Bearer t", fake as typeof fetch),
    "",
  );
});

Deno.test("nothing to work around is not read back as a constraint", () => {
  for (const none of ["none", "Nothing to work around", "No", "n/a"]) {
    assertEquals(
      renderLiftPlan([{ split: "Full body", injury_notes: none }]),
      "Plan: Full body",
      none,
    );
  }
});
