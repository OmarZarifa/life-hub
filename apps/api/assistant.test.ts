import test from "node:test";
import assert from "node:assert/strict";
import { respond } from "./assistant.ts";
const input = { mode: "extract", text: "اشتري طحين", now: "2026-12-19T15:00" };
const mock = (value: unknown) => async () =>
  Response.json({
    output: [{ type: "message", content: [{ text: JSON.stringify(value) }] }],
  });
test("extract ignores untrusted fields and drops invalid dates", async () => {
  const item = { kind: "shopping", title: "طحين" };
  assert.deepEqual(
    await respond(
      input,
      "fake",
      mock({ items: [{ ...item, id: 1, due: "soon" }] }),
    ),
    { items: [{ ...item, due: null }] },
  );
});
test("rejects unknown categories and empty requests", async () => {
  await assert.rejects(
    respond(input, "fake", mock({ items: [{ kind: "command", title: "x" }] })),
  );
  await assert.rejects(respond({}, "fake", mock({})));
});
test("answer uses a separate response contract", async () => {
  assert.deepEqual(
    await respond(
      { ...input, mode: "ask", records: [] },
      "fake",
      mock({ answer: "unknown" }),
    ),
    { answer: "unknown" },
  );
});
test("keeps the calendar day without making up a midnight reminder", async () => {
  const items = [{ kind: "event", title: "Visit", due: "2026-12-21" }];
  assert.deepEqual(await respond(input, "fake", mock({ items })), { items });
});
