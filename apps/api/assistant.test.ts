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

import { handle } from "./voice.mjs";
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
  const result = await handle(recording(), voiceEnv, async (url, init) => {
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
  assert.equal((await handle(recording("bad"), voiceEnv, send)).status, 401);
  assert.equal((await handle(recording(undefined, 2000001), voiceEnv, send)).status, 413);
  assert.equal(calls, 0);
});
test("quota errors do not leak upstream details", async () => {
  const result = await handle(recording(), voiceEnv, async () => new Response("private", {status:429}));
  assert.equal(result.status, 429);
  assert.deepEqual(await result.json(), {});
});

test("Workers uses manual redirect handling and rejects provider redirects", async () => {
  let calls = 0;
  let redirectMode;
  const result = await handle(recording(), voiceEnv, async (_, init) => {
    calls++;
    redirectMode = init.redirect;
    return Response.redirect("https://example.invalid/", 307);
  });
  assert.equal(redirectMode, "manual");
  assert.equal(calls, 1);
  assert.equal(result.status, 502);
  assert.deepEqual(await result.json(), {});
});

function note(body = {}, token = voiceEnv.LIFEHUB_TOKEN) {
  const data = JSON.stringify({
    mode: "extract", now: "2026-12-31T23:59:01.123456",
    text: "بكرا عندي موعد عند الدكتور ولازم أدق للمدرسة اسأل شو لازم جيب وبعدها اشتري كيلو طحين",
    ...body,
  });
  return new Request("https://example.org/assistant", {
    method: "POST",
    headers: {
      Authorization: "Bearer " + token,
      "Content-Type": "application/json; charset=utf-8",
      "Content-Length": String(Buffer.byteLength(data)),
    },
    body: data,
  });
}
function completion(value) {
  return Response.json({ choices: [{ finish_reason: "stop", message: { content: JSON.stringify(value) } }] });
}
test("assistant sends local calendar context without records for extraction", async () => {
  const expected = { items: [
    { kind: "event", title: "موعد عند الدكتور", due: "2027-01-01" },
    { kind: "task", title: "الاتصال بالمدرسة للسؤال عما يجب إحضاره", due: null },
    { kind: "shopping", title: "كيلو طحين", due: null },
  ] };
  const response = await handle(note({ records: ["private"] }), voiceEnv, async (url, init) => {
    assert.equal(url, "https://api.groq.com/openai/v1/chat/completions");
    assert.equal(init.redirect, "manual");
    assert.equal(init.headers.Authorization, "Bearer test-key");
    const body = JSON.parse(init.body);
    assert.equal(body.response_format.json_schema.strict, true);
    const input = JSON.parse(body.messages[1].content);
    assert.equal(input.tomorrow, "2027-01-01");
    assert.equal(input.records, undefined);
    return completion(expected);
  });
  assert.deepEqual(await response.json(), expected);
});
test("reject unauthorized, malformed and oversized assistant requests without forwarding", async () => {
  let calls = 0;
  const send = async () => { calls++; };
  assert.equal((await handle(note({}, "bad"), voiceEnv, send)).status, 401);
  for (const body of [{ now: "2026-02-31T01:02:03" }, { mode: "other" }, { text: "" }, { mode:"ask", records:Array(13).fill({}) }]) {
    assert.equal((await handle(note(body), voiceEnv, send)).status, 400);
  }
  assert.equal((await handle(note({text:"x".repeat(33000)}),voiceEnv,send)).status,413);
  assert.equal(calls, 0);
});
test("preserves Swedish text and explicit time, strips unsafe fields and invalid dates", async () => {
  const items = [
    { title:"Ring skolan", kind:"task", due:"2027-01-01T09:30" },
    { title:"Mjöl", kind:"shopping", due:"2027-02-29", done:true },
  ];
  const response = await handle(note({text:"Ring skolan imorgon 09:30 och köp mjöl"}),voiceEnv,async()=> completion({items}));
  assert.deepEqual(await response.json(),{items:[items[0],{title:"Mjöl",kind:"shopping",due:null}]});
});
test("ask sends only supplied records and returns only answer", async () => {
  const records = [{title:"Flour"}];
  const response = await handle(note({mode:"ask", text:"What should I buy?",records}),voiceEnv,async(_,init)=>{
    assert.deepEqual(JSON.parse(JSON.parse(init.body).messages[1].content).records, [{number:1,title:"Flour"}]);
    return completion({answer:"Flour", private:true});
  });
  assert.deepEqual(await response.json(),{answer:"Flour"});
});
test("assistant handles invalid model output and quota without exposing content", async () => {
  for (const [result, status] of [[completion({items:[]}),502],[new Response("private",{status:429}),429]]) {
    const response = await handle(note(),voiceEnv,async()=>result);
    assert.equal(response.status,status);
    assert.deepEqual(await response.json(),{});
  }
});

test("a completed service plus a follow-up produces two searchable cards", async () => {
  const title = "غيّرت زيت السيارة عند 125000 كم";
  const repeat = "تغيير زيت السيارة بعد 6 أشهر أو 10000 كم إضافية";
  const record = {kind:"note", title, due:"2026-12-20",
    followUp:{title:repeat, monthsAfter:6, due:null}};
  const response = await handle(note({now:"2026-12-20T02:15:00.000",text:title+" و"+repeat}),voiceEnv,async(_,init)=>{
    assert.match(JSON.parse(init.body).messages[0].content,/بالعربية/);
    return completion({items:[record]});
  });
  assert.deepEqual(await response.json(),{items:[
    {kind:"note",title,due:"2026-12-20"},
    {kind:"task",title:repeat,due:"2027-06-20"},
  ]});
});
test("follow-up dates handle leap years, unknown origin and explicit overrides", async () => {
  for (const [due, explicit, expected] of [
    ["2028-01-31",null,"2028-02-29"],
    [null,null,null],
    ["2027-12-31","2028-01-10T09:30","2028-01-10T09:30"],
  ]) {
    const record = {kind:"note",title:"Service",due,followUp:{title:"Book service",monthsAfter:1,due:explicit}};
    const response = await handle(note(),voiceEnv,async()=>completion({items:[record]}));
    assert.equal((await response.json()).items[1].due,expected);
  }
});

test("last occurrence uses the latest relevant past note, ignoring checkbox and future plans", async () => {
  const title = "غيرت زيت السيارة 125 ألف كلم";
  const records = [
    {kind:"task",title:"تغيير زيت السيارة",done:false,due:"2027-06-20"},
    {kind:"note",title,done:false,due:"2026-12-20"},
    {kind:"note",title:"غيرت زيت السيارة 115 ألف كلم",done:false,due:"2026-06-20"},
    {kind:"note",title:"موعد مقترح",done:false,due:"2027-06-21"},
    {kind:"note",title:"غيرت الفلتر",done:false,due:"2026-12-21"},
  ];
  const response = await handle(note({mode:"ask",text:"متى آخر مرة غيرت زيت السيارة؟",records}),voiceEnv,async(_,init)=>{
    const data = JSON.parse(JSON.parse(init.body).messages[1].content);
    assert.deepEqual(data.records[1],{number:2,kind:"note",title,noteDate:"2026-12-20"});
    assert.equal(data.records[0].done,false);
    return completion({lastOccurrenceRecordNumbers:[1,2,3,4,99],answer:"Insufficient data"});
  });
  assert.deepEqual(await response.json(),{answer:"2026-12-20 — "+title});
});

test("do not use a task deadline as a historical date", async () => {
  const records = [{kind:"task",title:"Service",done:true,due:"2026-09-10"}];
  const response = await handle(note({mode:"ask",text:"When was the last service?",records}),voiceEnv,
    async()=>completion({lastOccurrenceRecordNumbers:[1],answer:"No recorded service date."}));
  assert.deepEqual(await response.json(),{answer:"No recorded service date."});
});

test("schedule answers derive weekday and local time from the saved appointment", async () => {
  const records = [{title:"موعد في السفارة", kind:"event", due:"2026-12-24T09:00:00.000",dateOnly:false}];
  const response = await handle(note({mode:"ask",text:"هل عندي مواعيد ومتى؟",records}),voiceEnv,
    async()=>completion({language:"ar",scheduleRecordNumbers:[1],answer:"السبت"}));
  const {answer} = await response.json();
  assert.match(answer,/الخميس.*24.*ديسمبر.*2026.*09:00/);
  assert.doesNotMatch(answer,/السبت/);
});

test("calendar rendering sorts and deduplicates, without inventing time for day-only entries", async () => {
  const records = [
    {title:"B",kind:"task",due:"2027-01-01",dateOnly:true},
    {title:"A",kind:"event",due:"2026-12-24T00:05:00.000"},
    {title:"Invalid",kind:"event",due:"2026-02-31"},
  ];
  for (const [language,weekday] of [["sv","torsdag"],["en","Thursday"]]) {
    const response = await handle(note({mode:"ask",records}),voiceEnv,
      async()=>completion({language,scheduleRecordNumbers:[1,1,2,3,99],answer:"wrong"}));
    const lines = (await response.json()).answer.split("\n");
    assert.equal(lines.length,2);
    assert.ok(lines[0].includes(weekday));
    assert.match(lines[0],/00:05/);
    assert.doesNotMatch(lines[1],/:/);
  }
});

test("deployment checks can identify the Worker without sending user data or secrets", async () => {
  for (const path of ["/transcribe", "/assistant", "/session"]) {
    const request = new Request("https://example.org" + path, { method: "POST" });
    const result = await handle(request, voiceEnv, async () => assert.fail("unexpected provider call"));
    assert.equal(result.status, 401);
    assert.equal(result.headers.get("X-LifeHub-Version"), "6.2");
    assert.equal(result.headers.get("Cache-Control"), "no-store");
    assert.deepEqual(await result.json(), {});
  }
});

test("session validation checks the bearer without contacting the AI provider", async () => {
  const request = new Request("https://example.org/session", {
    method: "POST",
    headers: { Authorization: "Bearer " + voiceEnv.LIFEHUB_TOKEN },
  });
  const result = await handle(request, voiceEnv, async () => assert.fail("unexpected provider call"));
  assert.equal(result.status, 200);
  assert.deepEqual(await result.json(), { connected: true });
});

test("extract prompt teaches relative delays and multi-item notes, ask prompt teaches follow-ups", async () => {
  const prompts = {};
  for (const mode of ["extract", "ask"]) {
    await handle(note({ mode, text: "ذكرني بعد عشر دقايق أشرب مي", records: [{ title: "x" }] }), voiceEnv, async (_, init) => {
      prompts[mode] = JSON.parse(init.body).messages[0].content;
      return completion(mode === "ask" ? { answer: "ok" } : { items: [{ kind: "task", title: "أشرب مي", due: "2027-01-01T00:10" }] });
    });
  }
  assert.match(prompts.extract, /relative to now/);
  assert.match(prompts.extract, /localTime/);
  assert.match(prompts.extract, /separate entries/);
  assert.match(prompts.ask, /follow-up/);
});
test("a relative reminder from the model keeps its minute-level time", async () => {
  const items = [{ kind: "task", title: "أشرب مي", due: "2027-01-01T00:10" }];
  const response = await handle(note({ text: "ذكرني بعد عشر دقايق أشرب مي" }), voiceEnv, async () => completion({ items }));
  assert.deepEqual(await response.json(), { items });
});
test("ask forwards follow-up conversation text with the local time", async () => {
  const text = "Conversation so far:\nQ: شو عندي بكرا؟\nFollow-up: طيب وبعد بكرا؟";
  const response = await handle(note({ mode: "ask", text, records: [{ title: "موعد", due: "2027-01-02" }] }), voiceEnv, async (_, init) => {
    const input = JSON.parse(JSON.parse(init.body).messages[1].content);
    assert.match(input.question ?? input.text ?? JSON.stringify(input), /طيب وبعد بكرا/);
    assert.ok(input.localTime);
    return completion({ answer: "عندك موعد" });
  });
  assert.equal((await response.json()).answer, "عندك موعد");
});
