# What we measured

These are local measurements on one Apple M2 Mac with 8 GiB of RAM. They show the cost of two agent operations on a small page. They do not predict rendering speed on the wider web.

## Warm MCP calls

| Operation | Mothlight 0.2 | Playwright MCP 0.0.88 | Mothlight / Playwright response bytes |
| --- | ---: | ---: | ---: |
| Snapshot | 0.917 ms | 2.551 ms | 1,395 / 1,649 |
| Find “Choice 24” | 0.489 ms | 1.778 ms | 156 / 302 |

The harness keeps both processes open, loads the same local form with 40 numbered buttons, performs four warm-ups per operation, alternates order and reports the median of 20 calls per tool. Timing includes local MCP transport and Python response decoding. The byte count measures UTF-8 text returned to the client, excluding the JSON-RPC envelope. Startup, navigation and model inference are excluded.

Mothlight uses WebKit and a flat, filtered DOM summary. Playwright uses isolated headless Chrome 159 and a richer accessibility tree with hierarchy and context. They return different information. The harness checks the same numbered choices and form controls, without requiring identical representations. These results support a narrower claim about latency and output on this fixture. Use a broader automation engine when a task depends on full accessibility semantics or complex input.

A ten-run local batch of fill, click, wait and diff took a median 1.015 ms in Mothlight after four warm-ups. The fixture updates synchronously. Real asynchronous operations can take much longer.

## Tabs

In the 12-tab fixture, four web views remained live and eight tabs slept. Weak references confirmed that eight views were released. Selecting a sleeping tab reloaded its address and the edited tab retained its state. These counts do not measure total RAM. WebKit may retain renderer processes or cached resources after a view is released.

The normal target is four live tabs at up to 8 GiB, six through 16 GiB and eight above that. Memory saver or a memory pressure warning lowers the target to two. Critical pressure lowers it to one. The active tab, pinned tabs, loading pages, detected interactions, playback and certain navigations are protected. The target is soft.

## DNS and page timing

Hovering for 120 ms over a start-page shortcut can warm the system resolver. Two workers handle queued hints. Repeated hints for the same host are suppressed for 60 seconds. Answers and expiry stay under macOS control. A hint may be sent even if you never open the page. Toggle the feature in Performance.

A separate run of the Blood resolver on example.org took 57.449 ms on the first call and 0.907 ms median for ten subsequent calls. GitHub took 1.078 ms and 0.735 ms respectively. Cache state was uncontrolled. These figures cannot establish a page-load improvement. The metrics command reports what WebKit exposes for the actual page. Zero can reflect cache reuse or unavailable detail.

## Reproduce

Build Mothlight first. The integration and MCP scripts use only Python's standard library. The optional benchmark needs Chrome and the specified Playwright MCP package. It launches a separate temporary Chrome profile.

```sh
python3 Tests/integration.py
python3 Tests/mcp.py
npm install --prefix build/compare --ignore-scripts @playwright/mcp@0.0.88
python3 Tests/benchmark.py "$PWD/build/compare/node_modules/.bin/playwright-mcp"
```

The optional DNS check sends hostname lookups through your Mac's configured resolver.

```sh
swiftc -O -target arm64-apple-macosx15.0 -import-objc-header build/Core.h \
  Mac/Engine.swift Mac/Session.swift Tests/DNS.swift build/libCore.a -o build/dns-test
build/dns-test example.org github.com
```
