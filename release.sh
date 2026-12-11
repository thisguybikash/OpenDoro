#!/bin/zsh
# Publish a GitHub release from this Mac: ./release.sh 2.1.0, or ./release.sh 2.1.0-beta.1 for a beta.
# Runs the self-test, builds OpenDoro-<version>.dmg and creates release v<version> with the DMG attached.
# The release text is the version's section of CHANGELOG.md. A beta is published as a pre-release.
# The release creates the tag on GitHub, so the release workflow sees it is already published and skips.
# Add --dry-run to run every check and build the DMG without publishing.
set -euo pipefail
cd "$(dirname "$0")"

DRY_RUN=0
ARGS=()
for a in "$@"; do
  if [[ "$a" == --dry-run ]]; then DRY_RUN=1; else ARGS+=("$a"); fi
done
if (( ${#ARGS} != 1 )); then
  echo "Usage: ./release.sh <version> [--dry-run]   e.g. ./release.sh 2.1.0 or 2.1.0-beta.1" >&2
  exit 1
fi
VERSION="${ARGS[1]#v}"
TAG="v$VERSION"

fail() { echo "release.sh: $1" >&2; exit 1; }

[[ "$VERSION" =~ '^[0-9]+(\.[0-9]+){1,2}(-beta\.[0-9]+)?$' ]] || fail "version must look like 2.1.0 or 2.1.0-beta.1, got '$VERSION'"
NOTES="$(./changelog-section.sh "$VERSION")"
[[ -n "$NOTES" ]] || fail "CHANGELOG.md has no section for $VERSION"
PRERELEASE=()
[[ "$VERSION" == *-* ]] && PRERELEASE=(--prerelease)
command -v gh >/dev/null || fail "GitHub CLI (gh) is not installed"
gh auth status >/dev/null 2>&1 || fail "gh is not signed in; run: gh auth login"

[[ -z "$(git status --porcelain)" ]] || fail "working tree has uncommitted changes"
[[ "$(git branch --show-current)" == main ]] || fail "switch to main first"
git fetch --quiet --tags origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "main is not in sync with origin/main; push or pull first"
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && fail "tag $TAG already exists"
gh release view "$TAG" >/dev/null 2>&1 && fail "release $TAG already exists"

echo "==> Self-test"
swift run OpenDoro --self-test

echo "==> Building OpenDoro $VERSION"
DMG="build/OpenDoro-$VERSION.dmg"
VERSION="$VERSION" BUILD_NUMBER="$(git rev-list --count HEAD)" ./build-dmg.sh
mv build/OpenDoro.dmg "$DMG"
hdiutil verify "$DMG"

if (( DRY_RUN )); then
  echo "Dry run: built $PWD/$DMG, nothing published."
  exit 0
fi

echo "==> Publishing $TAG"
gh release create "$TAG" "$DMG" \
  --target "$(git rev-parse HEAD)" \
  --title "OpenDoro $TAG" \
  --notes "$NOTES" "${PRERELEASE[@]}"
git fetch --quiet --tags origin
echo "Published $TAG"
