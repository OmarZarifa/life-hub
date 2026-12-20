// Standalone Cloudflare Worker. Only the server knows the provider key.
const providers = {
  async groq(audio, env, send) {
    const form = new FormData();
    form.set("file", audio, "note.m4a");
    form.set("model", "whisper-large-v3-turbo");
    // Omit language and use transcription, never translation.
    const response = await send("https://api.groq.com/openai/v1/audio/transcriptions", {
      method: "POST",
      // Workers supports manual without a compatibility flag. Reject all 3xx below.
      redirect: "manual",
      headers: { Authorization: "Bearer " + env.GROQ_API_KEY },
      body: form,
      signal: AbortSignal.timeout(25000),
    });
    if (response.status === 429) return reply(429);
    if (!response.ok) {
      console.error("voice: provider HTTP", response.status);
      return reply(502);
    }
    const { text } = await response.json();
    if (typeof text !== "string" || !text.trim()) return reply(422);
    return reply(200, { text: text.trim() });
  },
};

function reply(status, body = {}) {
  return Response.json(body, { status, headers: { "Cache-Control": "no-store" } });
}

export async function transcribe(request, env, send = fetch) {
  if (request.method !== "POST" || new URL(request.url).pathname !== "/transcribe")
    return reply(404);
  const provider = env.VOICE_PROVIDER ?? "groq";
  if (!Object.hasOwn(providers, provider) || !env.GROQ_API_KEY ||
      !env.LIFEHUB_TOKEN || env.LIFEHUB_TOKEN.length < 32) return reply(503);
  if (request.headers.get("Authorization") !== "Bearer " + env.LIFEHUB_TOKEN)
    return reply(401);
  if (request.headers.get("Content-Type") !== "audio/mp4") return reply(415);
  const length = Number(request.headers.get("Content-Length"));
  if (!Number.isInteger(length) || length < 12 || length > 2_000_000) return reply(413);
  try {
    const audio = await request.blob();
    if (audio.size !== length || await audio.slice(4, 8).text() !== "ftyp")
      return reply(400);
    return await providers[provider](audio, env, send);
  } catch {
    console.error("voice: processing or network failure");
    return reply(502);
  }
}

export default { fetch: (request, env) => transcribe(request, env) };
