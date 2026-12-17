# UniBrawl design notes

How the outline ("Roblox Slop.pdf") was turned into a game: what was ambiguous, what I decided,
which numbers are mine, and where each outline bullet lives.

## 1. Problems in the outline and how they were resolved

| # | Outline says | Problem | Decision |
| --- | --- | --- | --- |
| 1 | Pack odds: common pack 50/25/13/3.5/1.2/0/0, rare pack 15/25/30/8/3.5/1.2/0.3, legendary 0/0/0/45/20/7/3 | None add up to 100 (92.7, 83, 75) | Stored exactly as written and treated as **relative weights**. Real odds = weight / total. The shop shows the normalized %, which is exactly what the server rolls (tested). |
| 2 | "choose from 5 cards you get one and the others will show what you missed" | Needs server authority or it becomes a free reroll | Server rolls all 5 up front and stores them in the saved profile (`pending`). The client only sees face-down cards until it picks; then all 5 are revealed. Quitting mid-pack auto-resolves it with a random pick - no reroll. |
| 3 | "After opening 50 legendary packs pity gives a random transcendent" (90 rare packs -> celestial) | Pity vs a blind pick of 1-of-5 | Pity counts **packs**, per pack type. On the 50th/90th pack a hidden slot is forced to the target rarity; if you pick another slot the two cards are swapped, so triggered pity **always** lands in your hand. The counter resets when the card you receive is at or above the target rarity (natural or pity). Event packs have no pity. |
| 4 | Luck potions 2x / 1.5x / 1.2x; same stacks time, different ones don't stack | "Luck" was undefined | Luck multiplies the weights of epic-and-above, then everything is renormalized. Same tier: time stacks (cap 6 h). A different tier is refused while one is active. Time counts down only while online. |
| 5 | "Every character gets 5 attacks, a passive and an awakened form (G)" vs cooldown table listing only Q, E, R, F, G | What are the 5 attacks? | 5 attacks = **M1 + Q + E + R + F**. G = activate the awakened form (needs 100% ult). |
| 6 | Two awakening ideas: G-form and "awakening quest unlocks a new form (Luffy -> G5)" | Are they the same? | Both: every character can use G for a temporary *Awakened* state. Finishing its 5-step awakening quest line permanently upgrades it to the stronger *Final Form* (more damage/speed, shorter cooldowns, longer duration). |
| 7 | "Auto sell feature of a rarity or below or a character you don't have" | Selling characters you *don't* have makes no sense | Implemented as "rarity or below" **and** "duplicates" (a character you already own). One line in `InventoryLogic.shouldAutoSell` flips it if you meant otherwise. |
| 8 | "Weekends kill 5x coins" | Do assists count? | Kills only (500 per kill); assists stay 50. |
| 9 | Roster list | Irregular: some entries have a parody name on the next line, some don't; typos | Parody name used as display name where given; I wrote generic stand-ins (marked `standIn = true`) where not. Typos fixed only in the `realName` column. `Roster.luau` documents the parsing. |
| 10 | Starters: Luffy, Batman, Spiderman, Naruto, Ichigo | Their rarities weren't given | All five are Rare so the choice is fair. |
| 11 | Event locked character "can later be added to transcendent or bought with Robux" | | Locked characters are Transcendent. They are excluded from every pack until their event id is added to `Config.RetiredEventIds`; they can be bought with event tokens (once per event) or Robux. |
| 12 | "Special events where only characters from certain IPs can be used" | Could lock new players out | Enforced at world entry. **Waived** for a player who owns no eligible character so nobody is ever stuck. Turn off per event with `restrictRoster = false`. |
| 13 | Payment bounty "through coins or robux" | Undefined | A player pays coins (500 - 250,000) or buys a Robux tier to put a bounty on another player in the same server; whoever defeats the target collects the pot. Refunded as coins if the target leaves. Bounties are per-server (not saved). |
| 14 | "Skill rank" for worlds | Undefined | Lifetime skill points (kills +10, assists +4); they never decrease, so a reached rank is never lost. Rank N unlocks world N. |
| 15 | IP names | Real franchise names in a Robux-monetized game are a takedown risk | `Config.UseRealNames = false` (your choice: parody + generic). World names are generic too ("Blocky World", "Molten Planet", "Navy Harbor"). |

## 2. Roblox policy items to double check

* **Paid random items:** odds are shown; Robux packs/potions are blocked when
  `PolicyService:GetPolicyInfoForPlayerAsync(player).ArePaidRandomItemsRestricted` is true (or the
  lookup fails - the safe default).
* **Trading Robux items:** a character bought with Robux (`rb = true`) can only be traded when
  `IsPaidItemTradingAllowed` is true for both players.
* **Names/IP:** real names are not shipped by default (above).
* **ProcessReceipt:** exactly one handler, idempotent by `PurchaseId`, answers `PurchaseGranted`
  only after the save succeeded.

## 3. Defaults I chose (the outline did not say)

Change these in the file named in brackets.

| Default | Value | File |
| --- | --- | --- |
| Rarity of every character | See the table; 28 common, 29 rare, 27 epic, 18 legendary, 8 mythic, 4 celestial, 6 transcendent (2 event-locked) | `Roster.luau` |
| Sell-back values | 50 / 150 / 400 / 1,200 / 4,000 / 12,000 / 30,000 (+25% with a skin) | `Config.Coins.SellValues` |
| Why those values | Even with the best potion (2x) the expected sell value of a pack stays under its price (tested), so auto-sell can never print coins | tests/specs/packs |
| Starting slots / per purchase / cap | 30 / +5 / 200 total; price 20,000 + 10,000 per previous purchase | `Config.Inventory` |
| Skin chance | 6% per pulled character; 3 cosmetic editions each | `Config.Cards`, `Roster.luau` |
| Level / XP | max 20 (outline), awakening from level 5 (outline); xp 100 + 60 per level; kill 25, assist 10 | `Config`, `Economy` |
| Rank thresholds | 0 / 250 / 800 / 2,000 / 4,500 / 9,000 / 16,000 skill points | `Worlds.luau` |
| World drops | W1 common/10 kills, W2 common/6, W3 rare/12, W4 rare/8, W5 rare/5, W6 legendary/25, W7 legendary/15 | `Worlds.luau` |
| Potion prices / duration | 1.5k / 4k / 9k coins; 10 minutes each | `Luck.luau`, `Config.Luck` |
| Robux placeholders | prices are labels only; ids are 0 (disabled) | `Config.Products` |
| Time zone | UTC for day/week resets and weekday/weekend bonuses | `Economy.luau` |
| Daily / weekly quests | 9 daily + 9 weekly pool; 4 daily / 5 weekly picked per UTC day/week (outline counts) | `Quests.luau` |
| Awakening quest line | 5 steps: 25 kills, 3 ultimates, 10k damage, 15 kills in World 3+, 25 assists; reward 25,000 coins + 500 xp + 1.5x potion | `Quests.luau` |
| Combat | health 150 base (+6% per rarity step, +1.5% per level), damage +8% per rarity step, +2% per level; assist window 15 s, min 15 damage; same-victim reward cooldown 30 s (anti-farm) | `Config.Combat`, `Stats.luau` |
| Awakened form | 20 s: +25% damage, +10% speed, -20% cooldowns. Final Form: 30 s, +45%, +15%, -35% | `Stats.luau` |
| Trade limits | 20 characters per side, 3 s confirm countdown, 5 min timeout | `Config.Trade` |

## 4. Honest scope notes

* ~120 characters x 5 hand-made attacks, models and animations cannot be generated from code.
  Every character uses one of **7 data-driven kits** (swordsman, brawler, mage, gunner,
  speedster, tank, assassin) built from 7 archetypes (strike, projectile, dash, burst, blast,
  beam, buff) and is flavoured by element, rarity and level. `Abilities.Overrides` lets you give a
  character its own five attacks without touching engine code.
* Avatars are the player's own Roblox avatar plus a nameplate and aura (rarity/element/skin tint).
* World 1 (Metropolis) is a designed map built by `MetropolisBuilder` from the concept in
  `art/metropolis/` (art-deco city: plaza + spire, avenues, four themed quarters with 38 cover pieces,
  four gateways, skyline). It keeps every number the game depends on (320x320 arena, 40x40x3 centre
  platform, spawn ring r=115, cover in r=28..80, exit portal at z=+154, dummies at z=+40); see
  `tests/specs/metropolis.luau`. Worlds 2-7 are still plain generated arenas (distinct colours,
  obstacles, spawn ring, exit portal).
* Training dummies exist only in Metropolis for testing; they give no coins, ult or quest
  progress (in Studio they do charge the ult so a solo developer can test G).
* Bounties are per server and unsaved.

## 5. Outline coverage

| Outline item | Where |
| --- | --- |
| Pull characters, use them in a battleground | `PackService`, `CharacterService`, `CombatService` |
| Trade characters | `TradeService` + `TradeLogic` |
| Buy packs with coins or Robux | `PackService.buyWithCoins`, `ShopService` (DevProducts) |
| Quests for coins; weekly, daily, event | `Quests.luau`, `QuestService`, Quests window |
| 5 attacks, passive, awakened form at 100% ult via G | `Abilities`, `Stats`, `CombatService` |
| Starter pick: Luffy, Batman, Spiderman, Naruto, Ichigo | `Starter.luau`, `ChooseStarter` |
| Choose 1 of 5 cards, others show what you missed | `PackReveal.luau`, `PackService.choose` |
| Every kill gives coins (100); assist 50 | `CombatService.rewardKill/rewardAssist` |
| AFK for coins + upgrades (5/10/15/20 per minute; 5,000/15,000/30,000) | `TickService`, `ShopService.buyAfkUpgrade` |
| Coins buy AFK upgrades or packs | Upgrades / Packs windows |
| Payment bounty (coins or Robux) | `BountyService`, Players window |
| Worlds with rank requirements, better packs higher up | `Worlds.luau`, `WorldService`, `CombatService` world drops |
| Characters with or without skins | `Roster.Skins`, `Config.Cards.SkinChance` |
| Special IP-restricted events | `Events.restrictRoster`, `EventService.canEnterWorlds` |
| Awakening quests (start at level 5, max level 20) | `Quests.AwakeningSteps`, inventory panel |
| Limited slots, pay more with coins or Robux | `InventoryLogic`, `ShopService.buySlots`, `slots_plus` |
| Dupes take slots, can be sold back | `InventoryLogic.sell`, `SellDuplicates` |
| Auto rip with auto sell | `PackService.setAutoRip`, Upgrades window |
| Rarities and percentages; common/rare/legendary packs | `Rarity`, `Packs`, `PackLogic` |
| Pity 50 legendary -> transcendent, 90 rare -> celestial | `PackLogic`, tested by simulation |
| Refund more by rarity; pack values 500/2,000/10,000 | `Config.Coins`, `Packs` |
| Transcendent guarantee, 50,000 coins, one time | `PackService.buyTranscendentSelect/chooseTranscendent` |
| Main lobby safe zone | `WorldService`, `CombatService` (no damage in the lobby) |
| Weekdays 1.5x AFK, weekends 5x kill coins | `Economy.luau` |
| Events: Big Three, Super Hero, prizes, locked character, event currency | `Events.luau`, `EventService`, Event window |
| Luck potions (2x/1.5x/1.2x), stacking, sources | `Luck.luau`, `ShopService`, quest/event rewards, Robux |
| Cooldowns Q 7, E 10, R 13, F 18, G = 100% ult | `Config.Combat.Cooldowns`, `CombatService` |
| 7 worlds | `Worlds.List` |
| 26 IPs / ~120 characters | `Roster.luau` |
