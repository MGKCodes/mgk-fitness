// The gate every model call passes: read what this person has spent, decide.
//
// Out of index.ts so a test can hold the one property that matters here, which
// is that it fails CLOSED. Spending money we cannot account for is the exact
// failure ADR-0007 exists to prevent, and the client degrades gracefully: plan
// surfaces fall back to the deterministic builder, so a refused call costs a
// provisional week, not a broken app.

import {
  decide,
  type Denial,
  type LimitConfig,
  lookbackSeconds,
  type Surface,
} from "./limits.ts";
import type { UsageStore } from "./usage_store.ts";

/** Over a limit (a 429), or the limiter could not be asked (a 503). */
export type GateRefusal =
  | { denial: Denial }
  | { body: { error: string; reason?: string } };

/**
 * May this call spend tokens? `null` is yes.
 *
 * Reads the ledger afresh each time, so a second call in one request is judged
 * with the first one already counted.
 */
export async function gate(
  store: Pick<UsageStore, "window">,
  userId: string,
  surface: Surface,
  limits: LimitConfig,
  nowMs: number = Date.now(),
): Promise<GateRefusal | null> {
  const snapshot = await store.window(
    userId,
    nowMs - lookbackSeconds(limits) * 1000,
  );
  // Told apart so a missing migration cannot be mistaken for a database wobble.
  if (snapshot.status === "not_installed") {
    return {
      body: { error: "coach_not_configured", reason: "limiter_unavailable" },
    };
  }
  if (snapshot.status !== "ok") return { body: { error: "coach_unavailable" } };

  const decision = decide(surface, snapshot.rows, nowMs, limits);
  return decision.allowed ? null : {
    denial: {
      error: decision.error,
      scope: decision.scope,
      retryAfterSeconds: decision.retryAfterSeconds,
    },
  };
}
