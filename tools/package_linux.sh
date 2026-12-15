#!/bin/sh
# Package the official portable Linux x86_64 Godot binary and a sibling PCK.
set -eu
cd "$(dirname "$0")/.."
godot_bin=$(command -v "${GODOT:-godot}")
"$godot_bin" --version | grep -q '^4\.8\.' || { echo "Use Godot 4.8 for this build" >&2; exit 1; }
mkdir -p build
touch build/.gdignore
staging=$(mktemp -d "$PWD/build/linux-XXXXXXXX")
trap 'rm -rf -- "$staging"' EXIT
game="$staging/LockemUp"
mkdir -p "$game/demo"
"$godot_bin" --headless --path game --import
"$godot_bin" --headless --path game --export-pack Linux "$game/LockemUp.pck"
"$godot_bin" --headless --path game --script "$PWD/tools/notices.gd" -- "$game/Godot-LICENSE.txt"
install -m 755 "$godot_bin" "$game/LockemUp.x86_64"
cp server/session.py "$game/demo/"
cp docs/PLAY.txt references.md "$game/"
test -s "$game/LockemUp.pck"
test -s "$game/Godot-LICENSE.txt"
(cd "$staging" && zip -q -r LockemUp-Linux.zip LockemUp)
mv "$staging/LockemUp-Linux.zip" build/
echo "Packaged build/LockemUp-Linux.zip"
