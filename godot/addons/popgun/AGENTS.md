# PopGun Godot SDK — Agent Instructions

Machine-readable contract: `res://addons/popgun/capabilities.json`.
Pinned to Godot **4.5+**, SDK **0.1.0**, protocol core **v1**.

## Boundaries (Local vs PopGun MCP)

- **Do locally (Godot project files):** edit `.tscn`/`.gd`, validate `sector.toml`, follow `res://addons/popgun/docs/getting-started.md`, spawn local demo bots.
- **Do remotely (PopGun user-panel MCP):** start/stop/restart the hosted server, read `IP:Port`, update gameplay tuning/config, inspect server logs and metrics.
- **Never do:** write custom server code, build peer-to-peer hosting, implement client-authoritative damage, or connect clients directly to databases.

## Quick Integration

1. Verify `addons/popgun/popgun.gdextension` is loaded in Godot 4.5+ (Project → Reload Current Project).
2. Read `addons/popgun/capabilities.json` before assuming supported rulesets (`space`, `fps`, `moba`, `test`) or defaults (UDP port `7777`).
3. Start from `res://addons/popgun/docs/getting-started.md` or the standalone `Open-Makers/popgun-space-arena-godot` repository as the reference client example.
4. For session-based genres (`fps`, `moba`), request a match endpoint via Matchmaker HTTP `POST /matchmake` or connect directly to the hosted server `IP:Port` returned by PopGun MCP.

## Diagnostics & Recovery

| Error code | Retryable | Recovery |
| --- | --- | --- |
| `INCOMPATIBLE_GODOT_VERSION` | no | Upgrade Godot to 4.5+ and reinstall the matching SDK release. |
| `INCOMPATIBLE_PROTOCOL_VERSION` | no | Match the server version and `popgun-godot-sdk` release tag. |
| `UNSUPPORTED_RULESET` | no | Use a ruleset listed in `capabilities.json` (`space`, `fps`, `moba`, or `test`). |
| `UNSUPPORTED_MECHANIC` | no | Replace with supported server config/tuning via PopGun MCP. |
