# PopGun — New Nassau (Caribbean Pirate Sandbox)

Standalone Golden Age of Piracy Caribbean survival & settlement-building sandbox shipped inside the PopGun Godot SDK (`addons/popgun/games/survival/`). Connects to the authoritative 20 Hz `rules-survival` server (`popgun-survival`) with lazy RLE 16×64×16 chunk streaming.

## Island & Gameplay Loop

- **Bounded Caribbean Island**: outer coral reef ring, turquoise lagoon, white-sand beaches with coconut palms (and harvestable coconuts), dense tropical jungle, interior rocky peak (`y = 46`), and a freshwater stream cascading from the peak down to the NE harbor bay.
- **Grounded Shipwreck & Salvage Chests**: spawn on the NE beach next to your wrecked brigantine (`wx = 10..26, wz = 9..15`) and salvage 3 sea-chests for a **Boarding Cutlass**, **Flintlock Pistol**, **Salvage Hatchet**, **Rations**, **Deck Planks**, **Canvas Sails**, and **Iron**.
- **Living Fauna, Nocturnal Natives & Night Hurricanes**: reef fish and land crabs in the shallows, wild boars, mountain goats, and flying macaw parrots; hunted fauna leave harvestable carcasses on the ground. Island warriors emerge from the interior jungle **only at night** with spear standoff, and nocturnal hurricanes hurl flying storm debris (seek shelter under thatch/deck roofs; storms wash fresh flotsam chests ashore).
- **Build the Second Nassau**: construct a **Harbor Pier** (`Deck Planks` over the lagoon), **Shipyard** (`Shipwright Bench`, `Canvas Sail`, `Deck Cannon`), and **Pirate Town** (`Fort Palisade`, `Palm Thatch`, `Tiki Torch`) to advance from *Castaway Camp* (Tier 0) to *Second Nassau* (Tier 4), attracting up to **3 anchored pirate ships**, **buccaneer crew NPCs**, and **18th-century Nassau ladies**.

## Quick start

1. Start the authoritative survival server:
   ```bash
   cargo run --release -p popgun-survival -- \
     --config godot/addons/popgun/games/survival/server.toml \
     --bind 0.0.0.0:7777 \
     --world-save /tmp/popgun-survival.save
   ```
2. Open `res://addons/popgun/games/survival/sandbox.tscn` in Godot 4.5+ and press **F6** (or launch via `popgun-survival://127.0.0.1:7777`).

## Controls

| Input | Action |
|---|---|
| `W / A / S / D` | Move / Swim |
| Mouse | Look (yaw & pitch) |
| `Space` | Jump / Swim up |
| `Left Click` | Contextual: salvage chest / butcher carcass / chop wood & fell palm / mine stone (even with weapon drawn) / attack |
| `Right Click` | Place selected building piece / Eat Rations or Coconut |
| `E` | Salvage Shipwreck Chest / Butcher Hunted Carcass / Open Shipwright Bench |
| `F` | Eat Rations or Coconut (restores HP & Stamina) |
| `1–9` / Wheel | Select slot on dynamic collected-only belt |
| `I` / `Tab` | Toggle Castaway Satchel inventory (click any item to equip) |
| `C` | Toggle Shipwright & Crafting Guide (step-by-step hints + `have/need` recipes) |
| `Esc` | Menu (server address, pirate name, music, disconnect) |

## Layout

- `sandbox.tscn` / `sandbox.gd` — 1st-person Caribbean client (day/night sky + organic cumulus clouds, horizon ocean, nocturnal hurricane debris/waves, dynamic collected-only belt, separate Satchel `[I]` & Shipwright Crafting Guide `[C]`, Second Nassau HUD)
- `voxel_mesher.gd` — smooth 17×17 continuous heightfield terrain, sloped directional stream meshes, curved segmented palms, colonial carpentry props, and 3D DDA raycaster
- `nassau_materials.gd` — PBR terrain/granite/wood/thatch materials and storm/daylight-reactive ocean & directional stream shaders
- `nassau_actors.gd` — organic 3D fauna, hunted carcasses, island warriors, pirates, 18th-century ladies, held items, and anchored pirate ships
- `audio/` — calm acoustic 3-track soundtrack + procedural stream, gale, and gathering SFX
- `server.toml` — `popgun-survival --config` file (`rules = "survival"`, `tick_hz = 20`, `map = "new-nassau"`)
