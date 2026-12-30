# Mothlight

An experimental, standalone macOS browser that runs its own Tor client. Blood handles address rules and Tor startup policy. SwiftUI draws the interface and Apple's WebKit renders pages.

![The Mothlight start page with a gold moth over a forest at dusk](Docs/start.png)

> **For experiments only.** Mothlight lacks Tor Browser’s anti-fingerprinting protections and per-site circuit isolation. Use [official Tor Browser](https://www.torproject.org/download/) for sensitive browsing. Read the [Tor Project's guidance on other browsers](https://support.torproject.org/tor-browser/security/using-tor-with-other-browsers/).

## Run

Build on an Apple silicon Mac with macOS 15 or newer, Xcode Command Line Tools and [Blood 0.0.27](https://github.com/anomalyco/blood/releases/tag/v0.0.27). The build uses Swift 6 in its default Swift 5 language mode. The app needs no separate Tor or Blood installation to run.

```sh
git clone https://github.com/cosmospan/mothlight.git
cd mothlight
./build.sh
open build/Mothlight.app
```

The first build downloads the [Tor Expert Bundle](https://www.torproject.org/download/tor/) 16.0.4 for macOS arm64. The script verifies its pinned SHA-256 digest, extracts Tor 0.4.9.18, libevent, GeoIP data and notices, then signs the app locally with an ad hoc signature. The build has no Apple notarization. Review the source before building. Quit Mothlight before replacing an existing build.

1. Click **Connect to Tor**. The app launches the bundled process on an automatic loopback port. Your network operator may observe a connection to Tor.
2. Use **Check Tor** to inspect the route for that request, or enter an HTTPS address, a v3 onion address or a DuckDuckGo search. Searches are sent to DuckDuckGo. The address filter expects ASCII hostnames and rejects IP literals, explicit ports and HTTP outside onion sites.
3. Click **Tor connected** and confirm to disconnect and close every tab. Quitting also stops the bundled client.

Use **⌘T** to create a tab, **⌘L** to edit the address, **⌘R** to reload and **⌘W** to close a tab. Closing the last tab with ⌘W exits the app. Up to twelve tabs share a nonpersistent WebKit data store. JavaScript and downloads are disabled, so some sites will not work.

## What runs where

| Source | Role |
| --- | --- |
| [core/lib.blood](core/lib.blood) | Distinguishes submissions from navigations, validates addresses, formats searches and exports the C interface |
| [core/tor.blood](core/tor.blood) | Supplies Tor arguments, parses startup events and requires a running process, loopback listener and complete bootstrap |
| [Mac/Engine.swift](Mac/Engine.swift) | Starts and stops Tor, applies a SOCKS5 proxy to the WebKit store with failover disabled, handles navigations and temporary tabs |
| [Mac/Browser.swift](Mac/Browser.swift) | Tab bar, navigation controls, search, status and disconnect flow |
| [Mac/Artwork.swift](Mac/Artwork.swift) | Original vector moth, forest and night sky |

No system proxy changes or existing Tor profiles are needed. Mothlight supplies its own configuration file and keeps its Tor state, including persistent guard selection, in `~/Library/Application Support/Mothlight/Tor/`. Disconnecting drops web views and the session store. It does not erase Tor state or guarantee removal of operating system traces.

## Verify

```sh
./build-core.sh
./build.sh
python3 Tests/proxy.py
```

The core script checks, tests and lints Blood before creating a static library and its generated C header. The Python test starts a local rejecting SOCKS5 server. It checks that WebKit requests a domain name through the proxy and reports a failed page load when the server rejects it.

The optional command below connects to the public Tor network and loads the check service in WebKit. Quit other Mothlight instances first. It requires the check service to report a Tor exit and prints no IP address.

```sh
build/Mothlight.app/Contents/MacOS/Mothlight --check-tor
```

These checks cover individual requests. They cannot establish absence of leaks across other WebKit processes, DNS lookups, redirects, embedded resources or OS services. See [SECURITY.md](SECURITY.md).

## License

The original Mothlight source and artwork are [MIT licensed](LICENSE). The repository contains source and a rendered preview. It does not redistribute the Tor client. Third-party components have their own terms. See the Tor Expert Bundle notices copied to `Contents/Resources/docs` in a local build and the [upstream distribution](https://dist.torproject.org/torbrowser/16.0.4/). Review all applicable licenses and source distribution requirements before redistributing binaries.

Mothlight is independent of the Tor Project and Anomaly.
