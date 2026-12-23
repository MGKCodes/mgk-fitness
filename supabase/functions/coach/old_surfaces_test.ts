// What builds already in the stores send must reach the model unchanged when a
// surface is added. One hash per surface Run had before 2.0.0's screens did.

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
  skeleton: [{ profile: PROFILE, violations: ["week 2 is too long"] }, "d737e40ef83766713ba05ac484fc0a40b8d71b2a16de41ee20a865c6043ad3c7"],
  week: [{ slot: SLOT, profile: PROFILE }, "671795c39570b9d0b436e84ce52d32502485219538f76b5688697e83bfe9b1e6"],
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
