#!/usr/bin/env bash
# Sync the AmigaSDK-gcc sparse clone into THIS skill's own cache directory.
# The cache lives at <skill-dir>/cache/amigasdk-gcc and nowhere else.
# Prints the cache path on the last line of stdout when it succeeds.
#
# Only docs, examples and headers are downloaded: the clone is shallow
# (latest commit only), sparse (only the paths below are checked out) and
# partial (--filter=blob:none, so git downloads file contents only for the
# checked-out paths, never the SDK's libraries and binaries).
#
# When AmigaSDK-gcc has a new commit, or the paths below change, the cache is
# rebuilt beside the old one and swapped in (about 35 MB, a few seconds). An
# in-place update would keep the old commit forever: git never prunes the
# packs of a partial clone. If the network is down, the existing cache is
# used as it is.
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="$SKILL_DIR/cache/amigasdk-gcc"
REPO="https://github.com/sacredbanana/AmigaSDK-gcc"

mkdir -p "$SKILL_DIR/cache"
# Keep cache contents out of version control and out of packaged .skill files.
# A lone "*" also ignores this .gitignore, so git status stays clean.
printf '*\n' > "$SKILL_DIR/cache/.gitignore"

# Gitignore syntax: later lines win, so the ! lines drop compiled files that
# sit inside the folders above them.
PATTERNS='amigaos3/docs/
amigaos3/sdk/m68k-amigaos/include/
amigaos3/sdk/m68k-amigaos/ndk-include/
amigaos3/sdk/m68k-amigaos/lib/ExtClasses/
amigaos3/sdk/m68k-amigaos/drivers/AHI/
amigaos3/sdk/m68k-amigaos/support/AHI/
amigaos4/docs/
amigaos4/sdk/ppc-amigaos/SDK/include/
amigaos4/sdk/ppc-amigaos/SDK/local/common/include/
amigaos4/sdk/ppc-amigaos/ExtClasses/
morphos/docs/
morphos/sdk/include/
morphos/sdk/os-include/
morphos/sdk/ppc-morphos/include/
README.md
combine-docs.sh
build.sh
update-libnix.sh
Dockerfile.*
!*.o
!*.debug
!*.mcc
!*.mcp'

have_cache() {
  [ -d "$CACHE/.git" ] && git -C "$CACHE" rev-parse -q --verify HEAD >/dev/null 2>&1
}

if ! tip=$(git ls-remote "$REPO" refs/heads/master 2>/dev/null | cut -f1) || [ -z "$tip" ]; then
  if have_cache; then
    echo "Cannot reach $REPO; using the existing cache as it is." >&2
    echo "$CACHE"
    exit 0
  fi
  echo "Cannot reach $REPO and there is no cache yet." >&2
  exit 1
fi

if have_cache \
  && [ "$(git -C "$CACHE" rev-parse HEAD)" = "$tip" ] \
  && [ "$(git -C "$CACHE" config --get remote.origin.partialclonefilter || true)" = blob:none ] \
  && [ "$(cat "$CACHE/.git/info/sparse-checkout" 2>/dev/null)" = "$PATTERNS" ]; then
  echo "Cache is up to date." >&2
  echo "$CACHE"
  exit 0
fi

echo "Building the cache at ${tip:0:7} (sparse partial clone)..." >&2
NEW="$CACHE.new"
rm -rf "$NEW"
mkdir -p "$NEW"
if ! {
  git -C "$NEW" init -q &&
  git -C "$NEW" remote add origin "$REPO" &&
  git -C "$NEW" config core.sparseCheckout true &&
  git -C "$NEW" config remote.origin.promisor true &&
  git -C "$NEW" config remote.origin.partialclonefilter blob:none &&
  printf '%s\n' "$PATTERNS" > "$NEW/.git/info/sparse-checkout" &&
  git -C "$NEW" fetch -q --depth=1 --filter=blob:none origin master &&
  git -C "$NEW" checkout -q -B master FETCH_HEAD
} >&2; then
  rm -rf "$NEW"
  if have_cache; then
    echo "Building the new cache failed; using the existing cache as it is." >&2
    echo "$CACHE"
    exit 0
  fi
  echo "Building the cache failed." >&2
  exit 1
fi

rm -rf "$CACHE"
mv "$NEW" "$CACHE"
echo "$CACHE"
