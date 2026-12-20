# Optional single-user assistant

Use Node 24. Run `node --test assistant.test.ts` offline. Set OPENAI_API_KEY and a separate random LIFEHUB_TOKEN (32+ characters) in a server secret manager. Run `node server.ts` behind HTTPS with a body limit of 32 KB, no body logging and external rate limiting. The process binds only to loopback on PORT (default 8080). Expose POST /assistant only. Configure a provider spend limit before use.

The mobile client requires the HTTPS endpoint and the separate session token. Never enter an OpenAI key in the app. No user isolation: this prototype endpoint is for one person only. It accepts text, not audio. Mobile review is required before any write.

## Optional voice transcription for one tester

Use a separate Cloudflare Worker on the Free plan. No OpenAI key or Node service is required for voice. For a new installation create the Worker and add two encrypted runtime secrets under Settings. For an existing installation leave the runtime secrets unchanged.

- GROQ_API_KEY is a key from a dedicated Groq Free account or project. Keep billing disabled.
- LIFEHUB_TOKEN is a different random password, at least 32 characters. Generate 48 random alphanumeric characters with a password manager. Use a different value from the text service.

In LifeHub Voice select Cloud dictation below the microphone, enter the HTTPS workers.dev URL and the session token. Never enter the Groq key. The connection is kept in memory only. Tap the mic to start and stop to send. Discard cancels. Two minutes triggers automatic submission. Test with non-sensitive speech. Recordings pass through Cloudflare to Groq. The worker does not persist audio or transcripts. The platform and provider have their own policies. Rotate secrets if exposed and disable the Worker after testing.

The mobile contract is a bearer-authenticated POST to /transcribe with audio/mp4 and a response containing a text string. To change providers implement another adapter in voice.mjs, adjust the configuration check and set VOICE_PROVIDER on the worker. Update the in-app privacy disclosure before changing where audio goes. No change to the recording protocol is needed. The voice route provides transcription only. It has no per-user isolation. Add rate controls and individual authentication before expanding access.

## Groq organizer on the same Worker

Use the automatic deployment described below. Connect the separate Connect AI dialog to the same HTTPS origin with /assistant appended, using the same session token. LifeHub Voice 0.3 mentions OpenAI in the dialog because it originally targeted the Node gateway. This Worker sends requests directly to Groq using its hosted GPT-OSS model. No separate OpenAI credentials are used. Do not direct clients to this Worker without telling users where their data goes.

The arrow sends the editable transcript or typed text with phone local time. No records are sent for extraction. Ask LifeHub can send up to 12 matching entries. Both paths use the same free account quota for the text model. Review suggestions before saving. Neither operation modifies the journal on the server. If the provider rejects the request, check the assistant HTTP log code without copying credentials or personal data.

## Worker continuous delivery

GitHub Actions checks the Worker without production credentials. Cloudflare Workers Builds handles production deployment. Both paths use the test command in wrangler.jsonc. A failing test exits before Wrangler uploads the bundle. Deployment depends on this test gate, independently of the Flutter workflow.

Connect the existing lifehub-voice Worker once through Settings → Builds → Connect. Grant the Cloudflare GitHub app access to OmarZarifa/life-hub only. Use these settings for the current prototype.

- Select feat/mobile-foundation as the production branch. Disable non-production builds. Restrict write access to this branch to trusted maintainers. Switch production to main when the project lands there.
- Use the repository root. Leave Build command empty. Deploy command is `npx --yes wrangler@4.176.0 deploy`.
- Include watch paths `apps/api/*`, `wrangler.jsonc` and `.node-version`. Keep GROQ_API_KEY and LIFEHUB_TOKEN as runtime secrets only.
- Check the first build log for passing tests and match the active deployment to the Git commit. Verify both POST routes reject requests without a token with HTTP 401 and test dictation from the app. A 503 indicates missing runtime configuration.

For recovery, use Deployments to roll back to the last working version, then revert the offending commit on the production branch before pushing other server changes. Avoid editing production source in the dashboard, since the next push replaces it.
