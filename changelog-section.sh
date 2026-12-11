#!/bin/sh
# Prints the section of CHANGELOG.md for one version (without its heading): ./changelog-section.sh 2.1.0-beta.1
cd "$(dirname "$0")"
awk -v v="$1" '
  /^## / { on = (index($0, "## " v " ") == 1 || $0 == "## " v); next }
  on' CHANGELOG.md | sed -e '/./,$!d'
