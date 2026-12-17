# UniBrawl - gacha battleground for Roblox

A complete Roblox game built from your outline: pull characters from card packs, then fight
with them in rank-gated battleground worlds. Everything is code - there are no assets to
import. The map, UI, characters and effects are generated at runtime.

**Open `UniBrawl.rbxlx` in Roblox Studio and press Play.** That's the quick start. The place file
is currently behind `src/` (it has the first Metropolis map but not the newer lighting or texture
table), so sync it first. See "Status" below and section 3.

## Status (as of 17 Dec 2026)

- The game is built from code and tested offline (section 5). **It has not been playtested in Roblox Studio.**
- **Metropolis (World 1)** is the work in progress. The map is a first version built from Parts, the
  lighting and texture table are not yet in the place file, and no textures are uploaded. The Luau for
  Metropolis has never been run. Known bugs and next steps are in `handoff.md`.
- `UniBrawl.rbxlx` must be synced from `src/` with `tools/patch_place.ps1` before testing Metropolis.
- Git: one commit on `main`. The Metropolis files, `art/`, `tools/` and `handoff.md` are not committed yet.

## 1. Quick start

1. Install Roblox Studio and sign in.
2. `File > Open from File...` and choose `UniBrawl.rbxlx`.
3. Press **Play** (or `Test > Clients and Servers > Start` with 2 players to try trading, bounties and fights).
4. Pick a starter, open the **Worlds** menu, enter **Metropolis**, and fight a training dummy
   (or the second player). The lobby is a safe zone: combat only works in worlds.

AFK note: stand on the green pad in the lobby to earn coins. Roblox itself disconnects clients
that are idle for about 20 minutes, so an AFK session cannot run longer than that (no bypass
is built in).

Saving: DataStores only work in a **published** place with
`Game Settings > Security > Enable Studio Access to API Services` switched on. Until then
Studio gives you a temporary profile (a warning appears in the Output window and nothing is
saved). In a live game a failed load kicks the player instead of risking their data.

### Controls

| Input | Action |
| --- | --- |
| Left mouse (hold) | M1 basic attack |
| Q / E / R / F | Abilities (cooldowns 7 / 10 / 13 / 18 s, as in the outline) |
| G | Awakened form (needs the ultimate meter at 100%) |
| On-screen boxes | Tap an ability box (mobile) |
| Left menu | Packs, Inventory, Quests, Upgrades, Worlds, Event, Players |

## 2. Before you publish (checklist)

1. **Character names.** `Config.UseRealNames = false` ships the parody names from your outline
   plus generic stand-ins I wrote where the outline had none. The real franchise names are kept
   in the data (`realName`) for private testing. Selling packs for Robux under trademarked
   names risks a takedown - see `DESIGN.md` section 2.
2. **Developer Products.** Create them in Creator Hub and paste the ids into `Config.Products`
   in `src/shared/Config.luau`. An id of `0` means "not configured": the Robux button is hidden
   and the server refuses it. The Robux prices in that file are only labels; the real price is
   what you set on the product.
3. **Review the defaults** listed in `DESIGN.md` section 3 (rarity of each character, sell values,
   slot counts, rank thresholds, world drop rates, potion prices...). The outline did not
   specify them, so they are my choices, all in `Config.luau` / `Roster.luau` / `Worlds.luau`.
4. **Roblox rules for paid random items.** Odds are displayed in the shop and are exactly what
   the server rolls. Robux packs/potions are blocked for accounts where
   `PolicyService.ArePaidRandomItemsRestricted` is true, and Robux-bought characters are only
   tradeable when `IsPaidItemTradingAllowed` is true for both players. Re-check Roblox's current
   policy docs before launch.
5. **Real art/audio.** Characters currently use the player's avatar with a nameplate and coloured
   aura; attacks use generated neon shapes. Hook models, animations and sounds into
   `CharacterService.apply` and `CombatService` when you have assets.
6. **Playtest with 2+ players** on a Studio server. Combat feel, UI layout on phones and balance
   have not been playtested (see section 5).

## 3. Project layout

```
default.project.json          Rojo project (optional - the .rbxlx is already built)
UniBrawl.rbxlx                the place file (behind src/ now; sync with tools/patch_place.ps1)
src/shared   (ReplicatedStorage.Shared)   pure game rules + data, used by client and server
    Config, Roster (120 characters), Packs/PackLogic (odds, pick-1-of-5, pity), Economy,
    Quests, Events, Worlds, Luck, Stats, Abilities, InventoryLogic, TradeLogic, Profile,
    Snapshot, Net, Util, Types
src/server   (ServerScriptService.Server) authoritative services
    Main.server (bootstrap), DataService (session-locked saves), PlayerState, Router
    (every client request), PackService, ShopService (coins + Robux receipts),
    TradeService, BountyService, QuestService, EventService, CharacterService,
    CombatService, WorldService (builds the lobby + 7 worlds), TickService (AFK, potions)
src/client   (StarterPlayerScripts.Client) UI built from code
    Main.client, Hud, Windows, panels_*.luau, PackReveal, TradeUI, Starter, Combat (input)
src/character (StarterCharacterScripts) an intentionally empty "Health" script, which switches
    off Roblox's default health regeneration so only the Regeneration passive heals
tests/       offline tests (see below)
art/metropolis/   Blender concept for World 1 (scripts, textures, .blend, renders) - see NOTES.md there
tools/patch_place.ps1   syncs every script in src/ into UniBrawl.rbxlx when Rojo is not installed
```

World 1 (Metropolis) is built by `src/server/MetropolisBuilder.luau` using the layout data in
`src/shared/MetropolisLayout.luau`; its lighting is `src/client/MetropolisMood.luau` and its texture ids go in
`src/shared/MetropolisAssets.luau` (see `art/metropolis/UPLOAD_TEXTURES.md`).

After changing anything in `src/`, rebuild the place with Rojo, or close it in Studio and run
`powershell -ExecutionPolicy Bypass -File tools/patch_place.ps1` (add `-Check` to only list differences).

Rules live in the pure `shared` modules so they can be unit tested without Roblox. The server
is authoritative for everything that matters: rolls, prices, cooldowns, hit detection, damage,
kill/assist credit, trades and purchases. The client only sends "I pressed this" requests,
which the server validates and rate-limits.

## 4. Configuration cheat sheet

| What | Where |
| --- | --- |
| Active event, retired events | `Config.ActiveEventId`, `Config.RetiredEventIds` |
| Add a new event ("every update gets a new event") | `src/shared/Events.luau` + `Packs.luau` prize pack |
| Prices, coin rewards, AFK tiers, slots, potion durations | `src/shared/Config.luau` |
| Characters, rarities, display names | `src/shared/Roster.luau` |
| Pack odds, pity thresholds | `src/shared/Packs.luau` |
| Worlds, rank thresholds, drop rates | `src/shared/Worlds.luau` |
| Attacks and kits | `src/shared/Abilities.luau` (add per-character `Overrides`) |
| Quests | `src/shared/Quests.luau` |
| Luck potions | `src/shared/Luck.luau` |

To change the roster safely, run the tests - they check that every character has a valid
rarity, kit, element and IP, that event-locked characters never leak into packs, and that
pack odds/economy cannot be farmed.

## 5. Testing and what is (not) verified

I could not run Roblox Studio in the environment this was built in, so the project was checked
like this:

* **Type check** - every file is `--!strict`. `luau-lsp analyze` against Roblox's API definitions
  (catches wrong API names/signatures) was run on the non-Metropolis code. The Metropolis files have
  not been analysed yet.
* **Unit tests (93)** - odds, luck, pick-1-of-5, pity guarantees (20,000-pack simulation),
  economy anti-arbitrage, weekday/weekend maths, quests, awakening, inventory, trading, profile
  repair, Metropolis layout. 14 of these (`tests/specs/metropolis.luau`) have not been run yet.
  `lune run tests/run`
* **Integration tests (51)** - the real `Main.server.luau` and all services run against a fake
  Roblox engine (`tests/mock/roblox.luau`): joining, saving/locking, starter, packs and pity,
  Robux receipts (idempotency, failed saves), auto-rip, trading with countdown, bounties,
  kills/assists/anti-farm, abilities for all 7 kits, awakening, events, rate limiting, autosave,
  shutdown saves. `lune run tests/integration`
* **Client smoke test (20 cases)** - the real `Main.client.luau` and every UI module boot against the
  same fake engine, wired to the real server: starter picker, every window with a rich profile,
  clicking through inventory/shop/quests/upgrades, the pick-1-of-5 reveal, pack recovery,
  trade payloads, ability keys, HUD ticks. Fails on any Lua error or UI warning.
  `lune run tests/client_smoke`. Two of the 20 cases (Metropolis lighting) have not been run yet.
* **Mutation check** - `python tests/mutation_check.py <path-to-lune>` deliberately breaks 21
  rules (server and client) in a temp copy and confirms the tests fail. All 21 were caught in the
  last run. Lune was not available for the Metropolis work, so this has not been re-run, and none
  of the 21 mutations cover Metropolis code.
* **Place file check** - `lune run tests/inspect_place` loads `UniBrawl.rbxlx` and lists its
  scripts.

Not verified (needs a real playtest): what anything actually LOOKS like (UI layout, colours,
effects), combat feel and balance, physics (dashes), replication timing, real
DataStore/Marketplace behaviour, mobile UX. The fake engine only checks that the code runs and
behaves; it cannot tell you the game is fun or that a button is where you want it.

To re-run the checks you need Rojo, luau-lsp and Lune (all free GitHub releases):

```powershell
rojo build default.project.json -o UniBrawl.rbxlx
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json src
lune run tests/run
lune run tests/integration
lune run tests/client_smoke
```

(`globalTypes.d.luau` is luau-lsp's Roblox API definition file. It is not in this repo, so get it
from the luau-lsp project. `sourcemap.json` is generated by the Rojo command and is not committed.)

Metropolis has never been run in Studio or under Lune. Its known issues and next steps are in
`handoff.md`.
