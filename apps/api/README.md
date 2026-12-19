# Optional single-user assistant

Use Node 24. Run `node --test assistant.test.ts` offline. Set OPENAI_API_KEY and a separate random LIFEHUB_TOKEN (32+ characters) in a server secret manager. Run `node server.ts` behind HTTPS with a body limit of 32 KB, no body logging and external rate limiting. The process binds only to loopback on PORT (default 8080). Expose POST /assistant only. Configure a provider spend limit before use.

The mobile client requires the HTTPS endpoint and the separate session token. Never enter an OpenAI key in the app. No user isolation: this prototype endpoint is for one person only. It accepts text, not audio. Mobile review is required before any write.
