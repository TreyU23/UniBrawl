"""Mutation sanity check: deliberately breaks the code in a temp copy and confirms the test
suites notice. Run:  python tests/mutation_check.py <path-to-lune.exe>
This proves the tests are able to fail (a suite that never fails proves nothing)."""
import os
import shutil
import subprocess
import sys
import tempfile

LUNE = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MUTATIONS = [
    ("pity off by one", "src/shared/PackLogic.luau", "return pityCount >= pity.threshold - 1", "return pityCount >= pity.threshold", "unit"),
    ("weekend multiplier removed", "src/shared/Economy.luau", "return base * Config.Coins.WeekendKillMultiplier", "return base", "unit"),
    ("odds not normalized", "src/shared/Rarity.luau", "out[id] = w / total * 100", "out[id] = w", "unit"),
    ("trade skips validation", "src/shared/TradeLogic.luau", "local ok, err = TradeLogic.validate(trade, profA, profB, policy)\n\tif not ok then\n\t\treturn nil, err\n\tend", "", "unit"),
    ("sell ignores equipped", "src/shared/InventoryLogic.luau", 'if p.equippedUid == uid then\n\t\treturn false, "Unequip that character first."\n\tend', "", "unit"),
    ("receipts not idempotent", "src/server/ShopService.luau", "if hasReceipt(profile, purchaseId) then", "if false then", "integration"),
    ("session lock ignored", "src/server/DataService.luau", "if lock.jobId ~= game.JobId and fresh then", "if false then", "integration"),
    ("repeat-kill farming allowed", "src/server/CombatService.luau", "if last ~= nil and now - last < Config.Combat.SameVictimRewardCooldown then", "if false then", "integration"),
    ("safe zone ignored", "src/server/CombatService.luau", "if WorldService.isSafe(root.Position) then\n\t\tif Guard.allow(player, \"safenotice\"", "if false then\n\t\tif Guard.allow(player, \"safenotice\"", "integration"),
    ("pending pack not persisted-resolved on leave", "src/server/PackService.luau", "PackService.resolvePending(player, false)", "", "integration"),
    ("rate limit disabled", "src/server/Router.luau", 'if not Guard.allow(player, "req:" .. action, limit.rate, limit.burst) then', "if false then", "integration"),
    ("server trusts client cooldowns", "src/server/CombatService.luau", "if (s.cooldowns[slotName] or 0) > now then", "if false then", "integration"),
    ("trade not cancelled on leave", "src/server/TradeService.luau", "closeSession(session, \"cancelled\", player.DisplayName .. \" left the game.\")", "", "integration"),
    ("assist coins removed", "src/server/CombatService.luau", "PlayerState.addCoins(assister, coins)", "", "integration"),
    ("starter overlay never shown", "src/client/Starter.luau", "if flags.starterClaimed == false and not o.Visible then", "if false then", "client"),
    ("pack reveal hides on transient errors", "src/client/PackReveal.luau", "if not TRANSIENT[reply.err or \"\"] then", "if true then", "client"),
    ("windows rebuild on every push", "src/client/Windows.luau", "if not relevant then\n\t\t\treturn\n\t\tend", "", "client"),
    ("stranded pack never recovered", "src/client/Main.client.luau", "if not PackReveal.isVisible() and localPlayer:GetAttribute(\"AutoRip\") ~= true then", "if false then", "client"),
    ("ability input ignores open windows", "src/client/Combat.luau", "if isBlocked() then\n\t\treturn\n\tend", "", "client"),
    ("Robux event character not flagged", "src/server/ShopService.luau", "profile.events.lockedBought[ev.id] = true\n\t\t\tPlayerState.mark(player, \"events\")", "PlayerState.mark(player, \"events\")", "integration"),
    ("portal/AFK pad overlap", "src/shared/Worlds.luau", "x = -68,\n\tz = -68,", "x = 56,\n\tz = 70,", "unit"),
]


def run(workdir, which):
    target = {"unit": "tests/run", "integration": "tests/integration", "client": "tests/client_smoke"}[which]
    proc = subprocess.run([LUNE, "run", target], cwd=workdir, capture_output=True, text=True, timeout=600)
    return proc.returncode, proc.stdout + proc.stderr


def main():
    survived = []
    for name, path, old, new, which in MUTATIONS:
        tmp = tempfile.mkdtemp(prefix="mut_")
        try:
            shutil.copytree(os.path.join(ROOT, "src"), os.path.join(tmp, "src"))
            shutil.copytree(os.path.join(ROOT, "tests"), os.path.join(tmp, "tests"), ignore=shutil.ignore_patterns("__pycache__", "*.py"))
            target = os.path.join(tmp, path)
            text = open(target, encoding="utf-8").read()
            if old not in text:
                print(f"?? {name}: pattern not found in {path}")
                survived.append(name + " (pattern missing)")
                continue
            open(target, "w", encoding="utf-8").write(text.replace(old, new, 1))
            code, out = run(tmp, which)
            killed = code != 0
            print(("CAUGHT   " if killed else "SURVIVED ") + name + f"  [{which}]")
            if not killed:
                survived.append(name)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    print()
    if survived:
        print("Mutations NOT caught by the tests:", survived)
        sys.exit(1)
    print("All mutations were caught.")


main()
