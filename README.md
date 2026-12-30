# Mothlight

A small macOS browser for people and local agents. Open a window for browsing or start a separate session over MCP or JSON Lines. Each agent process gets its own temporary WebKit session.

**Version 0.2 uses your normal network connection.** There is no bundled proxy or anonymity layer. Websites can see your network address. Read [security and limitations](SECURITY.md) before using it.

![Mothlight's start page with a golden moth at dusk](Docs/start.png)

## Build and run

Use an Apple silicon Mac with macOS 15+, Xcode Command Line Tools and [Blood 0.0.27](https://github.com/anomalyco/blood/releases/tag/v0.0.27). The build was tested with Swift 6.0.3. Quit any running copy of this build before replacing it.

```sh
git clone https://github.com/cosmospan/mothlight.git
cd mothlight
./build.sh
open build/direct/Mothlight.app
```

The build compiles the Blood core to a static library, generates the C header, links the native host and signs the app locally with an ad hoc signature. No package manager, browser download, daemon or separate Blood runtime is required to launch the app. This development build has no Apple notarization.

## Browse

The address bar accepts HTTPS URLs, bare domains, localhost or 127.0.0.1 development URLs and DuckDuckGo searches. Use the star to save a bookmark, the pin to prevent a tab from sleeping, or the speedometer to inspect performance and change settings.

| Shortcut | Action |
| --- | --- |
| ⌘L / ⌘T / ⌘W | Focus address / new tab / close tab |
| ⌘K / ⌘D | Find tabs and bookmarks / toggle bookmark |
| ⌘F / ⌘R | Find on page / reload |
| ⌘= / ⌘− / ⌘0 | Zoom in / out / reset |

## Connect an agent

Open **Performance → Copy MCP configuration** for a JSON snippet containing the current executable path. Configure your MCP client to launch that executable with `--mcp`. For scripts, keep a single `--agent` process alive and exchange newline-delimited JSON over standard input and output.

```sh
build/direct/Mothlight.app/Contents/MacOS/Mothlight --agent <<'REQUESTS'
{"op":"open","url":"https://example.org/"}
{"op":"snapshot"}
{"op":"metrics"}
REQUESTS
```

[Agent guide](Docs/agents.md) · [Local benchmarks and reproduction](Docs/performance.md)

## Design

- [Blood](core/) handles address policy, DNS lookups, output limits, memory budgets and least-recently-used tab selection.
- [SwiftUI and AppKit](Mac/Browser.swift) draw browser controls. [WebKit](Mac/Engine.swift) handles HTML, JavaScript, graphics, HTTP caching and networking. New tabs allocate a web view only after navigation.
- [Tab management](Mac/Session.swift) drops eligible background web views under pressure and restores their navigation state on demand. An edited tab, media playback, or pinned work can keep more tabs awake. Pin important work because reloaded pages may lose in-page state.
- [The agent host](Mac/Agent.swift) uses a private WebKit content world for [semantic DOM snapshots](Mac/Agent.js). The normal browser opens no remote debugging port.

## Test

```sh
./build.sh
python3 Tests/integration.py
python3 Tests/mcp.py
```

Both scripts serve a temporary fixture on loopback. They check navigation, references, page actions, screenshots, page metrics, tab release and restoration. Python is needed only for tests. See the [benchmark notes](Docs/performance.md) for the optional comparison with Playwright MCP.

## License

[MIT](LICENSE). Mothlight is an independent experimental project.
