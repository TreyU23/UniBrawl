# Metropolis (World 1) - concept notes

Blender concept for the first world, built to the game's real numbers, plus the in-game version.
Generic art-deco hero city (no franchise branding - see DESIGN.md row 15): plaza + "Aegis Spire",
avenues, four themed quarters, four gateways, skyline.

## Files

| File | What |
| --- | --- |
| `gen_textures.py` | Generates every image texture (numpy, seeded) into `textures/` (32 PNGs, all <= 1024x1024) |
| `build_metropolis.py` (+ `mm_lib.py`, `mm_props.py`, `mm_mood.py`) | Builds the whole scene and saves `metropolis.blend` |
| `render_shots.py` | Renders one named shot (`hero`, `street`, `training`, `park`, `layout`, `layout_markers`, `*_blue`) |
| `render_all.ps1` / `preview_all.ps1` | Full-quality batch / quick low-res previews |
| `metropolis.blend` | The scene (relative texture paths; default mood = golden hour) |
| `renders/` | Final images |

Rebuild everything: `powershell -ExecutionPolicy Bypass -File render_all.ps1` (Blender 5.3, CPU Cycles,
roughly 8-15 min per 1080p shot on a 4-core laptop; there is no GPU rendering on this machine).

## Coordinates

1 Blender unit = 1 stud. Roblox `(x, y_up, z)` -> Blender `(x, -z, y_up)`.
On the top-down renders Roblox +X is right and Roblox +Z (the exit portal side) is DOWN the image.
glTF (Y-up) maps straight back to Roblox. The world centre is the origin here; in the game
`Worlds.center(1)` = (1000, 0).

## How it maps onto the game

All of these are asserted in `build_metropolis.py` / `tests/specs/metropolis.luau` and were checked on
`renders/layout_markers.png` (spawn pads, portal and dummy spots drawn in contrasting emissive colours).

| Game fact (`Worlds.luau` / `WorldService.luau`) | In the concept |
| --- | --- |
| Arena 320 x 320, invisible walls from +-160 | Perimeter towers fill `140.8..160` on all four sides (6 facade bays deep), so they end exactly at the wall |
| Centre platform 40 x 40 x 3 | Marble plaza deck, same size/height; 4 ramps (12 wide, ~12 deg), low parapets, sunburst medallion; Aegis Spire occupies only 7 x 7 |
| 8 spawns on radius 115 | Glowing spawn pads on the same ring; spawn zones (16 x 16) kept clear of everything |
| Cover in radius 28..80 | 38 cover pieces, centres all inside the band (asserted); replaces 22 random blocks. Sizes 2..30 studs, heights 3..20 |
| Exit portal 9 x 12 x 1.5 at z = +154 | South gate "Lobby Station": frame on the plane z=154 (gate starts at 140.8 + 13.2) |
| 4 training dummies at x = -15,0,15,30 / z = +40 | Rubber training pad (64 x 16) with target rings, dummies match `buildDummy` proportions, area kept open (reserved zone) |
| Lobby / AFK / other worlds | Untouched |

Deviations / additions (all optional, easy to drop): plaza parapets (1.2 high, gold capped), ramp
cheek-less planks, 0.35-high curbs, training-yard sign gantry, 38 vs 22 cover pieces.

## Design

* **Mood:** golden-hour afternoon (default) and a blue-hour version with lit windows / lamps.
* **Palette:** slate city (`#5F6B7A` world colour from `Worlds.luau`), warm limestone, brushed gold trim,
  hero cyan (`#35D0FF`) for spawn pads, spire orb and the Lobby Station portal.
* **Layout:** two avenues cross at the plaza. Four quarters, each a different fighting space:
  NE *Hero Park* (lawn, fountain, hedges), NW *Construction Site* (containers, scaffold, crane),
  SE *Night Market* (stalls, food truck, umbrellas), SW *Aftermath Car Park* (wrecks, burning barrels).
  Gateways: S *Lobby Station* (portal), N *Heroes Gate* (arch + medallion), E/W *Metro* tunnels.
* **Textures (real image files):** asphalt, sidewalk, concrete, grass, foliage, wood, hazard stripes,
  3 awnings, 3 containers, brushed steel/gold, roof gravel, 3 facade sets (colour + emission + glass
  mask each: limestone, glass curtain wall, brick), plaza medallion (+ emission), spawn ring,
  training pad, portal glow, sign panel, road-paint wear mask.
* **Shading:** Principled BSDF everywhere; facades use the glass mask to drive roughness/metallic and
  the emission map for lit windows (a mood multiplier switches them on at blue hour); per-object
  tint via object colour so a few materials give many different buildings.

## Roblox portability notes

* Facade UVs are world-scaled: one texture tile = 8 bays x 8 floors = 25.6 x 32 studs, windows are
  textures not geometry, and every wall begins on a bay boundary (building widths are multiples of 3.2).
* Repeated props are linked duplicates (shared mesh). Measured scene total: 175k triangles (skyline 64k,
  decor 48k - mostly trees/lamps, cover 13k, gates 13k, perimeter 10k, plaza 8k, hidden debug markers 8k).
  Check Roblox's current per-MeshPart triangle limit before uploading, and merge or decimate
  accordingly (every prop is individually small).
* GLB/FBX export from Blender does not carry procedural nodes; textures here are real PNGs, so an
  export keeps base colour. Emission / mask maps need re-wiring (or baking) in Roblox as
  `ColorMap`/`EmissiveMaskContent`-style channels or neon parts.

## In the game right now

`src/server/MetropolisBuilder.luau` (+ `src/shared/MetropolisLayout.luau`) rebuilds this concept **from
Parts at runtime**: same layout, palette, gateways, cover, decor, spawn pads, training pad, signs
(SurfaceGuis) and lights. Facades are built as a real window grid (a dark pane, a sill strip per floor and
a pilaster per bay, on every tier and on both arena-facing walls of the corner towers), awnings are
striped, the plaza medallion has a sunburst, the metro tunnels are hollow with visible light strips.
**Textures are optional:** paste the uploaded image ids into `src/shared/MetropolisAssets.luau`
(steps in `UPLOAD_TEXTURES.md`) and the builder puts them on the ground, building fronts (the built
windows are then skipped), containers, crates, awnings, medallion, spawn pads and training pad. Anything
not uploaded keeps the Part-built look. Medallion and spawn-ring art sit on an invisible square: this
relies on a Texture still drawing on a fully transparent Part, which has **not been checked in Studio**.
The finished map reports its size in the `PartCount` attribute of the `Metropolis` folder.
`WorldService` calls it for world `metropolis` only; the floor, walls, spawns, exit portal and dummies are
still `WorldService`'s. The golden-hour look comes from `src/client/MetropolisMood.luau`: it changes `Lighting` locally, only while
that player is inside Metropolis, and restores the previous values on leaving, so the lobby and other
worlds keep theirs. Set `ACTIVE_PRESET` in that file to `"blue"` for the dusk version.

Syncing the place file: `rojo build default.project.json -o UniBrawl.rbxlx`, or without Rojo
`powershell -File tools/patch_place.ps1` (already run once for this change).

**Not verified:** `rojo`, `luau-lsp` and `lune` were not found on this machine, so the new spec
(`tests/specs/metropolis.luau`) and the integration tests were never executed, and the map has not been
opened in Roblox Studio yet; the layout rules were validated in the Blender build instead. Run `lune run tests/run`,
`tests/integration` and `tests/client_smoke` and playtest before relying on it.
