# LifeHub API

Optional lightweight backend for cloud voice transcription (`/transcribe`) and AI extraction/Q&A (`/assistant`). Designed for single-user or personal deployments without storing recordings or journal entries on the server.

## Tests

Requires Node.js 24:

```bash
node --test apps/api/assistant.test.ts
```

## Cloudflare Worker (Recommended)

`voice.mjs` runs on Cloudflare Workers (Free plan) using Groq for Whisper transcription and LLM inference.

### Required Runtime Secrets

Configure these as encrypted Worker secrets (never commit them or enter provider keys in the mobile app):

- `GROQ_API_KEY`: API key from a Groq account/project.
- `LIFEHUB_TOKEN`: A random bearer token (at least 32 characters) shared only with your mobile client.

### Deployment

- Configuration lives in `../../wrangler.jsonc`.
- Deploy command: `npx --yes wrangler@4.176.0 deploy`
- The deploy script runs `node --test apps/api/assistant.test.ts` as a pre-deploy gate.

### Mobile Connection

In the mobile app's Cloud connection dialog, enter your Worker's HTTPS URL and your `LIFEHUB_TOKEN`. The token is stored locally in secure storage and sent via `Authorization: Bearer <token>`.

## Local Node Server (`server.ts`)

For running the text assistant locally behind HTTPS:

- Set `OPENAI_API_KEY` and `LIFEHUB_TOKEN` (32+ characters) in your environment.
- Run `node apps/api/server.ts` (binds to loopback on `PORT`, default `8080`, exposing `POST /assistant` with a 32 KB body limit).
- Place behind a reverse proxy with TLS, external rate limiting, and no request-body logging.

## API Contract

- `POST /transcribe`: Bearer-authenticated `audio/mp4` body; returns `{ "text": "..." }`.
- `POST /assistant`: Bearer-authenticated JSON payload for structured extraction or Q&A; returns structured JSON items or an answer string.
