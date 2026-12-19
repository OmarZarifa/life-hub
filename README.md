# LifeHub

A voice-first personal organizer for Android and iOS. Record a thought, see what was captured, and find it later by asking a question or browsing a list.

## First release

- Record and cancel a voice note. Preserve the user's words when processing fails.
- Extract multiple shopping items, tasks, calendar events and notes from one recording. Leave unspecified quantities empty. Ask about ambiguous appointment times before scheduling.
- Review, correct and undo results. Answer questions from saved information.
- Offer Arabic (RTL), English and Swedish interfaces independent of spoken language. Follow the device locale initially and fall back to English.

## Engineering decisions

Use Flutter and Dart for one mobile client. Keep feature logic independent of widgets and provider SDKs. Start with local storage. Introduce a TypeScript service when cloud inference is needed. Provider keys belong on the server. Never commit recordings, credentials or personal data.

Work in small, independently pushed commits on feature branches. Check formatting, static analysis and tests before merging. Deliver test builds separately from store releases.

## First acceptance scenario

A recording mentions two kilos of flour, an embassy appointment tomorrow at 09:00 and calling the internet provider. Expect one shopping item, one event and one task. Changing the interface language must not change their contents.

This is the product plan. See each pull request for implemented scope.
