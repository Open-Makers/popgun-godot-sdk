# Galleon Blacktide — 18th-Century Pirate Ship Arena FPS

Standalone 3-deck pirate ship Arena FPS shipped inside the PopGun Godot SDK (`addons/popgun/games/fps/`). It runs on the authoritative 128 Hz `rules-fps` simulation (hosted PopGun FPS server) with server-side lag-compensated hitscan, melee Cutlass, 6-pellet Brass Blunderbuss, 6 original pirate crew avatars, sea-shanty soundtrack, and deterministic 3D `.pgmap` BVH geometry.

## Quick start

1. Create an FPS server in your PopGun Server Panel with `map = "maps/blacktide.pgmap"` (from `crates/rules-fps/maps/blacktide.pgmap`). On join, the server announces the map file via `Control::MapFile` and the client downloads it over FastDL and verifies its SHA-256. Note the server's `<YOUR_SERVER_HOST>:<PORT>`.
2. Open `res://addons/popgun/games/fps/fps_arena.tscn` in Godot 4.5+ and press **F6** (Run Current Scene).
3. Choose your pirate crew member and click **Board Ship (Connect)** (enter your `<YOUR_SERVER_HOST>:<PORT>`). Five AI pirate bots join automatically on both crews.

## Map download (FastDL)

The server announces the map file (`url`, `sha256`, `size`) after Welcome; the client downloads it over HTTP(S) from the host's FastDL and verifies the SHA-256 before loading. Server operators enable FastDL in the hosting panel.

## Controls

| Input | Action |
|---|---|
| `W / A / S / D` | Move |
| Mouse | Aim (yaw & pitch) |
| `Left Click` | Fire pistol/blunderbuss or slash cutlass |
| `1 / 2 / 3`, `Q`, Scroll | Switch weapons (Flintlock Pistol / Boarding Cutlass / Brass Blunderbuss) |
| `Space` | Jump |
| `Shift` | Sprint |
| `M` / `N` | Mute sea-shanties / Next track |
| `Esc` | Menu (pirate picker, server address, crew bots, Credits & Sources) |

## Regenerating the server map (`maps/blacktide.pgmap`)

```bash
cargo run -p rules-fps --example gen_blacktide_map
```

Writes `crates/rules-fps/maps/blacktide.pgmap` (binary `PGM1` BVH mesh: 3 decks, 4 walkable ramps, 2 drop hatches, perimeter bulwarks, 8 TDM spawns, and overboard sea kill volume).

## Layout

- `fps_arena.tscn` / `fps_arena.gd` — playable 1st-person Galleon Blacktide client
- `blacktide_map.gd` — procedural 3-deck galleon 3D visual geometry matching `blacktide.pgmap`
- `blacktide_models.gd` — 6 original pirate crew avatars + 1st/3rd-person Flintlock, Cutlass, and Blunderbuss models
- `blacktide_audio.gd` — sea-shanty MP3 music player & procedural black-powder / steel SFX
- `audio/music/*.mp3` — 5 sea-shanty tracks
- `server.toml` — hosted-server config file (`rules = "fps"`, `tick_hz = 128`, `map = "maps/blacktide.pgmap"`; upload `crates/rules-fps/maps/blacktide.pgmap` to `<server home>/maps/blacktide.pgmap`)
- `CREDITS.txt` — asset & soundtrack attributions shown in the in-game Credits modal
