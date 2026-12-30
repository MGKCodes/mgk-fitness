/**
 * Every word these films set that the app does not already say.
 *
 * Today the row says "Thinking…" (coach_conversation.dart, CoachThinking).
 * These are proposed in its place, asked for on 30 December 2026: a small set
 * of running words that take turns, the way Claude Code's waiting words do.
 * None is approved copy until Matthew says so.
 *
 * What a word here may not do:
 *  - say what the coach is reading or checking. When it looks something up,
 *    the row already says so in true words ("lookingUp"), and that line stays
 *    as it is. These words are only for when it is thinking.
 *  - say how far along it is ("nearly there", "home straight"): the wait has
 *    no length the app knows.
 *  - sound like trouble ("catching my breath", "hitting the wall").
 */
export const WAITING = [
  'Lacing up…',
  'Warming up…',
  'Finding a rhythm…',
  'Settling into pace…',
  'Stretching it out…',
  'Picking up the pace…',
];

/** How long each word stays, in seconds: two of the mark's steps. */
export const WORD_FOR = 2.4;

/**
 * The three things the app really does while a plan is made, in order
 * (PlanRepository.create): the model lays out the weeks, then this week's
 * sessions are written, then next week's. Proposed labels, not approved copy.
 * They name a step and nothing else: no seconds, because the app has no
 * honest figure for how long a step takes.
 */
export const STEPS = ['The outline', 'Your first week', 'The week after'];
