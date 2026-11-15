#!/usr/bin/env python3
# Kopierad från Misoki: scripts/gen_pbxproj.py @ 2c4107c7
"""
gen_pbxproj.py — regenerate an app's Xcode project via XcodeGen.

Enligt AGENTS.md: den genererade `Tona/Tona.xcodeproj/project.pbxproj`
skrivs över från `Tona/project.yml`. Redigera aldrig pbxproj-filen för hand.

Användning:
    python3 scripts/gen_pbxproj.py --app Tona
    # eller för alla appar (i Tona-repot bara Tona):
    python3 scripts/gen_pbxproj.py --all

Förutsätter att `xcodegen` finns på PATH:
    brew install xcodegen
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[1]


def find_all_app_specs() -> list[Path]:
    """Leta upp alla `<App>/project.yml` direkt under repo-roten."""
    return sorted(
        p for p in REPO_ROOT.iterdir()
        if p.is_dir() and (p / "project.yml").is_file() and not p.name.startswith(".")
    )


def ensure_xcodegen() -> None:
    if shutil.which("xcodegen") is None:
        sys.exit(
            "error: 'xcodegen' finns inte på PATH.\n"
            "       Installera med: brew install xcodegen\n"
            "       Se AGENTS.md (pbxproj genereras, editeras aldrig)"
        )


def generate(app_dir: Path) -> None:
    spec = app_dir / "project.yml"
    if not spec.is_file():
        sys.exit(f"error: {spec} saknas")

    # Generate the .xcodeproj INSIDE the app directory so every relative
    # path in the spec resolves correctly against SRCROOT. Putting the
    # project at the repo root while the spec lives one level down causes
    # XcodeGen to drop the leading folder from paths like
    # CODE_SIGN_ENTITLEMENTS and .xcdatamodeld bundles.
    print(f"▶ xcodegen generate --spec {spec.relative_to(REPO_ROOT)} --project {app_dir.relative_to(REPO_ROOT)}")
    subprocess.run(
        ["xcodegen", "generate", "--spec", str(spec), "--project", str(app_dir)],
        check=True,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Xcode projects via XcodeGen")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--app", help="Appens mappnamn (t.ex. Tona)")
    group.add_argument("--all", action="store_true", help="Regenera alla appar i repot")
    args = parser.parse_args()

    ensure_xcodegen()

    if args.all:
        specs = find_all_app_specs()
        if not specs:
            sys.exit("error: hittade ingen app med project.yml")
        for app_dir in specs:
            generate(app_dir)
    else:
        generate(REPO_ROOT / args.app)


if __name__ == "__main__":
    main()
