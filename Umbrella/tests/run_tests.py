"""Exercise the lobby script and Dota bot shop offline on Lua 5.4."""
import argparse
import subprocess
import sys
from pathlib import Path


def main():
    root = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("script", nargs="?", type=Path, default=root.parent / "LobbyTests.lua")
    parser.add_argument("--shop", type=Path, help="Override the bot shop file for this run")
    args = parser.parse_args()
    script = args.script.resolve(strict=True)
    if not script.is_file():
        parser.error("Expected a Lua file")
    shop = args.shop or script.parent / "bots" / "meepo_test_shop.lua"
    if not args.shop and not shop.is_file():
        shop = root.parent / "bots" / "meepo_test_shop.lua"
    if not shop.is_file():
        parser.error("Missing meepo_test_shop.lua. Specify its path with --shop")
    try:
        from lupa.lua54 import LuaRuntime
    except ImportError:
        parser.error("Lua 5.4 runtime missing. Run python -m pip install lupa==2.9")
    print(LuaRuntime().lua_implementation, script, shop.resolve(), sep="\n", flush=True)
    failures = []
    for name in ("test_bots.py", "test_gear.py", "test_shop.py", "test_kit.py", "test_rounds.py",
                 "test_dodge.py", "test_trace.py", "test_cancel.py"):
        print(f"\n--- {name} ---", flush=True)
        command = [sys.executable, "-B", str(root / name), str(script)]
        if name == "test_shop.py":
            command.append(str(shop.resolve()))
        result = subprocess.run(command)
        if result.returncode:
            failures.append(name)
    if failures:
        print("Failed suites:", ", ".join(failures), file=sys.stderr)
        return 1
    print("All suites passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
