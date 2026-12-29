// What builds already in the stores send must reach the model unchanged when a
// surface is added: one hash per surface there was before 2.0.0's screens, both
// apps'. It holds the prompt, the schema, the token budget and the routing, for
// one body each and a stand-in model name. Chat with lookups is held in
// lookups_test.ts. Which model, its reasoning and the time limit are not here.

import { assertEquals } from "jsr:@std/assert@1";
import { isSurface } from "./limits.ts";
import { type Body, providerRequest, SURFACES } from "./surfaces.ts";

const DAY = "2026-12-23";

/** Runs `build` with the clock stopped: several prompts say what day it is. */
function onOneDay<T>(build: () => T): T {
  const Real = Date;
  class Stopped extends Real {
    constructor(...args: unknown[]) {
      super(...(args.length ? args : [`${DAY}T12:00:00Z`]) as [string]);
    }
  }
  globalThis.Date = Stopped as unknown as DateConstructor;
  try {
    return build();
  } finally {
    globalThis.Date = Real;
  }
}

const PROFILE = { goal_distance_meters: 21097, days_per_week: 4 };
const WEEK = { sessions: [{ weekday: 2, kind: "easy", distance_meters: 7000 }] };
const SLOT = { index: 1, phase: "base", volume_meters: 32000 };
const TURNS = [
  { role: "user", text: "my knee was sore" },
  { role: "coach", text: "Ease off." },
];

/** A body of the kind each surface is really sent, and the request's hash. */
const OLD: Record<string, [Body, string]> = {
  intake: [{ slots: PROFILE, missing: ["event_date"], history: TURNS }, "9c1f93983ebc1df3f25697c2005f8f09a80e85e656fb0e1351a9df375890d3f6"],
  // skeleton and week changed on 24 December 2026: each gained a sentence that
  // starts "If the profile gives long_run_share". Builds in the stores never
  // send that key, so what they are told to do is what it was.
  skeleton: [{ profile: PROFILE, violations: ["week 2 is too long"] }, "81c0f8f3ec950dee7dcf79db618fcef8e7612c7bdd58d4c7abc0750e8968045a"],
  week: [{ slot: SLOT, profile: PROFILE }, "4b9072083f45dc11f90f43343cb9e1ffb92a3d05d3d8ab5bd7091158f4fa6b61"],
  adapt: [{
    request: "move Thursday",
    week: WEEK,
    slot: SLOT,
    profile: PROFILE,
    week_so_far: { done: [], unplanned: [], missed: [], remaining: [] },
  }, "f3e26c26f0ea97b0d495852aeb8d4f508bb83d2b6be890afd1505d1aaaeae6cc"],
  chat: [{ brief: "Week 4 of 12.", history: TURNS, message: "how am I?" }, "8e507b9f1181b7249186d9651f206d63bbf06aad3748a988a57332da5b516224"],
  summarise: [{ previous: "Works shifts.", transcript: TURNS }, "9bb05cd092c49f9c43097dab271d5a6c5e54305423626327f2e1446a5905784e"],
  log_run: [{ request: "5k in 26 minutes this morning" }, "0a5e2d24a854ab9321edcca30b73e1b719de60cc00f431b4f402a2bdb917dfd5"],
  edit_run: [{ request: "yesterday was 6k" }, "773c7a70b7fb6604a0778575cd6a12523bb906f9e236ba87e235f06b22805875"],
  set_goal: [{ request: "a 10k next month" }, "16da2c10df8511838892129a7fabd916370069a7a80a52f70f4b8576017cd470"],
  lift_intake: [{ slots: { days_per_week: 4 }, history: TURNS }, "a5bc834b65d3e9a725c8a03b7bf81e93167eae69672faf2d49142b805e68504f"],
  lift_plan: [{
    profile: { goal: "get stronger" },
    weekdays: [1, 4],
    catalogue: "Barbell Row",
    brief: "Upper, two days ago.",
    memory: "Trains after work.",
    guidance: "Leave a rep in hand.",
  }, "8b1b3496cbcbf7042d5fc2f57bc30c69eeb44f602ec774d7c262ad1b3148b3ba"],
  lift_swap: [{ message: "the bench is taken" }, "2c32a60f43ee608b3e008c91bf428f439c842f55a97aff600ee179356766f315"],
  // As index.ts leaves it: everything but the message is read on the server.
  lift_chat: [{
    message: "why has my bench stalled?",
    brief: "Upper, two days ago.",
    guidance: "Leave a rep in hand.",
    plan: "Upper and lower.",
    saved: "Push day.",
    memory: "Trains after work.",
    history: TURNS,
  }, "e3370157aa2645ff8dbd0d19c1959566d5060f45aa4ee10856bde3fcc1c73730"],
  lift_summarise: [{ previous: "Works shifts.", transcript: TURNS }, "22a74e068a82554aaa43686e05d8a89e18ff72c184f1b4dad07f8d27da640d71"],
};

for (const [name, [body, hash]] of Object.entries(OLD)) {
  // Hashed from the code as it stood before `run_review` (41b3fce4). A
  // deliberate change to one of these prompts changes its hash: check that the
  // builds in the stores are meant to get it, then put in the one printed.
  Deno.test(`an old app's ${name} is sent to the model as it was`, async () => {
    if (!isSurface(name)) throw new Error(`${name} is gone`);
    const sent = onOneDay(() =>
      JSON.stringify(providerRequest({
        model: "m",
        surface: SURFACES[name],
        body: {
          surface: name,
          ...body,
          local_date: DAY,
          utc_offset_minutes: 0,
        },
      }))
    );
    const digest = await crypto.subtle.digest(
      "SHA-256",
      new TextEncoder().encode(sent),
    );
    const hex = [...new Uint8Array(digest)]
      .map((b) => b.toString(16).padStart(2, "0")).join("");
    assertEquals(hex, hash);
  });
}
