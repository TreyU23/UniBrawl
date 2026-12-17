# Handoff: Metropolis (World 1)

Written 15 December 2026, 16:30. Work was stopped at the owner's request. Nothing is running: no agents,
no renders. Paths are relative to this folder (`UniBrawl/`) unless they start with `C:\`.

## Target

What the owner asked for, in order:

1. Refine the game's design, starting with a better concept for **Metropolis only**, made from Blender models
   with shading and textures. "No mistakes."
2. Write the scripts that put that concept in the game, and add them to the game so the owner can see it.
3. Show the finished renders.
4. Use agents to write the scripts into the code base while renders run.

Done means: the owner opens `UniBrawl.rbxlx` in Roblox Studio, presses Play, enters Metropolis, and sees a map
that recognisably matches the renders and plays properly. **That has not been reached yet.**

## Where the project stands

| Piece | State |
| --- | --- |
| Blender concept (scene, 32 textures, scripts) | Done. `verify_scene.py` passes on the saved `.blend` |
| Renders | 6 of 7 final. `hero_blue.png` is an **old version** (black crate tops, blank sign) |
| In-game map, `src/server/MetropolisBuilder.luau` | First version only. Has known bugs (below). The planned upgrade was not started |
| In-game lighting, `src/client/MetropolisMood.luau` | Written, reviewed by reading |
| Texture ids, `src/shared/MetropolisAssets.luau` | Written, all ids empty. **Nothing uses it yet** |
| Place file sync, `tools/patch_place.ps1` | Done, tested on copies of the project |
| `UniBrawl.rbxlx` | **Behind `src/`**: has the first map, not the lighting or the texture table |
| Git | Nothing committed. Branch `main`, one commit, remote `origin` on GitHub |

**No Luau written for this has ever been run**: not the map, the lighting, the new tests, or the old test suites
since the change. Everything was checked by reading, and the layout rules by the Blender build.

### Known bugs in `MetropolisBuilder.luau`

Worked out from the numbers in the code, not seen in Studio:

1. **Spire orb ring** (line 304): tilted about the spire's base instead of the orb, so it floats about 16 studs to
   the side of the orb.
2. **Food truck awning** (line 379): the tilt is applied before the offset, so it sits about 1.6 studs too low and
   1.5 too far out, detached from the truck. Put the rotation after the position.
3. **Market stall awnings** (line 455): same cause, shifted about 1.1 studs.
4. **Metro tunnel lights**: the strips at x = +-13.2 are inside the opaque black recess (x +-14), so they are hidden.
5. **TRAINING YARD sign** (line 236): lettered on the north face only. Players arriving from the south spawn see a
   blank sign. The Blender version is fixed.
6. **Corner towers**: windows on one of the two arena-facing walls only.

Less like the renders than it should be: windows are full-width bands, awnings are one colour, and the plaza
medallion is plain rings instead of the sunburst.

## Agents and their tasks

All three were subagents of this session and are finished or stopped. Each owned separate files.

| Agent | Task | Result |
| --- | --- | --- |
| Map builder | Audit `MetropolisBuilder.luau`, bring it closer to the renders, add texture support | **Not done.** Cut off by a network error, resumed, then stopped. It only read files and changed nothing |
| Lighting | `MetropolisMood.luau`, the hook in `Main.client.luau`, two tests in `client_smoke.luau` | Done |
| Textures and sync | `MetropolisAssets.luau`, tests, `patch_place.ps1`, `UPLOAD_TEXTURES.md` | Done |

### Brief for whoever picks up the map builder task

Edit only `src/server/MetropolisBuilder.luau`.

- Fix the six bugs above, then audit the rest: wrong rotations, faces in the same plane (they flicker), details
  buried in or floating off their parent, strict type errors, wrong property names.
- Improve the look using Parts alone, since no textures are uploaded: a real window grid (upper tiers too), striped
  awnings, sunburst medallion. Stay under about 6,000 Parts; turn off shadows and collision on small detail.
- Add the texture hook: `Assets.get(name)` returns `{ id, u, v }` (u and v are studs per tile) or nil when that
  texture is not uploaded. Where a facade texture exists, skip the built windows.
- Keep `Metropolis.build(parent, cx, cz)` and every number under "Fixed by the game".
- It must also run on the fake engine in `tests/mock/roblox.luau`, which supports only a small part of `CFrame`,
  `Color3` and `Random`. Read that file first.

## Next steps

1. **Finish the map builder** (brief above).
2. **Sync the place file.** Close it in Studio first:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools/patch_place.ps1
   ```

   Add `-Check` to list differences without writing.
3. **Open it in Studio and press Play.** This is the most important check, as nothing has run yet. Look for errors in
   Output, then check: walking up the plaza ramps, all 8 spawns, the exit portal, the 4 dummies, the sign text,
   flickering ground layers, frame rate, and that the lobby's lighting returns to normal on leaving Metropolis.
4. **Run the tests** if Lune gets installed: `lune run tests/run`, `tests/integration`, `tests/client_smoke`.
   Then update the test counts in `README.md` (14 unit tests and 2 client tests were added).
5. **Re-render the blue-hour aerial** (about 7 minutes), from `art/metropolis`:

   ```powershell
   & 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' -b metropolis.blend -P render_shots.py -- hero_blue --res 1600x900 --samples 80
   ```

6. **Update `art/metropolis/NOTES.md`** once the builder supports textures; it currently says it does not.

Needs the owner:

- **Uploading textures.** Only the owner can upload the 18 images to Roblox and paste in the ids. Steps are in
  `art/metropolis/UPLOAD_TEXTURES.md`. It has no effect until step 1 is done.
- **Permission** to download Rojo and Lune, to commit or push, and to control Studio on this PC. None of these has
  been given.

## Relevant information

### Fixed by the game (do not change)

From `src/shared/Worlds.luau` and `src/server/WorldService.luau`, relative to the world centre:

- Arena 320 x 320, invisible walls from +-160. Metropolis is centred at (1000, 0) in the place.
- Centre platform 40 x 40, top at y = 3.
- 8 spawns on a circle of radius 115.
- Cover centres between radius 28 and 80 (38 pieces, listed in `MetropolisLayout.luau`).
- Exit portal 9 x 12 x 1.5 at (0, 6, 154). Four dummies at x = -15, 0, 15, 30 and z = 40.
- No franchise names or logos (`DESIGN.md`, row 15). The map is a generic art-deco city.

### Main files

| File | What it is |
| --- | --- |
| `src/shared/MetropolisLayout.luau` | Cover and decor positions, overlap checks. Mirrors the Blender layout by hand |
| `src/server/MetropolisBuilder.luau` | Builds the map from Parts |
| `src/server/WorldService.luau` | Calls the builder for `metropolis`; still owns floor, walls, spawns, portal, dummies |
| `src/client/MetropolisMood.luau` | Lighting for the local player only. `ACTIVE_PRESET` = `"golden"` or `"blue"` |
| `tests/specs/metropolis.luau` | Layout and texture-id tests |
| `art/metropolis/build_metropolis.py` | Builds the Blender scene (with `mm_lib.py`, `mm_props.py`, `mm_mood.py`) |
| `art/metropolis/NOTES.md` | Design notes and how the concept maps to the game |
| `art/metropolis/renders/` | hero, hero_blue, street, training, park, layout, layout_markers |

### Things worth knowing

- **Tools on this PC:** Blender 5.3 and Roblox Studio are installed
  (`%LOCALAPPDATA%\Roblox\Versions\version-1c723b482cbb4ba4\RobloxStudioBeta.exe`). Rojo, Lune and luau-lsp were not
  found. No usable GPU for rendering: use Cycles on the CPU, usually 4 to 8 minutes per shot.
- **Coordinates:** 1 Blender unit = 1 stud. Roblox (x, y, z) is Blender (x, -z, y).
- **Two copies of the layout:** moving something in `build_metropolis.py` does not move it in
  `MetropolisLayout.luau`. Change both.
- **Blender:** a world fog volume blacks out the scene, and faces in the same plane render black. Both were hit and
  fixed. Do not rebuild `metropolis.blend` while a render is using it.
- **Lighting presets** are untested guesses to tune by eye in Studio. The sun is set higher than in the renders so
  the tower shadows do not cover the streets.
- **Safe to delete** in `art/metropolis/`: `previews/`, `*.log`, `metropolis.blend1`, `render_redo.ps1`. There is no
  ignore rule for them, so exclude them before committing.
