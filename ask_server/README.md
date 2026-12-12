# Ask server

The Image to PDF app's **Ask AI** screen talks to this server, and the server talks to Claude. The API key stays here, never in the app.

## Run it

First time only:

```powershell
npm install
```

Every time:

```powershell
npm start
adb reverse tcp:8787 tcp:8787
```

`adb reverse` lets the phone reach this computer at `127.0.0.1:8787`. Run it again after the emulator or phone restarts.

The key comes from the `ANTHROPIC_API_KEY` environment variable. Errors show in this window:

- `401`: the key is wrong. Make a new one at https://platform.claude.com/settings/keys
- `credit balance is too low`: add credits in the Claude Console.

## Cost

Each question is billed to the API key. A PDF page is about 1,600 tokens; follow-up questions within 5 minutes reuse the cached PDF and cost much less. For a cheaper model, change `model` in `server.js` to `claude-haiku-5-5`.

The server only works while this computer is on. Before giving the app to other people, the server has to be hosted online with sign-in and limits.
