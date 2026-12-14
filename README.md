# Tomo

An AI Japanese tutor for iPhone (SwiftUI, iOS 26+), built as an embedded agent. Tomo keeps its own
notes about the learner as files and reads them at the start of every chat.

## Run

Open `Tomo.xcodeproj` in Xcode 27 and run the `Tomo` scheme on a simulator. GRDB comes in through
Swift Package Manager. In the app, open Settings (gear) and paste a Claude API key.

## How it works

- **Workspace** (`Storage/Workspace.swift`): a virtual file system in one SQLite table
  (`files(path, content, updatedAt)`), indexed by an FTS5 table with the trigram tokenizer, so
  substring search works for Japanese. Queries with a term under 3 characters fall back to `LIKE`.
- **Agent tools** (`Agent/TutorTools.swift`): `read_file`, `write_file`, `list_files`, `search_files`.
  No code sandbox.
- **Self-shaping notes**: `/learner/profile.md`, `/learner/weak-spots.md`, `/lessons/NN-*.md`
  (the home-screen path: `# Title`, then `status: done|current|locked`), and optional `/journal/`.
  When a chat starts, these are inlined into its system prompt, which is then frozen for that chat
  (`conversations.system`) so every request shares a cacheable prefix.
- **Chat history** (`Storage/ChatStore.swift`): each message's exact API content blocks are stored
  and replayed unchanged, thinking blocks included.
- **Model** (`Agent/ClaudeClient.swift`): raw-HTTP streaming to the Messages API with adaptive
  thinking, `effort: medium`, auto prompt caching, eager tool-input streaming, and server-side
  refusal fallbacks (Opus and Sonnet). The default model is Claude Opus 5.5; you can switch it in Settings.
- **Streaming transport** (`Agent/SSE.swift`, `ClaudeClient.stream`): follows greppa's
  `sseIterator`. A 90s idle bound treats silence as a dead connection. A body that ends without
  `message_stop` counts as an outage. Retries use jittered backoff with a time budget anchored to
  the last delivered event. Running out of retries raises `stream_exhausted`. The API has no
  resume cursor, so a retry restarts the turn and the UI shows "Reconnecting…".
- **API key**: Keychain only, never SQLite.

## Design

Calm, dark, Liquid Glass. The search pill morphs into a glass panel over the blurred home screen.
Long-press a reply and choose "Share as image" to get a paper card with a QR code that holds the
snippet text.
