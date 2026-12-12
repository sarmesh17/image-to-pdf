# Image to PDF

An Android app built with Flutter that turns photos and scans into PDFs, and lets you ask AI questions about any PDF you made.

| Home | Editor | Converting | Result | Ask AI |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/home-light.png" width="160" alt="Home screen with recent PDFs"> | <img src="docs/screenshots/editor-light.png" width="160" alt="Editor: name the file, pick a page size, reorder pages"> | <img src="docs/screenshots/converting-light.png" width="160" alt="Converting animation"> | <img src="docs/screenshots/result-light.png" width="160" alt="Result screen"> | <img src="docs/screenshots/ask-ai-light.png" width="160" alt="Ask AI summarizing a four-page PDF"> |
| <img src="docs/screenshots/home-dark.png" width="160" alt="Home screen, dark theme"> | <img src="docs/screenshots/editor-dark.png" width="160" alt="Editor, dark theme"> | <img src="docs/screenshots/converting-dark.png" width="160" alt="Converting animation, dark theme"> | <img src="docs/screenshots/result-dark.png" width="160" alt="Result screen, dark theme"> | <img src="docs/screenshots/ask-ai-dark.png" width="160" alt="Ask AI answering questions in English and Hinglish"> |

## Features

- **Camera or gallery.** Scan a page with the camera or pick several images at once.
- **Editor.** Name the file, drag pages to reorder them, remove pages, and choose A4, Letter or fit-to-image pages with an optional white margin.
- **Small files.** Images are downscaled to about 300 dpi and saved at 85% JPEG quality. The four-page PDF in the screenshots is 497 KB.
- **Smooth while working.** PDFs are built on a background isolate, so the UI and animations never freeze.
- **Ask AI.** Chat with any saved PDF: summarize it, or ask "What is the total on this bill?". Answers name the page they came from, come back in the language you ask in (English or Hinglish, for example), and follow-up questions keep the conversation.
- **Save, share, open.** Save to the phone's Downloads folder (MediaStore on Android 10+), share, or open in any PDF viewer.
- **Glass UI.** Light and dark themes that follow the system setting, custom-painted animations, and support for the system's reduce-motion setting.

## How Ask AI works

```
Flutter app  ──PDF + chat──▶  ask_server (Node.js)  ──▶  Claude API
             ◀────answer────                        ◀──
```

The app never holds the API key. It sends the PDF and the chat so far to a small Express server, which calls the Claude API with the key from an environment variable. The PDF is cached on the API side, so follow-up questions within five minutes cost much less than the first one.

## Tech stack

| Part | Built with |
| --- | --- |
| App | Flutter, Dart, `pdf`, `image`, `image_picker`, `http` |
| Android | Kotlin platform channel for saving to Downloads |
| Server | Node.js, Express, Anthropic SDK |
| Tests | `flutter_test` widget and unit tests, a fake HTTP server for the AI chat |

## Project structure

```
image_to_pdf/        Flutter app
  lib/screens/       home, editor, converting, result, Ask AI
  lib/services/      PDF building, image picking, downloads, Ask AI client
  lib/widgets/       glass UI and the animations
  test/              widget and unit tests
ask_server/          Node.js server that calls the Claude API
docs/screenshots/    images for this README
```

## Run it

**App** (Flutter 3.41 or newer):

```powershell
cd image_to_pdf
flutter pub get
flutter run
```

**Ask AI server** (Node.js 20 or newer, and a Claude API key from https://platform.claude.com/settings/keys):

```powershell
cd ask_server
npm install
$env:ANTHROPIC_API_KEY = "your-key"
npm start
adb reverse tcp:8787 tcp:8787
```

`adb reverse` lets the phone or emulator reach the server at `127.0.0.1:8787`.

## Tests

```powershell
cd image_to_pdf
flutter test
```

The tests cover the PDF builder, the editor, the converting animation, saving to Downloads and the Ask AI chat. They need no network and no API key.

## Notes

- Ask AI sends the PDF to the Claude API. Everything else stays on the phone.
- The server is meant to run on your own computer during development. A public release would need it hosted with sign-in and usage limits.
