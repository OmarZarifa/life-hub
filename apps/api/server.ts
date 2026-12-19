import { createServer } from "node:http";
import { timingSafeEqual } from "node:crypto";
import { respond } from "./assistant.ts";

const token = process.env.LIFEHUB_TOKEN;
const apiKey = process.env.OPENAI_API_KEY;
if (!apiKey || !token || token.length < 32)
  throw new Error("Configure server secrets first.");
const expected = Buffer.from("Bearer " + token);
let windowStart = Date.now(),
  requests = 0;
createServer(async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  res.setHeader("Content-Type", "application/json");
  const fail = (status: number) => {
    res.writeHead(status);
    res.end("{}");
  };
  if (req.method !== "POST" || req.url !== "/assistant") return fail(404);
  const provided = Buffer.from(req.headers.authorization ?? "");
  if (
    provided.length !== expected.length ||
    !timingSafeEqual(expected, provided)
  )
    return fail(401);
  if (Date.now() - windowStart > 60000) {
    windowStart = Date.now();
    requests = 0;
  }
  if (++requests > 15) return fail(429);
  try {
    const chunks: Buffer[] = [];
    let size = 0;
    for await (const part of req) {
      size += part.length;
      if (size > 32768) return fail(413);
      chunks.push(part);
    }
    const payload = JSON.parse(Buffer.concat(chunks).toString());
    const result = await respond(payload, apiKey);
    res.end(JSON.stringify(result));
  } catch (e) {
    fail(e instanceof TypeError || e instanceof SyntaxError ? 400 : 502);
  }
}).listen(Number(process.env.PORT ?? 8080), "127.0.0.1");
