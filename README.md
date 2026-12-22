<p align="left">
  <img src="docs/icon.png" alt="LifeHub App Icon" width="72" height="72" />
</p>

# LifeHub

A voice-first personal memory and organizer app for Android (with iOS support planned). Record a thought in Arabic, English, or Swedish, review structured items before saving, attach documents or photos, and find anything later by asking questions or browsing category tiles.

---

## Screenshots

| Voice Capture | Review & Attachments | Category Grid | Private Vault |
| :---: | :---: | :---: | :---: |
| ![Voice Capture](docs/screenshots/01-capture.png) | ![Review & Attachments](docs/screenshots/02-review.png) | ![Category Grid](docs/screenshots/03-categories.png) | ![Private Vault](docs/screenshots/04-vault.png) |

---

## Features

- **Voice-First Capture & Review**
  - Speak naturally or type to capture shopping items, tasks, calendar events, and notes in one pass.
  - Supports relative time expressions (e.g. *"in 10 minutes"*, *"بعد عشر دقايق"*) and recurring schedules.
  - Every extracted item goes through a **Review** screen before saving—no silent writes.
- **Multilingual Smart Recall & Assistant**
  - Ask questions in Arabic (formal & Levantine), English, or Swedish—either by typing or using the assistant microphone.
  - Supports multi-turn follow-ups (e.g. *"and the day after tomorrow?"* / *"طيب وبعد بكرا؟"*), date-range filtering, and an offline summary fallback.
  - Supports voice commands to edit, move, rename, or delete saved entries with confirmation and Undo.
- **App-Style Category Grid**
  - Organizes entries into visual category tiles (*Car, Documents, Home, Bills, Shopping, Calendar, Ideas, Family*, plus custom categories).
  - Each category scopes filters and new entries to the item types that belong there.
- **Local Document & Photo Attachments**
  - Attach PDFs or images from storage, or snap a photo directly with the camera.
  - Files are stored in the user-visible `Documents/LifeHub` folder on Android and are automatically removed from disk when unlinked or deleted (respecting Undo).
- **Exact Reminders & Home-Screen Widget**
  - Schedules local notifications with timezone support, exact alarms when permitted, and rolling recurrence.
  - Includes an Android home-screen quick-capture widget for one-tap voice or text entry.
- **Biometric-Protected Private Vault**
  - Dedicated **Vault** category locked with the phone's biometrics (face/fingerprint) or device PIN/pattern.
  - Ideal for saving where keys, valuables, or sensitive notes and camera photos are kept—stored privately inside app storage (hidden from the File Manager) and excluded from global search, Today view, and cloud AI prompts.
- **Local-First & Privacy-Conscious**
  - All entries are stored locally in SQLite.
  - Works offline with on-device speech recognition and Gemini Nano (on supported Android devices), or optionally connects to a self-hosted Cloudflare Worker backed by Groq (Whisper + LLM).

---

## Architecture

LifeHub follows a **Local-First, Feature-Driven Architecture**. All personal data, attachments, and search run locally on the device; the Cloudflare Worker is an optional stateless proxy that protects provider API keys.

### System Overview

```mermaid
flowchart TB
  subgraph Mobile["Flutter App (apps/mobile)"]
    direction LR
    Voice["Voice Module<br/>Dictation, Outbox, VoiceButton"]
    Org["Organizer Module<br/>Topics, Parser, Review, Vault, Reminders"]
    Asst["Assistant Module<br/>Memory Recall, Conversation, Panel"]
  end

  subgraph Native["Local Storage & Kotlin Bridges (Android)"]
    direction LR
    DB["SQLite v4<br/>Entries, Recurrence, Attachments"]
    Files["MediaStore + App Vault<br/>Documents/LifeHub & vault_files/"]
    Sec["FlutterSecureStorage<br/>Encrypted Session Token"]
    Bridges["Kotlin Bridges<br/>Attachments, AutoDictation, VaultLock,<br/>LocalAssistant (Gemini Nano), CaptureWidget"]
  end

  subgraph Cloud["Optional Cloud Gateway (apps/api/voice.mjs)"]
    direction LR
    Session["POST /session<br/>Token Check"]
    Whisper["POST /transcribe<br/>Groq Whisper v3 Turbo"]
    LLM["POST /assistant<br/>Groq LLM (JSON Schema)"]
  end

  Voice --> Bridges
  Org --> DB
  Org --> Files
  Org --> Bridges
  Asst --> DB
  Asst --> Sec
  Asst --> Bridges
  Voice -. "HTTPS + Bearer Token (Optional)" .-> Whisper
  Asst -. "HTTPS + Bearer Token (Optional)" .-> Session
  Asst -. "HTTPS + Bearer Token (Optional)" .-> LLM
```

### Capture & Review Flow

```mermaid
flowchart LR
  In["Voice / Text / Home Widget"] --> STT["Transcription<br/>Groq Whisper or AutoDictation"]
  STT --> Parse["Extraction & Classification<br/>Groq LLM / Gemini Nano / Local Parser"]
  Parse --> Review["Mandatory Review Screen<br/>Edit, Attach PDF/Camera, Pick Category"]
  Review --> Save["SQLite v4 + Exact Alarms"]
```

### Local-First Recall & Private Vault

```mermaid
flowchart LR
  Q["User Question<br/>(Voice or Text)"] --> Mem["memory.dart<br/>Synonyms + Date Filter + Context<br/>(Excludes Vault)"]
  Mem --> Top["Top 12 Matching Entries"]
  Top --> Ans["Groq LLM / Gemini Nano / Offline Summary"]

  VaultTap["Tap Private Vault"] --> Bio["VaultLock (Biometric / Device PIN)"]
  Bio -->|"Unlocked"| VaultUI["Private Notes & Camera Photos<br/>(App-Private Storage, Auto-Locks on Background)"]
```

### Attachments & Undo Lifecycle

```mermaid
flowchart LR
  Add["Pick File or Take Photo"] --> Store["Save to Documents/LifeHub<br/>(or vault_files/ if Private)"]
  Store --> Del["Delete Entry"]
  Del --> Trash["Move to Cache Trash<br/>(Removed from File Manager immediately)"]
  Trash -->|"Tap Undo"| Restore["restore() back to Documents/LifeHub<br/>& Update SQLite URI"]
  Trash -->|"Next Action / Close"| Purge["purgeTrash() permanently"]
```

---

## Tech Stack

| Layer | Technology |
| --- | --- |
| Mobile UI & Logic | Flutter / Dart (`apps/mobile`) |
| Local Storage | SQLite (`sqflite`) + `Documents/LifeHub` (`MediaStore`) + App-Private Vault |
| Native Android Bridges | Kotlin (`Attachments`, `AutoDictation`, `VaultLock`, `CaptureWidget`, `LocalAssistant`) |
| Optional Cloud API | Cloudflare Worker / Node.js TypeScript (`apps/api`) |
| Cloud AI (Optional) | Groq (Whisper transcription + LLM extraction & Q&A) |
| CI/CD | GitHub Actions (`mobile.yml`, `worker.yml`) |

---

## Project Structure

```text
life-hub/
├── .github/workflows/
│   ├── mobile.yml              # Flutter analyze, tests, and Android preview/release APK builds
│   └── worker.yml              # API unit tests
├── apps/
│   ├── api/                    # Optional Cloudflare Worker & local Node gateway
│   │   ├── assistant.ts        # Extraction & Q&A helpers
│   │   ├── assistant.test.ts   # Node test suite
│   │   ├── server.ts           # Local Node HTTP server
│   │   ├── voice.mjs           # Cloudflare Worker entry point (/transcribe, /assistant)
│   │   └── README.md
│   └── mobile/                 # Flutter client (Android & iOS)
│       ├── android/            # Kotlin bridges (Attachments, VaultLock, AutoDictation, Widget)
│       ├── ios/                # iOS runner configuration
│       ├── lib/
│       │   ├── app.dart
│       │   ├── main.dart
│       │   ├── features/
│       │   │   ├── assistant/  # Memory recall, conversation context, Nano & gateway
│       │   │   ├── organizer/  # SQLite journal, parser, commands, topics, reminders, UI
│       │   │   └── voice/      # Dictation, cloud audio outbox, recorder, voice button
│       │   └── l10n/           # Arabic (RTL), English, and Swedish localizations
│       └── test/               # Unit & widget test suites
├── docs/                       # App icon and screenshots used in README
├── tools/transfer/             # ADB helper scripts for migrating preview app data
├── wrangler.jsonc              # Cloudflare Worker configuration
└── README.md
```

---

## Getting Started

### Mobile App (`apps/mobile`)

Requires Flutter `3.50.3` (Dart `3.14.3`) and Android SDK 26+.

```bash
cd apps/mobile
flutter pub get
flutter gen-l10n
flutter run
```

Run formatting, static analysis, and tests:

```bash
cd apps/mobile
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

### Optional Cloud API (`apps/api`)

Requires Node.js `24`.

```bash
node --test apps/api/assistant.test.ts
```

See [apps/api/README.md](apps/api/README.md) for Cloudflare Worker deployment, environment secrets (`GROQ_API_KEY`, `LIFEHUB_TOKEN`), and local Node server instructions.

---

## Localization

Interface strings are independent of the spoken or stored content language and support:
- **Arabic** (`ar`, RTL)
- **English** (`en`)
- **Swedish** (`sv`)

---

## Privacy & Safety Design

- **No provider keys in the mobile app:** API keys stay on the server; the mobile app only holds a revocable session token in secure storage.
- **Review before save:** Extracted items are always shown for confirmation and editing before writing to SQLite.
- **Safe deletion:** Deleting an entry requires confirmation and offers an Undo action before permanently removing attached files.
