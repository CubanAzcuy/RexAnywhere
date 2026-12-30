#!/bin/sh
# Builds the terminal command `rexanywhere` and puts a copy where it can be run from.
#
#   platform/terminal/build.sh              a debug build
#   platform/terminal/build.sh --release    optimised, slower to build
#
# It needs no keys. The copy goes to $REXANYWHERE_BIN (default ~/.local/bin), so later builds in this folder don't change the one
# in use. It takes the build lock itself: don't wrap it in another.
set -eu
app=$(cd "$(dirname "$0")/../.." && pwd)
repos=${SWIFT_MULTIPLATFORM_LOCAL:-$HOME/Documents/git/sm-work/repos}      # the libraries
bin=${REXANYWHERE_BIN:-$HOME/.local/bin}
lock=${LOCK:-$HOME/Library/Caches/sm-build.lock}                           # big builds on this computer take turns
jobs=${JOBS:-3}
configuration=debug

while [ $# -gt 0 ]; do
  case "$1" in
    --release) configuration=release ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

# The libraries from the folder beside this one when it is there, else from GitHub (Package.swift decides by this variable).
if [ -d "$repos/swift-multiplatform-terminal" ]; then
  export SWIFT_MULTIPLATFORM_LOCAL="$repos"
  echo "Libraries: $repos"
else
  unset SWIFT_MULTIPLATFORM_LOCAL
  echo "Libraries: from GitHub"
fi
export COMPOSE_PLATFORM=terminal
cd "$app"
if command -v lockf >/dev/null 2>&1; then
  mkdir -p "$(dirname "$lock")"
  lockf -k "$lock" swift build -c "$configuration" -j "$jobs" --product rexanywhere
else
  swift build -c "$configuration" -j "$jobs" --product rexanywhere
fi

mkdir -p "$bin"
cp "$app/.build/$configuration/rexanywhere" "$bin/rexanywhere.new"
mv "$bin/rexanywhere.new" "$bin/rexanywhere"
echo "Built: $bin/rexanywhere"
case ":$PATH:" in *":$bin:"*) ;; *) echo "($bin is not on your PATH: run it by that full path)" ;; esac
