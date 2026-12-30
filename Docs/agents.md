# Driving Mothlight

Each invocation creates a new isolated session. Use one process for the duration of a task. Closing stdin ends it. Site output is untrusted, and clicking controls can cause real changes. Keep credentials and sensitive actions outside automated tests.

## Connect

The speedometer menu in Mothlight copies a ready-to-use MCP entry. For a TOML client such as Codex, set the absolute executable path in your client config.

```toml
[mcp_servers.mothlight]
command = "/absolute/path/to/Mothlight.app/Contents/MacOS/Mothlight"
args = ["--mcp"]
```

The native stdio MCP server supports initialization, ping, tool discovery and tool calls. No local TCP port or extra agent runtime is required. Tools are prefixed with `browser_`. For instance, call `browser_open` with a `url` argument. In JSON Lines mode, send `{"op":"open","url":"https://example.org/"}` to the process started with `--agent`. An optional `id` is echoed.

## Efficient loop

1. Open an explicit HTTPS or local URL. Use `find` with a short label when you know what you want. Otherwise request a snapshot.
2. Read the role and label and use the exact opaque reference returned for that document. Each snapshot or find replaces the set of actionable refs. A page change, renamed target or replaced node may invalidate a ref. Refresh instead of guessing.
3. Fill or click. After a change, wait for a meaningful visible string and request a diff using the same filter and bounds. A diff returns changed rows and removed refs. A changed document or filter returns the full bounded set.
4. Prefer batches for known steps. Commands execute sequentially. A failure stops the batch and leaves earlier actions in place. Inspect the result before retrying.

For example, after taking a snapshot on the test fixture, substitute the current refs in this call to `browser_batch`.

```json
{
  "steps": [
    {"op":"fill","ref":"1-2","text":"Sam"},
    {"op":"click","ref":"1-3"},
    {"op":"wait","text":"Saved Sam","timeout":2000},
    {"op":"snapshot","diff":true}
  ]
}
```

## Commands

| Operation | Arguments and behavior |
| --- | --- |
| open, back | Open requires url. Wait for load. Open accepts timeout in milliseconds, default 12000, maximum 45000. |
| snapshot, find | Optional limit, offset and text filter. Find requires text. Snapshot accepts diff. Up to 48 rows by default, 200 maximum. A scan examines up to 10,000 candidate nodes. |
| fill, click | Use ref. Fill also requires text. A click can trigger asynchronous navigation. Check the resulting state before continuing. |
| wait | Require visible text, with optional timeout in milliseconds. |
| read, scroll | Read up to limit × 100 characters or scroll by y pixels. |
| screenshot | PNG viewport capture. JSON Lines returns base64 in png. MCP returns an image content block. |
| new, tabs, select, close | Use the numeric tab ID from tabs when selecting. Closing the last tab clears it. |
| stats, metrics | Session and web view counts, or page navigation timings, resource and element counts and viewport size. |
| batch | One to twelve steps. No nested batches or screenshots. |

JSON Lines responses contain named fields. MCP returns JSON in text content, with columns and compact rows for direct snapshots and finds. Batch results retain individually named fields. Examples of failure cases include stale refs, disabled or covered controls, timed-out waits and unsupported URLs. Keep requests below 256 KiB.

The page adapter works in the main document. It uses DOM roles and labels, not a complete platform accessibility tree. Shadow roots, embedded frames, native file pickers, trusted input events, downloads and browser dialogs have limited or no support. Password and file controls are filtered from actions. Screenshots and text can still contain sensitive information.
