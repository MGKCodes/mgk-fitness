import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { parse } from "./sync.ts";
import {
  MAX_CHAT_GUIDANCE_CHARS,
  MAX_GUIDANCE_CHARS,
  renderGuidance,
} from "../functions/coach/knowledge.ts";

const good = `---
id: c1-thing
app: all
kind: claim
title: A thing
confidence: High
last_checked: 2026-08-20
sources:
  - https://example.com/a
  - https://example.com/b
depends_on:
  - SomeClass.member
---

The body.

With two paragraphs.
`;

Deno.test("front matter and body come apart", () => {
  const d = parse(good, "x.md");
  assertEquals(d.id, "c1-thing");
  assertEquals(d.app, "all");
  assertEquals(d.kind, "claim");
  assertEquals(d.sources.length, 2);
  assertEquals(d.depends_on, ["SomeClass.member"]);
  assertEquals(d.body.startsWith("The body."), true);
  assertEquals(d.body.endsWith("two paragraphs."), true);
});

Deno.test("a Windows checkout syncs the same document", () => {
  // Same file, checked out with `\r\n`. What reaches the table must not
  // depend on that.
  const windows = good.replace(/\r?\n/g, "\r\n");
  const unix = good.replace(/\r\n/g, "\n");
  assertEquals(parse(windows, "x.md"), parse(unix, "x.md"));
  assertEquals(parse(windows, "x.md").body.includes("\r"), false);
});

Deno.test("a claim without a date is refused", () => {
  // The whole point of the table is that a claim can be audited. An undated one
  // is folklore, and folklore is what this replaced.
  const undated = good.replace("last_checked: 2026-08-20\n", "");
  assertThrows(() => parse(undated, "x.md"), Error, "last_checked");
});

Deno.test("a claim without sources is refused", () => {
  const unsourced = good.replace(
    "sources:\n  - https://example.com/a\n  - https://example.com/b\n",
    "sources: []\n",
  );
  assertThrows(() => parse(unsourced, "x.md"), Error, "source");
});

Deno.test("guidance needs neither", () => {
  // Coaching prose goes stale against the product rather than the literature,
  // so it is checked differently and does not need a citation.
  const g = `---
id: how-to-say-it
app: lift
kind: guidance
title: How to say it
sources: []
---

Say it kindly.
`;
  const d = parse(g, "g.md");
  assertEquals(d.kind, "guidance");
  assertEquals(d.last_checked, null);
});

Deno.test("an unknown app or kind is refused rather than stored", () => {
  assertThrows(() => parse(good.replace("app: all", "app: liftio"), "x.md"));
  assertThrows(() => parse(good.replace("kind: claim", "kind: notes"), "x.md"));
});

Deno.test("an empty sources list does not swallow the next key", () => {
  // `sources: []` followed by `depends_on:` -- the list-opening branch has to
  // stop claiming lines once a new key appears.
  const d = parse(
    good.replace(
      "sources:\n  - https://example.com/a\n  - https://example.com/b\n",
      "sources: []\n",
    ).replace("kind: claim", "kind: guidance"),
    "x.md",
  );
  assertEquals(d.sources, []);
  assertEquals(d.depends_on, ["SomeClass.member"]);
});

Deno.test("a file with no front matter is a hard error", () => {
  assertThrows(() => parse("just a body", "x.md"), Error, "front matter");
});

// ---- the files themselves -----------------------------------------------------

const here = new URL(".", import.meta.url);
const canRead =
  Deno.permissions.querySync({ name: "read", path: here }).state === "granted";

Deno.test({
  name: "every document parses, is named for its id, and fits in a prompt",
  // Needs to read the folder, which `deno task check` allows and a bare
  // `deno test` does not.
  ignore: !canRead,
  fn() {
    const docs = [];
    for (const sub of ["claims", "guidance"]) {
      for (const f of Deno.readDirSync(new URL(`${sub}/`, here))) {
        if (!f.name.endsWith(".md")) continue;
        const path = `${sub}/${f.name}`;
        const d = parse(Deno.readTextFileSync(new URL(path, here)), path);
        assertEquals(`${d.id}.md`, f.name, "a file is named for its id");
        assertEquals(d.kind, sub === "claims" ? "claim" : "guidance", path);
        docs.push(d);
      }
    }
    assertEquals(new Set(docs.map((d) => d.id)).size, docs.length, "ids repeat");

    // What does not fit is dropped without a word (`renderGuidance` breaks at
    // the first document over the limit), so a document added here can
    // silently remove another from every prompt. In December 2026 nine
    // documents were 225 characters from doing exactly that.
    const count = (s: string) =>
      s.split("\n").filter((l) => l.startsWith("## ")).length;
    for (const app of ["lift", "run"]) {
      const rows = docs.filter((d) => d.app === "all" || d.app === app);
      // The plan builder is given everything.
      assertEquals(
        count(renderGuidance(rows, MAX_GUIDANCE_CHARS)),
        rows.length,
        `${app}: the documents no longer fit MAX_GUIDANCE_CHARS`,
      );
      // A conversation is given the guidance only.
      const guidance = rows.filter((d) => d.kind === "guidance");
      assertEquals(
        count(renderGuidance(guidance, MAX_CHAT_GUIDANCE_CHARS)),
        guidance.length,
        `${app}: the guidance no longer fits MAX_CHAT_GUIDANCE_CHARS`,
      );
    }
  },
});
