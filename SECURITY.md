# Security and limitations

Mothlight is an unaudited research prototype for local experiments. Do not rely on it for anonymity, confidential accounts or hostile environments. For sensitive browsing, use [Tor Browser](https://www.torproject.org/download/).

- Stock macOS WebKit can have a distinctive fingerprint. Mothlight does not implement Tor Browser's browser patches, first-party circuit separation, letterboxing or identity reset.
- The browser uses a shared temporary web data store per connection. Sites can correlate tabs and activity. Addresses and content may be present in memory, crash reports or operating system caches.
- Navigation rules concern browser actions and responses. Subresource fetching, name resolution, OS services and WebKit's own processes do not all pass through that code. A successful exit check cannot rule out other traffic paths.
- The Tor SOCKS listener uses a dynamically allocated loopback port. Other processes on the same Mac may be able to use it. Tor state persists across sessions. This prototype has no custom application sandbox or packet firewall.
- The client is pinned at build time. There is no auto-updater. Review upstream Tor and WebKit fixes regularly and rebuild with reviewed dependencies. Blood is pre-alpha. Mothlight delegates Tor protocol handling to the Tor Project client.
- Avoid posting visited addresses, credentials, exit addresses, configuration directories, or raw diagnostic logs in issues. Use a minimal synthetic reproduction and report sensitive findings privately to the maintainers.
