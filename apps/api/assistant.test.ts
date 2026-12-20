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

import { transcribe } from "./voice.mjs";
const voiceEnv = { LIFEHUB_TOKEN: "a".repeat(36), GROQ_API_KEY: "test-key" };
function recording(token = voiceEnv.LIFEHUB_TOKEN, size = 12) {
  return new Request("https://example.org/transcribe", {
    method: "POST",
    headers: {
      Authorization: "Bearer " + token,
      "Content-Type": "audio/mp4",
      "Content-Length": String(size),
    },
    body: "0000ftypM4A ",
  });
}
test("voice preserves original language and keeps the session token private", async () => {
  const result = await transcribe(recording(), voiceEnv, async (url, init) => {
    assert.ok(url.endsWith("/transcriptions"));
    assert.equal(init.headers.Authorization, "Bearer test-key");
    assert.equal(init.body.has("language"), false);
    assert.equal(init.body.get("file").size, 12);
    return Response.json({ text: "بكرا köpa mjölk" });
  });
  assert.deepEqual(await result.json(), { text: "بكرا köpa mjölk" });
});
test("reject unauthorized or oversized recordings before processing", async () => {
  let calls = 0;
  const send = async () => { calls++; };
  assert.equal((await transcribe(recording("bad"), voiceEnv, send)).status, 401);
  assert.equal((await transcribe(recording(undefined, 2000001), voiceEnv, send)).status, 413);
  assert.equal(calls, 0);
});
test("quota errors do not leak upstream details", async () => {
  const result = await transcribe(recording(), voiceEnv, async () => new Response("private", {status:429}));
  assert.equal(result.status, 429);
  assert.deepEqual(await result.json(), {});
});

test("Workers uses manual redirect handling and rejects provider redirects", async () => {
  let calls = 0;
  let redirectMode;
  const result = await transcribe(recording(), voiceEnv, async (_, init) => {
    calls++;
    redirectMode = init.redirect;
    return Response.redirect("https://example.invalid/", 307);
  });
  assert.equal(redirectMode, "manual");
  assert.equal(calls, 1);
  assert.equal(result.status, 502);
  assert.deepEqual(await result.json(), {});
});
