# Iron Advance

Turn-based run-and-gun squad game built in Godot 4.3: aim every shot, lob grenades, topple towers onto the Jackals.
Each soldier carries a deck through a 3-mission campaign. Mid-mission level-ups offer a pick of 1 of 3
(new card, stat boost or ability) and the Quartermaster sells cards, gear and services between missions.

## Play (auto-updating)
Download the launcher once from the [launcher release](../../releases/tag/launcher):
Windows `IronAdvance-Windows.zip`, macOS `IronAdvance-Mac.zip`, Linux `IronAdvance-Linux.zip`.

Every time it starts, the launcher:
1. reads `latest.json` from the newest release,
2. downloads that build's game pack (about 5 MB) if it is new and checks its SHA-256,
3. deletes every older build and any half-finished download,
4. starts the game. With no connection it plays the last build it downloaded.

Builds are stored in the launcher's user data folder (`%APPDATA%\Godot\app_userdata\Iron Advance Launcher\builds` on Windows,
`~/Library/Application Support/Godot/app_userdata/Iron Advance Launcher/builds` on macOS,
`~/.local/share/godot/app_userdata/Iron Advance Launcher/builds` on Linux). The build number shows on the title screen.

The launcher is unsigned: on Windows choose More info → Run anyway; on macOS right-click the app → Open the first time.

## How releases work
- Pushing to `main` with changes under `game/` runs **Release game build**: it exports `IronAdvance-1.0.<run>.pck`
  and a `latest.json` manifest and publishes them as release `v1.0.<run>`. Players get it on next launch.
- Changes under `launcher/` run **Release launcher**, which rebuilds the three launcher apps on the `launcher` release.
  The launcher is the Godot runtime plus a tiny updater, so it only needs replacing when Godot itself is upgraded.
  If a build needs a newer engine than the player's launcher, the launcher says so and links to the new one.

## Layout
- `game/` the Godot project. `scripts/battle.gd` is the simulation, `terrain.gd` the destructible grid,
  `world_view.gd` the world and in-world plates, `backdrop.gd` the animated parallax sky,
  `decor.gd` ground life (grass, set dressing, critters, cosmetic idle gunfire), `foreground.gd` close silhouettes and ambient particles, `hud.gd` the HUD, `shop.gd` the Quartermaster (sells cards, gear and items), `workshop.gd` the Workshop (polish, gunsmith, fuse, evolve, burn), `dossier.gd` the per-soldier Dossier (sheet, gear, deck), `services.gd` the card and squad services it shares with the shop, `hub_ui.gd` the HQ squad bar, action tiles and building tab strip,
  `run.gd` campaign state (decks, XP, perks, gear, scrip), `data.gd` all cards, perks, gear, enemies and missions.
  Missions are strings of level segments in `data.gd` (`SEGMENTS`): ridges, trenches and cliffs, multi-floor forts,
  collapsing bridges, piers, cranes, minefields, steel-grating catwalks and chain-link fences (bullets and grenades pass through both). `terrain.gd` builds them.
- `game/tools/gen_art.py`, `gen_sfx.py` regenerate every sprite and sound (Python 3 + Pillow; gen_art.py also needs NumPy).
- `game/tools/sf_api.py` asks the Sprite Fusion pixel art generator for new bodies, styled on our own frames (dev time only, needs `SPRITE_FUSION_API_KEY`; the key never goes in the repo or the game).
  `python3 game/tools/sf_api.py normals` (free) refreshes the character normal maps in `tools/sf_src/normals`; gen_art.py copies each one in only while it still matches its sheet, and `scripts/lights.gd` lights the battle with them.
  Results are committed raw under `game/tools/sf_src/<name>/` with a `manifest.json` of the prompts, and `gen_art.py` cleans them (hard alpha, one shared palette, our outline colour, feet on the bottom row) and builds the full sheet, so regenerating art needs no key. The Gate Trooper is the first one.
- `game/tools/test_runner.gd` scripted tests and an autoplayer (the scenarios and helpers live in `game/tools/tests/`, see its README):
  `godot --path game -- --iatest --scenario=flow --out=/tmp/shots` (title, start, aim, arc, topple, level, shop, picker, flow, bot, campaign, alive).
  `--scenario=levels` photographs every screen of each mission and walks a soldier through to list blocked spots;
  `--scenario=hazards` sets off each set piece and prints PASS/FAIL; `--scenario=dossier` checks the HQ Dossier (squad bar, card services with before/after previews, gear and sheet tabs); `--scenario=hub` checks the building split (QM shop only, Workshop services, Copy Item in the Armory, Patch Up at the Doc, tab strip and hotkeys, ready badges); `--scenario=field` checks the gate loadout line, the All Decks view, the read-only Dossier from the debrief, level-up and battle deck view, and the practice range putting the run back as it was, and kills counted per card; `--scenario=recruits` checks recruit offers never duplicate a living class, Drilled naming its card and the Barracks 2 training pick; `--scenario=picks` checks that supply drops ask who gets the card and the camp Field Upgrade lets each soldier pick the card; `--scenario=soldat` checks the Soldat borrowings (grating, fences, bodies, recoil, bonus pads, Jet Boots); `--scenario=soldat2` checks the second round (overkill pops, kill feed, fuse choice, grenade kits, thin air, roll, mid-air shots, Jet Jackals); `--scenario=soldat3` checks sidearms, dropped Jackal guns, weapon weight and mounted M2s; `--scenario=soldat4` checks ice, rubber tarps and live wires; `--scenario=soldat5` checks the objectives (steal the colors, the Rambo Bow, Marked Man, holding a relay); `--scenario=soldat6` checks soldier looks; `--scenario=keywords` checks the keyword bubbles beside hovered cards (definitions live in `Data.KEYWORDS`); `--scenario=bot --mission=N` autoplays mission N.
- `launcher/` the updater. Point it at another host with `--manifest=URL` or a `launcher.cfg` next to the executable
  (`[update]` / `manifest="..."`); `--offline` skips the check.
