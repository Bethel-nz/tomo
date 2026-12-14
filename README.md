# Tomo

An AI language tutor for iPhone. Pick the language you're learning, and Tomo teaches you in short chats,
remembers what you know, and reshapes your lessons as you go.

## Run

Open `Tomo.xcodeproj` in Xcode 27 and run the `Tomo` scheme on an iOS 26+ simulator.
In the app, connect a model with your own API key (Claude, OpenAI, Gemini or OpenRouter).
The key stays in the Keychain.

## What's inside

- **Setup**: pick a language, drag to say where you are, set minutes a day.
- **Your path**: lessons Tomo writes and rewrites for you. Switch language any time; each keeps its own path.
- **Notes**: Tomo keeps notes on you and reads them at the start of every chat.
- **Flashcards**: Tomo hands you cards mid-chat. Tap the dot to reveal the meaning. They collect in your deck.
- **On device**: notes, chats and cards live in one SQLite file (GRDB).
