# Security and limitations

Mothlight 0.2 is an experimental direct browser. It does not provide anonymity. Websites see your normal connection and your configured resolver can observe hostnames. A shortcut hover may trigger DNS before a visit. No system DNS, proxy or other network settings are changed.

The browser uses Apple's WebKit and a nonpersistent website data store. Tabs in the same process share cookies and site data. Saved bookmarks persist in standard macOS preferences. The app cannot guarantee removal of operating system traces. Keep macOS up to date. This prototype has no custom app sandbox, auto-updater or independent security audit. Blood is pre-alpha.

Agent mode uses a fresh process and nonpersistent WebKit session with no access to the regular window's tabs or saved bookmarks through its tools. The local client controls the session over stdin. Only use trusted clients. No arbitrary script evaluation tool is exposed. Sites still run JavaScript and may access network resources, including local services. URL validation is not a network sandbox. Do not expose agent stdin to untrusted callers.

Treat all page content, labels and tool results as untrusted data. Verify targets before submitting forms. Require human review for sensitive actions. Avoid credentials and private pages during automation. Screenshots, page text, URLs and client logs may expose private data.

Avoid posting visited addresses, credentials, screenshots with personal data or raw logs in issues. Use synthetic examples and report sensitive findings privately to the maintainers.
