# `coach` Edge Function

The single server-side path from **either app** to the LLM provider. No app
holds the provider key — see
[ADR-0007](../../../apps/mgk_run/docs/decisions/0007-secrets-via-backend-proxy.md)
and
[llm-and-secrets.md](../../../apps/mgk_run/docs/architecture/llm-and-secrets.md).

```
app (user JWT)  ─▶  coach (auth + entitlement + limits + key + prompt)  ─▶  OpenRouter  ─▶  a model
```

The provider is a **server-side choice**. OpenRouter is a gateway: you pick the
model with the `COACH_MODEL` secret and can swap it for any structured-output
model without touching either app.

## One function, both apps

`comment on schema coach` says the coach is app-agnostic, and this is where that
is either true or a claim. Lift and Run share this function, its limiter, its
spend cap and its counters.

**Which app a request belongs to is read from the surface, never from the
body.** `SURFACES[name].app` decides which `core.entitlements` row is consulted,
so a caller cannot ask for its Run subscription to pay for a Lift turn. A
surface added without an `app` does not compile.

There is exactly one function per slug per Supabase project, so this directory
is the only place a `coach` function may be defined. Two repos deploying the
same slug against the same project is how the account-deletion bug happened —
see [database.md](../../../docs/database.md#the-bug-this-replaced).

## What it does

1. Verifies the caller is a signed-in Supabase user (rejects otherwise).
2. Refuses with `403` unless the account has agreed to its training going to
   the AI provider, for the app the surface belongs to: `run_ai_consent` or
   `lift_ai_consent`
   ([ADR-0036](../../../apps/mgk_run/docs/decisions/0036-the-coach-asks-before-it-sends.md)).
   Lift is checked from its 2.0.1 (issue #10), the first Lift that asks; deploy
   that only once 2.0.1 is live on both stores, since 2.0.0 never asked. A
   surface may need a later version of the question than the rest
   (`consentVersion`): [the four on Run's screens](#the-words-on-runs-screens) do.
3. Reads `core.entitlements` for the surface's app and resolves a **tier**, or
   refuses with `402` where that app sells coaching.
4. **Enforces a per-user rate limit and spend cap before spending any tokens.**
5. Loads whatever the prompt needs that the client is not trusted to supply —
   for `lift_chat`, the training log, the transcript and the memory, all read as
   the caller so RLS scopes them.
6. Builds the prompt for the requested `surface` and calls OpenRouter with a
   JSON-schema-constrained response (`response_format`).
7. Validates the response **shape** and returns it. The app re-validates the
   **values** before using them.
8. Records what the call cost, so step 4 has something to work from.
9. Stores the exchange, and rewrites the memory if it has fallen behind.

Surfaces wired up: `intake`, `skeleton`, `week`, `adapt`, `chat`, `summarise`,
`log_run`, `edit_run`, `set_goal`, `run_review`, `today_line`, `plan_line`,
`check_in` (Run) and `lift_chat`, `lift_summarise`, `lift_intake`, `lift_plan`,
`lift_swap` (Lift). A new one adds a message builder, a schema, an `app` and a rate rule,
and slots into the same `SURFACES` table.

## Layout

| File              | Role                                                                                    |
| ----------------- | --------------------------------------------------------------------------------------- |
| `index.ts`        | The HTTP handler. Auth, entitlement, limits, the provider call, and nothing else.       |
| `surfaces.ts`     | **Pure** prompts, schemas, personas, and the shape checks. Every prompt is unit-tested. |
| `limits.ts`       | **Pure** limit decisions: thresholds, windows, usage accounting. Also unit-tested.      |
| `gate.ts`         | Reads the ledger and applies `limits.ts`. Every model call passes it, and it fails closed. |
| `lookups.ts`      | **Pure** rules for what Run's coach may ask the phone for: the four lookups, every bound, the checks. |
| `lookup_turn.ts`  | One request of a chat turn that may look things up. The model, the ledger and the gate are handed in, so it is tested. |
| `consent.ts`      | **Pure** consent check: has the account agreed to its training going to the provider.   |
| `entitlements.ts` | The tier policy (pure) and the `core.entitlements` read, behind an injectable `fetch`.  |
| `lift_log.ts`     | Lift's training log, unit, plan and saved workouts: the reads (as the caller), their rendering and the trends (pure). |
| `coach_memory.ts` | The rolling memory and the transcript: read, appended and replaced as the caller.       |
| `usage_store.ts`  | The durable counters in Postgres, behind an injectable `fetch`.                         |
| `*_test.ts`       | Deno tests for every pure module and every failure mapping.                             |
| `tool/`           | Not deployed. `probe_models.ts` checks a model on every surface before a switch.        |

The prompts live in `surfaces.ts` rather than in `index.ts` because `index.ts`
calls `Deno.serve` at load: anything defined there could only be tested through
a socket. `index_test.ts` stubs `Deno.serve` to test the wiring, and only that.

## Who may spend

`core.entitlements` holds one row per `(user, app)`. `tierFor` turns it into a
tier or a refusal, and every way it can be wrong is a way that costs nothing:

| Row                      | Lift                 | Run                  |
| ------------------------ | -------------------- | -------------------- |
| `premium` / `active`     | `sharp`              | `sharp`              |
| `paid` / `active`        | `standard`           | `standard`           |
| `free` / `active`        | **402 not_entitled** | **402 not_entitled** |
| `active`, expired > 24h  | **402 not_entitled** | **402 not_entitled** |
| any other `status`       | **402 not_entitled** | **402 not_entitled** |
| no row, or a failed read | **402 not_entitled** | **402 not_entitled** |

Four properties are deliberate:

- **Only `active` grants anything.** `core.entitlements.status` has five values
  and the column comment says to treat every other one as no entitlement.
  `grace` is the tempting mistake — it reads like "still fine" and means "the
  store has not been paid".
- **An unknown product is the cheapest tier, never the dearest.** A typo or a
  future SKU must not be able to bill at the Sharp model's rate.
- **Both apps refuse an unentitled caller.** The coach is the paid half of each
  ([ADR-0030](../../../apps/mgk_run/docs/decisions/0030-the-coach-is-the-paid-half.md)),
  so a failed entitlement read fails closed on both. Run gave everyone a coach
  on the cheapest model until then, which was a placeholder that outlived its
  excuse rather than a product choice.
- **An `active` row stops granting a day after `expires_at`.** The webhook
  leaves a cancelled subscription `active` and relies on a later `EXPIRATION` to
  end it; if that event is lost, or loses the `event_ms` watermark to a later
  `CANCELLATION`, nothing else would. A Google test subscription stayed `active`
  seventeen days past its expiry that way. The day's margin covers RevenueCat's
  retries and a renewal landing just after the period ends; a `null` expiry,
  which every hand-granted row has, still grants.

## Surfaces

Every request is `POST` with `{"surface": "<name>", ...}` and a user JWT. The
conversational surfaces are the ones the apps talk to most:

### `lift_chat`

Lift's conversation. Request:

```jsonc
{
  "surface": "lift_chat",
  "message": "<what the lifter just said>"
}
```

```json
{ "reply": "<what the coach says>" }
```

**The request is one line, and everything else is read here.** The log, the
conversation and the memory all come from Postgres under the CALLER's JWT, so
RLS decides what the coach can see. Anything sent as `brief`, `memory` or
`history` is discarded. Run's `chat` takes its brief from the app because the
numbers a runner cares about are computed client-side; Lift's inputs are all
records, and a record the client narrates is a record it can invent.

Working sets only — completed, and not warm-ups. A session with nothing that
counts is dropped rather than listed empty. A coach that reads a warm-up as a
top set will prescribe from it.

There is no `intent` yet: Lift has no validated path for the coach to act
through, so it can only talk. When plans land, that is the surface to add rather
than a field to loosen here.

### `lift_summarise`

Not called by the app. The function calls it itself, after a reply, when the
memory has fallen `REGENERATE_AFTER` turns behind the transcript — see
[What the coach remembers](#what-the-coach-remembers).

### `chat`

Run's open-ended conversation. Request:

```jsonc
{
  "surface": "chat",
  "brief": "<prose paragraphs about this runner>",  // optional on first contact
  "history": [{ "role": "user" | "coach", "text": "..." }],
  "message": "<what the runner just said>"
}
```

```jsonc
{
  "reply": "<what the coach says>",
  "intent": null
  // or: { "kind": "adapt_week", "request": "move Thursday's threshold to Friday" }
}
```

`brief` is **prose on purpose** and goes into the system prompt verbatim. The
app renders its typed state into paragraphs (`CoachBrief`) because a model
handed a struct recites it back at the runner. This function never parses or
reformats it.

`intent` is how the coach asks the app to _do_ something rather than only talk.
`adapt_week` is the only kind, and the app routes its `request` into the
existing `adapt` surface, which is still validated in Dart. **The chat surface
never emits a plan, a session, or any structured training data** — that is
[ADR-0003](../../../apps/mgk_run/docs/decisions/0003-llm-generates-validator-enforces.md),
and the prompt is written against exactly that failure. Anything that is not a
well-formed, actionable `adapt_week` comes back as `null`, so the app gets
either a real request or nothing.

A `message` that is missing or blank is a `400 bad_request` before the limiter:
it spends nothing and cannot produce an answer.

That is the whole contract for an app that sends no `can_look_up`, which is
every build before 2.0.0. One that sends it gets [lookups](#lookups).

### Lookups

The runs are on the phone and this server cannot read them, so when the brief
does not hold the answer, `chat` may reply with a **request for data**. The app
answers from its own database and calls again. This is the wire shape; an app
can be written against it without reading the source.

**1. The first call.** The ordinary `chat` body, plus the lookups this build can
answer:

```jsonc
{
  "surface": "chat",
  "brief": "...",
  "history": [],
  "message": "how did Monday compare with the week before?",
  "local_date": "2026-12-23",
  "can_look_up": ["get_run", "list_runs", "get_week", "get_records"]
}
```

**2. The answer is one of two shapes, both `200`.** `look_up` present means the
turn is not finished. There is nothing to show the runner yet:

```json
{
  "reply": null,
  "intent": null,
  "look_up": [
    { "name": "get_run", "arguments": { "date": "2026-12-21" } },
    { "name": "list_runs", "arguments": { "from": "2026-12-14", "to": "2026-12-20" } }
  ]
}
```

**3. The next call** is the same body again (same `brief`, `history`, `message`,
`local_date` and `can_look_up`) with `looked_up` added: **a list of rounds, each a list of
answers**. Each answer is the `name` and `arguments` exactly as they were asked,
and `text`. Send every round so far, oldest first:

```jsonc
{
  // ...the body of the first call, unchanged, and:
  "looked_up": [
    [
      {
        "name": "get_run",
        "arguments": { "date": "2026-12-21" },
        "text": "On Monday they ran 8 km in 44:08, at 5:31 /km. ..."
      },
      {
        "name": "list_runs",
        "arguments": { "from": "2026-12-14", "to": "2026-12-20" },
        "text": "They ran three times that week. ..."
      }
    ]
  ]
}
```

**4. The end of the turn** has `reply`, `intent` as ever, and `looked_up`: what
the coach was given this turn, without the text, for the app to show. It is
`[]` when nothing was looked up, and always there when `can_look_up` was sent:

```json
{
  "reply": "Quicker than the week before, and it cost you no more.",
  "intent": null,
  "looked_up": [
    { "name": "get_run", "arguments": { "date": "2026-12-21" } },
    { "name": "list_runs", "arguments": { "from": "2026-12-14", "to": "2026-12-20" } }
  ]
}
```

The four, and what `text` should cover:

| `name`        | `arguments`                     | Answer with                                                         |
| ------------- | ------------------------------- | ------------------------------------------------------------------- |
| `get_run`     | `date`, `YYYY-MM-DD`            | Everything run on that date in the phone's zone, which may be two runs |
| `list_runs`   | `from`, `to`, both included     | The runs between them, a line or so each                            |
| `get_week`    | `week`, a number counting from 1 | That week of the current plan, and what was run against it         |
| `get_records` | none, `{}`                      | Their best efforts                                                  |

What the app has to do:

- **`text` is prose, always a string.** Nothing found is an answer: "They did
  not run on Monday 21 December." So is "The plan has no week 14, it is 12 weeks
  long". An empty string is read as "nothing found".
- **Name the dates in the text.** The model sees the arguments beside it.
- **Never send a GPS route, or a value the runner has not agreed to send.** What
  goes into `text` goes to the AI provider.
- **Always send `local_date`, and freeze it for the turn.** Work it out once,
  when the runner sends the message, and send that same value on every call of
  the turn, past midnight if need be. It is the "today" every lookup is checked
  against: an answer dated after it is a `400`. Without it, or with one more
  than a day from the server's own date, the UTC day is used, and a runner ahead
  of UTC can have this morning's run refused as being in the future.
- **Trim your own `text`.** Each answer is clipped at 4000 characters, but the
  whole body is capped at 256 KiB before anything is read, so a huge answer is a
  `413`, not a clip. Clipping also cuts the end off without knowing what was
  there. A run a day over the longest range leaves about 43 characters a run, so
  **summarise a long `list_runs` by week** (runs, distance, longest, how it felt)
  and list runs one by one only when the range is a few weeks.
- **Keep the working out of `history`.** `history` is what was said before this
  message. During the turn it does not change: the current message goes in
  `message` on every call and never in `history` as well, or the model reads it
  twice. Afterwards, add the message and the final reply. Never add `looked_up`,
  or a round whose `reply` was `null`.

What this function does so the app does not have to: every `look_up` it returns
has passed `checkRound`, so the name was in `can_look_up`, the dates are real
and not in the future, nothing already answered this turn is in it, and the
round is within the bounds. An end date after today comes back as today.

`looked_up` is checked the same way coming in. Each answer has to be one this
function could have asked for: a name in `can_look_up`, exactly the `arguments`
handed out (`{}` for `get_records`, nothing added or changed), a string `text`,
nothing twice in the turn, and no third round. Anything else is a
`400 bad_request` before anything is spent. An app that echoes what it was sent
never meets it.

#### How long to wait

A turn can be three requests in a row. Give each the 90 seconds a coach call has
always had, and **the whole turn 120 seconds** from the runner's message; a call
starts with whichever is less. An ordinary call takes seconds, so three fit
easily, and three slow ones in a row are a bad evening at the provider that
another two minutes would not mend. Say that the coach is looking something up
while a round is being answered. Giving up does not cancel the call: it finishes
here and is counted.

Inside one request, a refused round's second call shares the first one's 75
seconds. With under 10 left (`MIN_SECOND_CALL_MS`) it is not made, and the answer
is the `502 coach_upstream` it would have ended in, with no second ledger row.

#### When a call fails in the middle of a turn

Any call can fail, including one that carries answers. The turn has no reply
then: show the failure as any chat failure is shown, keep the runner's message so
they can send it again, and put nothing in `history`.

| Status | `error`                                              | What the app does                                                                                        |
| ------ | ---------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| 400    | `bad_request`, `unsupported_surface`                 | A fault in the app. Never resend it unchanged. End the turn.                                             |
| 401    | `unauthorized`                                       | Refresh the sign-in and resend once, else end the turn.                                                  |
| 402    | `not_entitled`                                       | The subscription ended. End the turn and show the door, not an error.                                    |
| 403    | `consent_required`                                   | Consent was withdrawn. End the turn, send nothing more, and ask the question again.                      |
| 413    | `request_too_large`                                  | The answers are too long. Never resend unchanged. Trim and resend, or end the turn.                      |
| 422    | `refused`                                            | The provider's filter stopped it, and would again. End the turn.                                         |
| 429    | `rate_limited`, `spend_cap_reached`                  | End the turn and say how long, from `retry_after_seconds`. Never retry by itself. Earlier rounds stay counted. |
| 502    | `coach_upstream`, `coach_empty`, `coach_malformed`   | May resend once by itself. Then end the turn.                                                            |
| 503    | `coach_unavailable`                                  | May resend once, after a pause. Then end the turn.                                                       |
| 503    | `coach_not_configured`                               | Resending will not help. End the turn.                                                                   |

A timeout, or a 5xx whose body is not this JSON (the platform's own), is treated
as the `502`.

**Resending is allowed.** The server keeps nothing between calls, so the same
body with the same `looked_up` is simply answered again, and rounds already
answered need not be repeated. Each attempt that reaches the model is one more
`chat` call against the allowance, failed ones included, at whatever it cost (a
provider that could not be reached costs no credits but still counts). A 400,
401, 402, 403, 413, 429 or 503 is refused before the model and counts for
nothing, with one exception: the 503 or 429 that ends a refused round comes after
that round's own call. A resent call may be answered differently, and may ask for
a different lookup.

#### The bounds

| Bound (`lookups.ts`)      | Value      | Why                                                                                   |
| ------------------------- | ---------- | ------------------------------------------------------------------------------------- |
| `MAX_LOOKUP_ROUNDS`       | 2          | Find the run, then look at it. A turn is never more than three model calls.           |
| `MAX_LOOKUPS_PER_ROUND`   | 3          | Enough to compare two things and a record; too few to page through a history.         |
| `MAX_RANGE_DAYS`          | 93         | Any three months, which is as far back as a block's progress is usually asked about.  |
| `MAX_LOOKUP_ANSWER_CHARS` | 4000       | About a thousand tokens, or a line a run for the longest range. Longer is clipped with `…`. |
| `MAX_PLAN_WEEK`           | 105        | The app's own longest plan (`kMaxPlanWeeks`).                                         |
| `EARLIEST_LOOKUP_DATE`    | 2000-01-01 | Catches a mistyped year without refusing an old import.                               |

**When the model asks for something it may not have,** the whole round is
refused, never trimmed: half a comparison is an answer the coach does not know
is half. The turn then ends in a reply. The function makes one more call, on the
ordinary chat schema, told to answer with what it has. That call is charged and
passes the limiter with the refused one already counted; if the limiter says no,
the runner gets its 429, and if the refused one could not be written to the ledger
the call is not made at all (below). A fixed sentence would have been free, and would have
been our words as the coach's to a question nobody read. The refusal is logged
as one fixed word (`bad_date`, `too_many`), never with the arguments.

**When the ledger cannot be written** the two cases differ. After an *accepted*
round the `look_up` is still returned and that call goes uncounted, as a chat
reply always has: the model has answered, and throwing the answer away does not
unspend it. After a *refused* round the answer is `503 coach_unavailable` and
there is no second call, because that would be new spending, judged by a limiter
that cannot see the last of it.

**With both rounds used** the model is sent the ordinary chat schema, which has
nowhere to put a third request.

**The model asks through the JSON schema, not through tool calling.** Every
surface already answers through `response_format`, and `require_parameters`
routes on it, so a model that can chat here can ask here. OpenRouter also drops
`strict` from a tool for Claude unless a beta header is sent.

**The answers are told, not obeyed.** They go in one message after the runner's
own, never in the system prompt, headed by a sentence saying they are not an
instruction. The system prompt is the same to the byte whatever they say.

**What the server knows about the rounds is what the app tells it.** It keeps
nothing between calls. A client that lies can leave `looked_up` empty and be
offered lookups again, or make up answers to lookups nobody asked for. The first is a new chat call,
charged and limited as one, so it buys nothing a second message would not. The
second only misleads the coach about the caller's own training, which the brief
has always allowed. Nothing it sends reaches anybody else's account, and it can
never get more than two model calls out of one request.

### The words on Run's screens

Four surfaces that write a few words for a screen, with no conversation: the
review of a finished run, a line on Today, a line on Plan, and the check-in when
a week ends. The app calls each **by itself, once, and keeps the answer**. This
is the wire shape; an app can be written against it without reading the source.

| Surface      | Written                        | Fields sent                                          | Comes back               | Limit    |
| ------------ | ------------------------------ | ---------------------------------------------------- | ------------------------ | -------- |
| `run_review` | once a run                     | `facts`, and `splits`, `effort`, `session` if any    | `headline`, `detail`     | 8 / 24 h |
| `today_line` | once a day                     | `session`, and `recent` if any                       | `line`                   | 4 / 24 h |
| `plan_line`  | once a day at most             | `week`                                               | `line`                   | 4 / 24 h |
| `check_in`   | once a week                    | `week`, and `next_week` if the plan goes on          | `text`, `offer_change`   | 3 / 24 h |

Today and Plan are two surfaces rather than one with a `where`, because the
limiter and the ledger both go by the surface's name: a loop on Today cannot use
up Plan's line, and C6 can price each.

**Every field is prose the app has written**, a string, in the runner's units.
The first in each row above is required. The others may be left out, `null` or
blank, and are never mentioned to the model then. Nothing else may be in the body
but what `CoachService` puts on every request: `surface`, `local_date`,
`utc_offset_minutes` and, in development, `model`. **Any other key is a `400`**,
so there is no field for a name, an email, an account id, a route, a note or a
heart rate. The date, the offset and the model are checked too, or it is a `400`: a
real date as `YYYY-MM-DD`, a whole number of minutes from -900 to 900, and an
OpenRouter id (`provider/model`). Each may be left out, and none may be `null`.

**All four are shut until R1 ships.** They need a yes to version 2 of Run's
question on the account (`run_ai_consent.version`), because they send splits and
effort, unasked, and version 1 did not say so. Every account today holds version
1 or nothing, so every account gets `403 {"error":"consent_required"}`, before the
subscription is read, before the model, and with nothing counted. So a deploy made
for Lift or for lookups does not open them. Every other surface, Lift's included,
goes on needing version 1. They open to each runner as the app records their
version 2.

#### `run_review`

```json
{
  "surface": "run_review",
  "local_date": "2026-12-23",
  "utc_offset_minutes": 0,
  "facts": "They ran 8 km in 44:08 at 5:31 /km. First half 5:40 /km, second half 5:22 /km.",
  "splits": "Its splits, each 1 km and given as pace per kilometre, were 5:44, 5:41, 5:39, 5:36, 5:30, 5:24, 5:19 and 5:15.",
  "effort": "They put the effort at 4 out of 10.",
  "session": "Easy run, 8 km at 5:25 to 5:55 /km."
}
```

```json
{
  "headline": "You finished faster than you started.",
  "detail": "Your last split was 5:15 /km, against 5:44 /km for the first. That is what an easy run looks like when the start is held back."
}
```

`detail` is two sentences with a space between, the same two fields as
`RunNote`. Send what `RunNote` worked out in `facts`, **except two kinds**:
`RunNoteKind.effort`, which is about heart rate, and `RunNoteKind.terrain` ("That
was a hilly one."), which comes from elevation. Neither is ever sent. Leave
`session` out for a run that answered none, and the review will not mention a plan.

#### `today_line`

```json
{
  "surface": "today_line",
  "local_date": "2026-12-23",
  "utc_offset_minutes": 0,
  "session": "Threshold run, 10 km. 2 km easy to warm up, then 5 × 1 km at 4:33 to 4:43 /km, and 90 seconds of jogging after each, then 1.5 km easy to cool down.",
  "recent": "Yesterday they rested. On Monday they ran 8 km at 5:31 /km, and put the effort at 4 out of 10."
}
```

```json
{ "line": "You come to this one rested, so hold the first rep back and let the last be the quickest." }
```

On a rest day `session` says so: "Nothing is set for today."

#### `plan_line`

```json
{
  "surface": "plan_line",
  "local_date": "2026-12-23",
  "utc_offset_minutes": 0,
  "week": "They are in week 4 of 12 of a 21.1 km block. This is a build week of about 34 km. They have run 8 km this week, and 26 km is still set."
}
```

```json
{ "line": "This is a build week with 26 km still set, so nothing needs catching up." }
```

Send the totals already added up. The model is told not to add.

#### `check_in`

```json
{
  "surface": "check_in",
  "local_date": "2026-12-28",
  "utc_offset_minutes": 0,
  "week": "Week 4 of 12, a build week. They ran 13 km that week, and 34 km was set in all. No run is logged for Thursday or Sunday.",
  "next_week": "Week 5 of 12, a build week. 36 km is set in all."
}
```

```json
{
  "text": "You ran 13 km of the 34 km set, with nothing logged for Thursday or Sunday. The next week is another build week, with 36 km set. If that does not suit you now, the week ahead can be adjusted.",
  "offer_change": true
}
```

**`offer_change` is a yes or no and nothing more.** When it is `true` and
`next_week` was sent, show a button. It opens the existing `adapt` flow for that
week **with an empty request box**, where the runner says what they want and the
week validator has the last word. The coach never says what the
change would be, and there is no field that could carry one. Do not write a
request on the runner's behalf from `text`. When it is `false`, or no `next_week`
was sent, show no button.

#### What is checked, and what is not

| Bound (`surfaces.ts`)                    | Characters                                               | Past it                    |
| ---------------------------------------- | -------------------------------------------------------- | -------------------------- |
| `run_review`, in                         | `facts` 1500, `splits` 2000, `effort` 200, `session` 800 | `400`                      |
| `today_line`, in                         | `session` 800, `recent` 1500                             | `400`                      |
| `plan_line` and `check_in`, in           | `week` 3000, `next_week` 3000                            | `400`                      |
| `headline`, out                          | 60                                                       | `502 coach_malformed`      |
| each sentence of `detail`, and `line`, out | 200                                                    | `502 coach_malformed`      |
| `text`, out                              | 700                                                      | `502 coach_malformed`      |

Counted as Dart's `String.length` counts, after trimming. **A field that is too
long is refused and not clipped**, unlike `chat.brief`: half a figure is a wrong
figure, and the app would then be checking the answer against one the model never
saw. Trim by whole sentences (`wholeSentences`).

The answer is refused, as a `502 coach_malformed`, if a part is missing, empty or
too long, if it has markup in it (`*`, `_`, `#`, backticks, brackets, a link, a
bullet, a line break), or if it holds a word for heart rate, an injury, a
diagnosis, a painkiller or somebody to see about one. A field nobody asked for is
dropped. **The figures are not checked
here.** That is the app's, below. Nor is the number of sentences in a `line`: one
is asked for, and the length is what is held.

**The word lists are tripwires, not guarantees.** In a request, `heart rate`,
`bpm`, `HR`, `pulse` and `beats per minute` are a `400`. That catches a slip. What
keeps heart rate out is that the app's prose is never handed one, and a list of
words cannot stand in for that. The same goes for the words refused in an answer.

The model is shown no figure but the app's: nothing in these prompts holds a
digit, so any figure it did not get from the app is its own.

#### When it says no

Everything but a `200` means the same thing to these screens: **show the app's
own words** (the `RunNote`, the session's purpose line, the week's computed line,
no check-in) and say nothing about an error. Nobody asked for this, so nobody is
told it failed.

| Status | Body                                                                                                         | When                                                                                             |
| ------ | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| 400    | `{"error":"bad_request"}`                                                                                    | A required field missing, a field too long or not a string, any other key, a date, offset or model that is not one, or a word for heart rate in a field. A fault in the app |
| 400    | `{"error":"unsupported_surface"}`                                                                            | The function deployed is older than this section                                                 |
| 401    | `{"error":"unauthorized"}`                                                                                   | Not signed in                                                                                    |
| 402    | `{"error":"not_entitled"}`                                                                                   | No subscription. Do not call at all when the app knows this: they see what they see today        |
| 403    | `{"error":"consent_required"}`                                                                               | No yes to version 2 on the account, which is everybody until R1. The same status and body as a missing yes on any surface. Do not ask the question because of one of these calls |
| 413    | `{"error":"request_too_large"}`                                                                              | The body is over 256 KiB                                                                         |
| 422    | `{"error":"refused"}`                                                                                        | The provider's filter stopped it                                                                 |
| 429    | `{"error":"rate_limited","scope":"today_line","retry_after_seconds":51234}`                                  | The surface's limit, or `daily_requests` across all of them                                      |
| 429    | `{"error":"spend_cap_reached","scope":"daily_spend","retry_after_seconds":51234}`                            | The spend cap: `daily_spend`, `weekly_spend` or `monthly_spend`                                  |
| 502    | `{"error":"coach_upstream"}`, `{"error":"coach_empty"}`, `{"error":"coach_malformed"}`                       | The provider failed or ran out of time, or its answer was refused. Counted afterwards, and may have cost |
| 503    | `{"error":"coach_unavailable"}`, `{"error":"coach_not_configured"}` (which may have a `reason`)              | The limiter could not be read, or a secret is missing                                            |

**Twenty seconds.** The model has that long on these four, not the usual 75,
because the app has something to show already. Give the request 30, and show the
app's own words meanwhile rather than a gap. **A call that runs out of time is
written down at no cost, and the provider may still bill it.** That is so on every
surface, and likelier at 20 seconds than at 75, so the spend cap can read low.

#### Who, and what it costs

Any tier with a coach (`standard`, `sharp`), on that tier's chat model
(`humanFacing`). Each call is one request against the day's backstop, and its cost
goes against the same spend caps as the conversation.

**The limit is checked before the call and the usage row is written after it**, as
on every surface. Calls sent at the same moment can all pass the check, so a limit
stops a loop and not a burst. The app sending one at a time is what stops a burst.

The limits are **judgement, not measurement, to be priced in C6**. All four at
their limits are 19 calls a day, against a backstop of 120 or 240. What that costs
at the worst, from prices and lengths and not from real calls:

|                                        | Haiku            | Sonnet         |
| -------------------------------------- | ---------------- | -------------- |
| One call, the probe's short sample     | $0.0004          | $0.0072        |
| One call, every field full             | under $0.001     | about $0.011   |
| A runner's day, all 19 calls, full     | $0.009 to $0.014 | $0.18 to $0.28 |

A fault that hit every limit every day would use up the Sharp tier's month in
about 11 days, and the monthly cap would stop it there, the conversation with it.

**Before these are opened, run the paid probe on them:**
`--only=run_review,today_line,plan_line,check_in`. Sonnet's thinking comes out of
the same 512 tokens and the same 20 seconds as the answer. If it does not fit,
every answer is a `502` that was paid for.

#### What the app must do

**The figures**

1. **Check every figure before showing anything**, on all four. A figure is any
   run of digits with its `:`, `.` or `,`, wherever it sits: `5K`, `50%`, `13km`,
   `Rep 3 of 4`, `21 December`. Each number in the answer must have been sent, as
   that whole number: `5` is not given because `5:31` was. One that was not drops
   the whole answer, headline and all. If in doubt, drop the answer.
2. **Compare each figure together with its unit.** "10 minutes" is not given
   because "10 km" was.
3. **Number words count too:** "half", "twice", "double", "a couple of", "three
   kilometres". The prompt forbids them and a model may still write one.

**What goes in**

4. **Text a runner typed must never be in a field, whatever it says**: run names,
   race names, the names they give regular runs, notes. It could steer the answer,
   and any number in it would count as given.
5. **No route, calories, cadence, step counts, elevation or heart rate.** Leave
   `RunNoteKind.terrain` out of `facts` as well as `RunNoteKind.effort`.
6. **Do not send `distanceOnly`** from `training_prose.dart`. It ends "so ask", and
   these screens cannot ask. Send "Whether they ran the steps as set is not known."

**The call**

7. **Do not reuse the conversation's send path, which retries.** One call, a
   30-second limit, and the consent, not-subscribed and limit refusals (403, 402,
   429) are caught silently. Without a yes to version 2, or a subscription, do not
   call at all.
8. **One try for each run, day or week, and never again on its own**: not on any
   status, not on a timeout, not when a screen is rebuilt or the app comes back to
   the front. Any reply from the server, or a timeout, is the one try. A request
   that never left the phone (offline) is not.
9. **Ask again only when what it was written about changed**: today's session was
   adjusted, or a run was added to the week. If a run is corrected or deleted,
   delete its kept review. A corrected run may be asked about once more.
10. **Do not go back** and ask for runs, days or weeks from before the runner
    subscribed or agreed, nor for runs that were imported, restored or typed in in
    bulk.
11. **Do not wait for the effort**, and do not call again when it is given. Send it
    if it is already there.

**The answer**

12. **Keep it**, with what it was written for: the run, the date, or the plan
    week, and show the kept one from then on, after a relaunch too. Keep that it
    was tried and dropped as well, or it is asked for again on every opening.
13. **"The day" is the phone's local date.** A line kept for yesterday is not shown
    today.
14. **Kept answers are training data.** Delete them on account deletion, sign-out
    or change of account, and never show one account's to another. What happens when
    permission is withdrawn is decided in R1.
15. **Show answers as plain text.** Never turn anything in them into a link.
16. **Show a button for `offer_change` only if `next_week` was sent.** It opens
    `adapt` for that week with an empty request box.

Nothing is kept here: no transcript, no memory, only the usage row every call
writes. Nothing sent or answered is logged.

### `summarise`

Condenses a conversation into the rolling memory the app stores and feeds into
the next brief. Request:

```jsonc
{
  "surface": "summarise",
  "previous": "<the existing summary>" | null,
  "transcript": [{ "role": "user" | "coach", "text": "..." }]
}
```

```json
{ "summary": "<a few sentences of prose>" }
```

The summary is **regenerated, not appended to**: appending a line per turn is a
re-encode of a re-encode, it grows without bound, and it drifts. It carries only
what a schema cannot (constraints mentioned in passing, what they are anxious
about, what they have tried and dropped, how they talk about training) and
deliberately **not** anything the database already holds (goal, volume,
available days, session results) — two copies of a number eventually disagree
and nothing says which is wrong. An empty string is a legitimate answer.
`max_tokens` is 512, which is the hard ceiling on a memory that is re-read on
every future turn.

An empty `transcript` is a `400 bad_request`: the only honest answer is the
previous summary, which the app already has.

### Input ceilings

Prompt length is the one input the client picks, and the proxy is where cost is
controlled, so client text is bounded server-side before it becomes tokens. The
limits are far above real use and the Dart side does not need to pre-trim, but
it should not assume a 400-turn history arrives intact:

| Input                                | Kept              |
| ------------------------------------ | ----------------- |
| `chat.history`                       | the last 20 turns |
| `summarise.transcript`               | the last 60 turns |
| any single turn                      | 2000 characters   |
| `chat.message` / `lift_chat.message` | 4000 characters   |
| `chat.brief`                         | 8000 characters   |
| one `chat.looked_up` answer          | 4000 characters   |
| `summarise.previous`                 | 4000 characters   |
| the four on Run's screens            | refused, not clipped: [their own table](#what-is-checked-and-what-is-not) |
| a stored memory, in or out           | 4000 characters   |

The memory's ceiling is the tightest of the prose ones on purpose: it is re-read
on every future turn, so it is also the ceiling on what a six-month-old
conversation costs.

`lift_chat` takes no `history` — the server replays its own. The same ceiling
bounds `lift_chat`'s log, which the function renders itself — so a lifter with
years of history cannot grow the prompt without limit either.

Anything clipped ends in `…` so the model can see it was cut. Blank turns are
dropped; a `role` that is not `coach` (or `assistant`) is sent as `user`, so a
client cannot inject a system message.

## What the coach remembers

Two tiers with opposite lifecycles, and the split is the whole design:

| Tier           | Table             | Sent        | Lifecycle                    |
| -------------- | ----------------- | ----------- | ---------------------------- |
| the memory     | `coach.summaries` | every turn  | regenerated and replaced     |
| the transcript | `coach.turns`     | the last 20 | append-only, never rewritten |

Sending the whole history instead works for a fortnight and then does not.
Appending to the memory instead makes each version a re-encode of a re-encode,
drifting with nothing to say which copy was right.

**Keyed per (person, app).** `coach.summaries` was keyed on `user_id` alone,
which was right while the coach served one app and is a data-loss bug now: on an
account that uses both, each app's regeneration would silently overwrite the
other's memory, on special-category data, with no earlier version to restore.
`20260807130000_coach_memory_per_app.sql` widens the key and adds the same
column to `coach.conversations`; `coach.turns` reaches its app through its
conversation FK rather than carrying a second copy of the fact.

Lift keeps **one conversation per person**, addressed as `lift:<user_id>` so it
needs no lookup. Nothing in the design asks for a boundary between visits: the
memory is what survives and the last 20 turns are what get replayed, and neither
is improved by knowing which evening a turn came from. Runio keeps many, from
its own client — that difference is in the clients, not the schema.

The memory is rewritten when the transcript has run 20 turns ahead of it, not on
a timer and not on every turn. Every-turn regeneration is a re-encode loop and
the most expensive way to run a coach. The rewrite happens inline, on the turn
that triggers it, so about one turn in twenty pays for a second short call —
moving it into the background needs the platform's `waitUntil` and is worth
doing only if that latency is ever felt.

Writes are per app and per caller. `MEMORY_TURNS` must not be smaller than
`REGENERATE_AFTER`, or a rewrite would be made from less of the conversation
than it had fallen behind by, and the turns in the gap would be lost from the
memory permanently — there is a test for exactly that.

### What it is allowed to say

`lift_summarise`'s prompt is constrained harder than Run's, for a reason that is
about the product rather than the model: **the lifter can read this and cannot
edit it.** So it records what they said and never what the model concluded —
"says their shoulder hurts on overhead press" is memory, "seems anxious about
their weight" is a guess about a person from a chat window, and it is the kind
that is quietly wrong for months. Nothing about their body, their weight, or how
they look. Nothing the database already holds, because two copies of a number
eventually disagree and nothing says which is wrong.

## Rate limits

Per authenticated user, evaluated against actual call timestamps — the windows
**slide**, so there is no calendar boundary at which a user gets double their
allowance.

| Surface          | Limit              | Why                                                                                                                                                                                             |
| ---------------- | ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `intake`         | 12 / 5 min         | One cheap chat turn. Onboarding is four to six turns and a runner may restart it, so this has to be generous and feel instant.                                                                  |
| `skeleton`       | 6 / hour           | The most expensive single call, but generated once per training block (every 8–20 weeks) with up to two validator attempts. Enough to re-plan a few times while onboarding.                     |
| `week`           | 12 / hour          | One call per week of the block, generated a week ahead, up to two attempts. Covers backfilling several weeks at once.                                                                           |
| `adapt`          | 10 / hour          | A runner typing a request. A handful a week is real use.                                                                                                                                        |
| `chat`           | 15 / 5 min         | The cheapest call and the most frequent. A message every twenty seconds sustained is faster than anyone converses, so plain talk never reaches it. A lookup round is one of these, so five turns that use both rounds fit. |
| `summarise`      | 6 / hour           | Not a runner action: the app condenses a conversation when one ends. Six an hour is six conversations plus a retry.                                                                             |
| `run_review`     | 8 / 24 h           | The app's own call, once a finished run. More runs than anybody finishes in a day. |
| `today_line`     | 4 / 24 h           | The app's own call, once a day, and again if the session changes. |
| `plan_line`      | 4 / 24 h           | The same, for the week. |
| `check_in`       | 3 / 24 h           | The app's own call, once a week. A second phone and one mistake. |
| `lift_chat`      | 15 / 5 min         | A lifter talking. Sized like `chat`, and given its own window rather than a shared one — a lifter who also runs would otherwise spend one allowance on two coaches.                             |
| `lift_summarise` | 6 / hour           | Not a lifter action: the coach rewrites its own memory once every ~20 turns. Deliberately too low to rewrite after every turn, which is the re-encode loop the two-tier memory exists to avoid. |
| **all surfaces** | 120 / rolling 24 h | Backstop for a client bug that loops slowly enough to stay under every window above.                                                                                                            |

`summarise` is deliberately **too low to summarise after every chat turn**. That
usage is a re-encode of a re-encode, which is the failure the surface exists to
avoid, and it would be the most expensive way to use the coach; the memory is
meant to be rewritten when a conversation ends. If the app ever needs it per
turn, this number is not the thing to change.

What actually bounds a long conversation is the spend cap, not the chat rate:
the prompt carries the brief and the history, so it grows with the exchange even
though each turn is cheap.

The limits are **per surface on purpose**. A single flat number either strangles
plan generation (which legitimately bursts: one skeleton plus several weeks,
each retried once) or leaves chat wide open. See
[plan-generation.md](../../../apps/mgk_run/docs/architecture/plan-generation.md)
for the call profile these are sized against.

## Spend cap

A ceiling on **credits per user per rolling 24 hours** (default `0.50`).

Spend is real, not guessed. OpenRouter returns a `usage` block on every
chat-completion containing native token counts and `cost` — the credits actually
charged to the account. The cap is denominated in that, so it stays correct when
`COACH_MODEL` changes to a model that costs 30× more, without this function ever
knowing a price list.

If a provider ever omits `cost`, the call is **not** treated as free (that would
be a hole straight through the cap). It is estimated from `total_tokens` at
`COACH_FALLBACK_CREDITS_PER_MTOK`, and if tokens are missing too, charged as if
the surface spent its whole `max_tokens` budget. Estimated rows are flagged
`cost_estimated` so a spend figure is never mistaken for a billed amount.

**Under bring-your-own-key (BYOK), `cost` is only OpenRouter's fee.** With our
own Anthropic key held in OpenRouter, Anthropic bills that key directly, `cost`
is OpenRouter's cut on top (often 0), and what Anthropic charged arrives
separately as `usage.cost_details.upstream_inference_cost`. Read alone, `cost`
would record every Claude call as nearly free and the cap would never bind. So
the recorded figure is `cost + upstream_inference_cost` whenever the upstream
figure is a positive number. It is not gated on `is_byok`: counting a call twice
trips the cap early, which is the safe way to be wrong, while trusting a flag
that went missing would let a real call through as free. An upstream figure with
no `cost` beside it is recorded as the larger of it and the token estimate, and
flagged `cost_estimated`. See `usageFromResponse` in `limits.ts`.

Set a **hard credit limit on the OpenRouter key** as well. The per-user cap
bounds one user; the key's own limit bounds everything, including a bug in this
function. **Under BYOK that limit only bounds OpenRouter's fees** — the model
spend goes to the Anthropic key — so set a monthly spend limit on the Anthropic
side too.

### Privacy

A usage row holds a user id, a surface name, token counts, a cost, and an
outcome. It never holds a prompt, a response, or any training or health value —
`RecordedUsage` has nowhere to put one. Usage accounting is exactly where a
request body gets logged by accident, so the types make it impossible. Upstream
provider error text is truncated in logs for the same reason.

## Error responses

Everything is `{ "error": "<code>", ... }` with a matching status.

| Status | `error`                                              | Meaning                                                                                                                                                                                                         |
| ------ | ---------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 429    | `rate_limited`                                       | A request-rate ceiling bound. Also `scope` (any surface name, or `daily_requests`) and `retry_after_seconds`, plus a `Retry-After` header.                                                                      |
| 429    | `spend_cap_reached`                                  | The rolling 24 h credit cap bound. `scope` is `daily_spend`; same `retry_after_seconds` / `Retry-After`.                                                                                                        |
| 503    | `coach_not_configured`                               | A secret is missing. With `"reason": "limiter_unavailable"` it means the SQL below has not been applied (or the service key is wrong) — **the coach refuses rather than spending money it cannot account for**. |
| 503    | `coach_unavailable`                                  | The counter store had a transient failure, so the limit could not be checked. Same fail-closed reasoning.                                                                                                       |
| 403    | `consent_required`                                   | The account has no current yes to its training going to the AI provider: `run_ai_consent` for a Run surface, `lift_ai_consent` for a Lift one (ADR-0036, issue #10). Checked before the entitlement read. |
| 402    | `not_entitled`                                       | The caller has not bought coaching on the app this surface belongs to. Either app, since ADR-0030.                                                                                                              |
| 401    | `unauthorized`                                       | No or bad JWT.                                                                                                                                                                                                  |
| 400    | `bad_request` / `unsupported_surface`                | Malformed body, a request a surface cannot answer (a `chat` with no `message`, a `summarise` with no `transcript`, a `looked_up` that was never asked for), or a `surface` this function does not serve.                                                |
| 413    | `request_too_large`                                  | The body is over 256 KiB (`MAX_BODY_BYTES` in `request.ts`).                                                                                                                                                    |
| 422    | `refused`                                            | The model's content filter tripped.                                                                                                                                                                             |
| 502    | `coach_upstream` / `coach_empty` / `coach_malformed` | The provider failed, returned nothing, or returned something that is not the schema.                                                                                                                            |

The spend cap is a **429, not a 402**: it is a rolling window that clears on its
own, so "come back later" is the honest semantics. A 402 means something else
entirely — you have not bought this — and it does not clear by waiting. Keeping
them apart is what lets the app say the right one.

**Fail closed is deliberate.** If the limiter cannot be consulted, the request
is refused. Spending money we cannot account for is the exact failure ADR-0007
exists to prevent, and the client degrades gracefully: `PlanService` treats a
refused `skeleton`/`week` as a failed attempt and falls back to the
deterministic builder, so the runner still gets a structurally sound
(provisional) plan. Only `intake` surfaces a message.

## Counter storage

Edge Function instances are ephemeral, so the counters live in Postgres, in
`coach.usage`. The table is **service-role only** — a user must not be able to
delete their own usage rows and reset their own cap — so it has RLS on with no
policy at all, and is reached through two `SECURITY DEFINER` functions,
`coach.record_usage` and `coach.usage_window`.

> **Apply the migrations before (or with) `supabase functions deploy coach`.**
> Until they exist the function returns
> `503 {"error":"coach_not_configured","reason":"limiter_unavailable"}` for
> every request. That is intentional, not a bug.

The DDL is in
**[`20260806130000_restructure_schemas.sql`](../../migrations/20260806130000_restructure_schemas.sql)**,
which promoted the whole subsystem out of `runio` into the app-agnostic `coach`
schema. It applies with the rest of the set via `supabase db push`.

Two things follow from `coach` not being PostgREST's default schema, and both
have already caused a fail-closed 503 once:

- RPCs need a **`Content-Profile: coach`** header (`usage_store.ts` sets it).
  Without it PostgREST resolves the name against the first exposed schema, 404s,
  and `classifyFailure` reads that as "the limiter is missing".
- `core` and `lift` need **`Accept-Profile`** on their reads for the same reason
  — see `entitlements.ts` and `lift_log.ts`.

Adding a surface needs **no SQL**. `surface` is a free-text column with no check
constraint, precisely so a new prompt is a code change and not a migration.

### Known limits of this design

- **Bounded overshoot.** The check happens before the call and the cost is
  recorded after, so requests already in flight are not yet counted. A user can
  exceed a ceiling by at most the number of calls they have concurrently open.
  Closing that needs a reservation write before the model call; it is not worth
  the extra round trip at this scale.
- A call that dies mid-flight (instance killed after the provider responded) is
  not recorded, so it goes uncounted.
- Requests rejected before the gate (`bad_request`, `unsupported_surface`,
  `unauthorized`) do not consume rate budget. They spend no tokens; blocking
  that traffic is the platform's job, not the spend cap's.

## Deploy

Two required **server-side secrets**, never committed:

```sh
# 1. The OpenRouter key
supabase secrets set OPENROUTER_API_KEY=sk-or-...

# 2. The model. Pick a current, cheap, structured-output-capable id from
#    https://openrouter.ai/models?supported_parameters=structured_outputs
#    (a Google Gemini Flash-Lite is a good cheap default). Use the exact id
#    shown there.
supabase secrets set COACH_MODEL='google/gemini-...-flash-lite'

# 3. Apply the migrations (installs the limiter counters), then deploy
supabase db push
supabase functions deploy coach
```

`lift_chat` additionally needs
[`20260807120000_lift_sync_columns.sql`](../../migrations/20260807120000_lift_sync_columns.sql),
which adds `lift.sets.set_type`. Without it the log read is a 400 and the coach
sees an empty log — which looks exactly like a lifter who has never trained, so
it is worth knowing rather than debugging.

Optional, and recommended once the coach is talking to real people:

```sh
# The model for the human-facing surfaces only: `chat`, `summarise` and
# `lift_chat`. Those three reach a person with no Dart validator in between, so
# a cheap model's mistake arrives as prose rather than as a rejected plan. They
# are also the SMALLEST token budgets (1024, 512, 1024), so upgrading them is
# the cheap half of the bill — the 4096-token `skeleton` stays on COACH_MODEL
# and stays validated.
supabase secrets set COACH_CHAT_MODEL='google/gemini-3.6-flash'
```

Unset, every surface runs on `COACH_MODEL` exactly as before — see `modelFor` in
`surfaces.ts`. Note the split makes `coach.summaries.model` genuinely ambiguous:
the app passes `null` today, so a stored summary does not record which of the
two models wrote it.

**The model is configuration, not a code path.** That is the whole reason this
goes through a gateway: making `chat` cheaper, or plan generation bigger, is a
`secrets set` and a function restart rather than a release. A `coach.models`
table keyed by surface was considered and dropped — `modelFor` already routes by
surface and by tier, so the table would buy a per-request read and a second
place for the configuration to be wrong.

### Thinking: `COACH_REASONING`

Optional, per model, and only for models that think by default:

```sh
supabase secrets set COACH_REASONING='anthropic/claude-haiku-5.5=none,anthropic/claude-sonnet-5.5=low'
```

Comma-separated `model=effort` pairs, sent as OpenRouter's
`reasoning: {effort, exclude: true}`. The efforts are `none` (thinking off),
`minimal`, `low`, `medium`, `high`, `xhigh` and `max`. It exists because
thinking is billed as output and on OpenRouter `max_tokens` covers the thinking
and the answer together: on surfaces with 256 to 1024 tokens, a model that
thinks can spend the whole budget before it answers, and that comes back as
`finish_reason: "length"` and a `coach_malformed` 502.

**A model with no entry is sent no `reasoning` field at all** — unset, blank, a
model it does not name, or an effort word that is not on the list. That is the
request every surface sent before the secret existed, byte for byte, and a test
holds it. It is opt-in rather than a default because `PROVIDER_ROUTING` sets
`require_parameters: true`: a request carrying `reasoning` only routes to
endpoints that support it, so on a model whose endpoints do not, it would fail
to route rather than be ignored. See `reasoningFor` in `surfaces.ts`.

`exclude: true` keeps the thinking text out of the response. It is still billed,
and the cost OpenRouter reports includes it.

### Claude through OpenRouter, on our own Anthropic key

The planned configuration: Haiku 5.5 on every surface, Sonnet 5.5 for the Sharp
tier's human-facing surfaces. The Anthropic key goes into OpenRouter's BYOK
(integrations) settings, never into Supabase; `OPENROUTER_API_KEY` stays the
OpenRouter key it already is. Prices on 2026-10-09, per million tokens in / out:
Haiku $0.10 / $0.50, Sonnet $2 / $10.

**Run the probe first** (below). Then, in this order — `COACH_REASONING` first,
because it does nothing until a Claude model is named, so setting it first
leaves no window in which Haiku thinks on a 256-token budget:

```sh
# Thinking off for Haiku. The Sonnet value is TO CONFIRM WITH THE PROBE: its
# native API rejects plainly disabled thinking, so "none" may not be accepted.
supabase secrets set COACH_REASONING='anthropic/claude-haiku-5.5=none,anthropic/claude-sonnet-5.5=low'
supabase secrets set COACH_MODEL='anthropic/claude-haiku-5.5'
supabase secrets set COACH_CHAT_MODEL='anthropic/claude-haiku-5.5'
supabase secrets set COACH_CHAT_MODEL_SHARP='anthropic/claude-sonnet-5.5'
```

`supabase secrets list` shows digests, not values, so write down the current
model ids before switching. Going back is `secrets set` with the old ids, and
`supabase secrets unset` for any of the three that was not set before.
`COACH_REASONING` can stay — it names no Gemini model.

### The probe

`tool/probe_models.ts` calls each model on every surface with **sample** bodies
(invented, never anybody's data), built by the same `providerRequest`,
`PROVIDER_ROUTING` and `reasoningFor` production uses, with `COACH_REASONING`
read from your shell. It reads the OpenRouter key from
`~/.mgk-fitness/openrouter.key` (or the file named by `OPENROUTER_KEY_FILE`) and
never prints it. Without `--yes` it prints the plan and the worst-case cost —
about $0.30 for both Claude models on all eighteen surfaces — and calls nothing.
`chat` is called three times: plain, `chat:ask` (a question the brief cannot
answer, with lookups offered) and `chat:answered` (the same turn with the answer
in it). Those two lines end their checks with `lookup=`: `accepted` is wanted on
the first and `none` on the second. A refusal word on the first means the model
writes lookups this function will not pass on.

```powershell
cd supabase/functions/coach
$env:COACH_REASONING = 'anthropic/claude-haiku-5.5=none,anthropic/claude-sonnet-5.5=low'
# the plan only
deno run --allow-env --allow-read tool/probe_models.ts anthropic/claude-haiku-5.5 anthropic/claude-sonnet-5.5
# the calls
deno run --allow-env --allow-read --allow-net=openrouter.ai tool/probe_models.ts anthropic/claude-haiku-5.5 anthropic/claude-sonnet-5.5 --yes
```

`--only=chat,lift_chat` narrows the surfaces, which keeps a rerun cheap. One
line per call: HTTP status, the provider that served it, `finish_reason`,
whether the content parsed as JSON, has the schema's required keys and passes
the shape check production applies (`valid=`), prompt / completion / reasoning
tokens, `cost`, `upstream_inference_cost`, `is_byok`, what the spend cap would
record, and latency. An OpenRouter error body is printed, capped at 300
characters. What to look for:

- **Every line `valid=yes`.** Anything else is a 502 a person would see.
- **A 404 saying no endpoints were found** means the model cannot route under
  `PROVIDER_ROUTING` — the data policy, or an endpoint that does not support a
  parameter we send, `reasoning` included. Rerun with that model's
  `COACH_REASONING` entry removed to tell which.
- **`length`, or a large `think=` on a small surface** — thinking is eating the
  budget. Lower that model's effort.
- **Sonnet:** try `=none` first; if it errors or still thinks, `minimal`, then
  `low`. Whatever passes is the value for the secret above.
- **`byok=true` with `upstream` above 0**, and `recorded` matching
  `cost + upstream`: the cap sees what the call really cost. A call with
  `byok=false` was billed to OpenRouter credits instead (another provider, or
  OpenRouter's own capacity); the cap counts that correctly too.

Optional, for tuning the ceilings without a code change. Each falls back to its
default if unset, unparseable, zero or negative — a typo can never become "no
limit":

```sh
supabase secrets set COACH_DAILY_SPEND_LIMIT=0.20          # credits / user / 24h
supabase secrets set COACH_WEEKLY_SPEND_LIMIT=0.50         # credits / user / 7d
supabase secrets set COACH_MONTHLY_SPEND_LIMIT=0.85        # credits / user / 30d
supabase secrets set COACH_DAILY_REQUEST_LIMIT=120         # requests / user / 24h
supabase secrets set COACH_FALLBACK_CREDITS_PER_MTOK=1.0   # only if cost is unreported
```

**Three spend windows, not one.** They answer different questions: a daily
ceiling bounds a runaway loop, a monthly one bounds the bill. A £1/month
subscription is a _monthly_ figure, so the monthly window is the one that has to
sit under it — a daily cap alone silently authorises thirty times itself. All
three are evaluated together and the ceiling that clears **last** is the one
reported, so `retry_after_seconds` is never optimistic.

The shipped defaults are **provisional placeholders, not measured figures**.
Once the coach has run against live traffic, the real numbers come from the
usage table:

```sql
select surface,
       count(*)                                  as calls,
       sum(cost_credits)                         as spent,
       sum(cost_credits) filter (where cost_estimated) as estimated
  from coach.usage
 where created_at > now() - interval '7 days'
 group by surface order by spent desc;
```

⚠️ Rows older than **31 days** are deleted, in two places:

- `coach.record_usage` clears the caller's own old rows each time it writes
  one;
- a `pg_cron` job, `coach-prune-usage`, calls `coach.prune_usage()` once a day
  at 03:17 UTC and clears everybody's. This is the one that keeps the privacy
  policies' "pruned after 31 days" true for somebody who has stopped using the
  coach: without it their rows waited for a request that never came
  (`20261222205522_coach_prune_usage.sql`).

Both intervals must always outlive `lookbackSeconds(config)`. Add a longer spend
window and **both** move first, or the new ceiling silently stops binding.
Neither writes anything about a row anywhere: `prune_usage` returns a count, and
`cron.job_run_details` records that the job ran.

`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are injected
by the platform — you do not set those. The service-role key is what reads and
writes the counters; without it the function fails closed with
`coach_not_configured`.

The per-surface rate limits live in `limits.ts` rather than in secrets: they
encode product knowledge about the call profile, so they belong in a reviewed,
tested file.

## Tests

The prompts, the limiter's decision logic and the entitlement policy are pure
and covered by Deno tests. From this directory:

```sh
deno test          # thresholds, window boundaries, retry-after,
                   # usage accounting, the entitlement policy, when the memory
                   # is rewritten, the four stores' failure mappings, and what
                   # each surface sends and will accept back, lookups, and
                   # that an old app's request reaches the model unchanged
                   # (old_surfaces_test.ts: prompt, schema, token budget and
                   # routing of the fourteen older surfaces, one body each and
                   # a stand-in model name; chat with lookups is in
                   # lookups_test.ts. Not held: which model, its reasoning, the
                   # time limit)
deno check index.ts surfaces.ts limits.ts usage_store.ts entitlements.ts \
           lift_log.ts coach_memory.ts gate.ts lookups.ts lookup_turn.ts tool/probe_models.ts
deno lint
```

**Do not run `deno fmt` here.** The function is not kept in its style, so it
rewrites every file and buries the change you made. Write in the style around
you. `deno lint` reports four unused names that were there before; add none.

No permissions flags and no network are needed — `surfaces.ts` and `limits.ts`
do no I/O, and the four stores each take `fetch` as a constructor argument so
the tests stub it. There is deliberately **no `deno.json`** in this directory:
`supabase functions
deploy` reads one if it is present, and Deno's defaults are
already what we want.

## Try it

```sh
curl -i "$SUPABASE_URL/functions/v1/coach" \
  -H "Authorization: Bearer <a user access token>" \
  -H "content-type: application/json" \
  -d '{"surface":"intake","slots":{},"missing":["goal"],"history":[]}'
```

A first call with empty history returns the coach's opening question.

```sh
curl -i "$SUPABASE_URL/functions/v1/coach" \
  -H "Authorization: Bearer <a user access token>" \
  -H "content-type: application/json" \
  -d '{"surface":"chat","brief":"They are two weeks out from a half marathon.","history":[],"message":"can we move Thursday to Friday, I am away"}'
```

That one should come back with a short reply **and** an
`"intent":{"kind":"adapt_week", ...}`. A reply that instead lists the week back
at the runner, or quotes a distance the brief never mentioned, is the prompt
regressing — both are what the instructions in `surfaces.ts` are written
against.

```sh
curl -i "$SUPABASE_URL/functions/v1/coach" \
  -H "Authorization: Bearer <a user access token>" \
  -H "content-type: application/json" \
  -d '{"surface":"lift_chat","history":[],"message":"why has my bench stalled?"}'
```

No brief is sent and none should be: the answer should quote sessions from that
account's own log. A reply that recites the log back, or names a weight that is
not in it, is the prompt regressing.

- `not_entitled` — the account has no `active` Lift entitlement. Expected on a
  free account; it is what the paywall is.
- `coach_not_configured` — one of the two required secrets is unset.
- `coach_not_configured` with `"reason":"limiter_unavailable"` — the migrations
  have not been applied.
- Repeat the call 16 times inside five minutes to see a `429 rate_limited` with
  a `Retry-After`.
