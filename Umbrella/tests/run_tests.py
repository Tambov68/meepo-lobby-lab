"""Replay the offline test suites against one LobbyTests.lua file."""
import argparse
import subprocess
import sys
from pathlib import Path


def main():
    root = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("script", nargs="?", type=Path, default=root.parent / "LobbyTests.lua")
    args = parser.parse_args()
    script = args.script.resolve(strict=True)
    if not script.is_file():
        parser.error("Expected a Lua file")
    try:
        from lupa.lua54 import LuaRuntime
    except ImportError:
        parser.error("Lua 5.4 runtime missing. Run python -m pip install lupa==2.9")
    print(LuaRuntime().lua_implementation, script.name, flush=True)
    failures = []
    for name in ("test_bots.py", "test_gear.py", "test_kit.py", "test_rounds.py",
                 "test_dodge.py", "test_trace.py", "test_cancel.py"):
        print(f"\n--- {name} ---", flush=True)
        result = subprocess.run([sys.executable, "-B", str(root / name), str(script)])
        if result.returncode:
            failures.append(name)
    if failures:
        print("Failed suites:", ", ".join(failures), file=sys.stderr)
        return 1
    print("All suites passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
