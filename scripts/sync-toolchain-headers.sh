#!/usr/bin/env bash
# Copy the complete header set out of the sacredbanana/amiga-compiler Docker
# images into THIS skill's own cache, at <skill-dir>/cache/toolchain/<target>/.
#
# Each <target>/ directory mirrors /opt/amiga inside the image: the base
# toolchain (amigadev/crosstools: NDK 3.2, OS4 SDK, MorphOS SDK, C runtimes)
# with the AmigaSDK-gcc overlay already applied. That is exactly what the
# compiler sees, which the AmigaSDK-gcc repo on its own is not: it does not
# carry the OS3 NDK (exec/, dos/, intuition/, proto/, inline/...).
#
# Only include trees and fd/sfd files are copied, never binaries or libraries,
# and never GCC's own internal headers (lib/gcc*).
#
# Usage: sync-toolchain-headers.sh [m68k-amigaos] [ppc-amigaos] [ppc-morphos]
#   No arguments means all three; name only the targets you need, because a
#   missing image is downloaded (1.5-3.5 GB each, several minutes).
#
# Environment:
#   PULL=auto    (default) docker pull an image that is not on this machine,
#                and check for a newer one at most every PULL_EVERY_HOURS.
#   PULL=always  check for a newer image on every run (PULL=1 also means this).
#   PULL=never   use only images already on this machine (PULL=0 also).
#   PULL_EVERY_HOURS  hours between update checks with PULL=auto (default 24).
#   IMAGE_REPO   image name (default sacredbanana/amiga-compiler).
#
# A failed pull is not fatal: the local image is used if there is one, and a
# target without an image is skipped. Headers are re-copied only when the
# image ID changes. Prints the cache root (and nothing else) on stdout when
# at least one target is available.
#
# Exit status:
#   0  headers available
#   1  no headers: no image could be found or pulled, or bad arguments
#   2  Docker is not installed (no docker command)
#   3  Docker is installed but not running (daemon not reachable)
#   4  Docker is running but this user may not use it (Linux docker group)
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="$SKILL_DIR/cache/toolchain"
IMAGE_REPO="${IMAGE_REPO:-sacredbanana/amiga-compiler}"
PULL_EVERY_HOURS="${PULL_EVERY_HOURS:-24}"
case "${PULL:-auto}" in
  auto|"") PULL=auto ;;
  always|1|yes|true) PULL=always ;;
  never|0|no|false) PULL=never ;;
  *) echo "PULL must be auto, always or never (got '$PULL')." >&2; exit 1 ;;
esac

if [ $# -gt 0 ]; then
  TARGETS=("$@")
else
  TARGETS=(m68k-amigaos ppc-amigaos ppc-morphos)
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker is not installed (no docker command): cannot read the toolchain headers." >&2
  exit 2
fi
if ! err=$(docker info 2>&1 >/dev/null); then
  case "$err" in
    *"permission denied"*)
      echo "Docker is running but this user is not allowed to use it (on Linux: add the user to the docker group, then log in again)." >&2
      exit 4 ;;
  esac
  echo "Docker is installed but not running (the daemon is not reachable): cannot read the toolchain headers." >&2
  exit 3
fi

mkdir -p "$ROOT"
# Keep cache contents out of version control and out of packaged .skill files.
# A lone "*" also ignores this .gitignore, so git status stays clean.
printf '*\n' > "$SKILL_DIR/cache/.gitignore"

available=0
for t in "${TARGETS[@]}"; do
  case "$t" in
    m68k-amigaos|ppc-amigaos|ppc-morphos) ;;
    *) echo "Unknown target '$t' (expected m68k-amigaos, ppc-amigaos or ppc-morphos)." >&2; continue ;;
  esac

  image="$IMAGE_REPO:$t"
  # The stamp records the last successful pull. It lives outside $ROOT/$t,
  # which is replaced whenever the headers are copied again.
  stamp="$ROOT/.last-pull-$t"
  if docker image inspect "$image" >/dev/null 2>&1; then
    present=1
  else
    present=0
  fi
  pull=0
  case "$PULL" in
    always) pull=1 ;;
    auto)
      if [ "$present" = 0 ]; then
        pull=1
      elif [ -z "$(find "$stamp" -mmin "-$((PULL_EVERY_HOURS * 60))" 2>/dev/null)" ]; then
        pull=1
      fi
      ;;
  esac
  if [ "$pull" = 1 ]; then
    if [ "$present" = 0 ]; then
      echo "$t: downloading $image (1.5-3.5 GB, may take several minutes)..." >&2
    else
      echo "$t: checking for a newer $image..." >&2
    fi
    if docker pull -q "$image" >/dev/null; then
      touch "$stamp"
    else
      echo "$t: docker pull $image failed; using the local image if there is one." >&2
    fi
  fi
  if ! id=$(docker image inspect --format '{{.Id}}' "$image" 2>/dev/null); then
    echo "$image is not on this machine; skipping $t." >&2
    continue
  fi

  dest="$ROOT/$t"
  if [ -f "$dest/.image-id" ] && [ "$(cat "$dest/.image-id")" = "$id" ]; then
    echo "$t: headers already match $image." >&2
    available=1
    continue
  fi

  echo "$t: copying headers out of $image..." >&2
  tmp="$ROOT/.$t.tmp"
  rm -rf "$tmp"
  mkdir -p "$tmp"

  # Every directory named *include* (include, ndk-include, sys-include,
  # os-include, includestd, include_h, netinclude, clib2/include...) plus fd and
  # sfd, pruned at the first match so nested trees are copied once. Symlinks
  # are kept as links: following them loops on m68k's include/SDI -> . link.
  docker run --rm --entrypoint sh "$image" -c '
    set -e
    cd -P /opt/amiga
    find . \( -path ./lib/gcc -o -path ./lib/gcc-lib \) -prune -o \
         -type d \( -name "*include*" -o -name fd -o -name sfd \) -print -prune \
      | tar -cf - -T -
  ' | tar -xf - -C "$tmp"

  # Absolute links into /opt/amiga (e.g. m68k's include/cybergraphics ->
  # /opt/amiga/.../cybergraphx) would point at the host's /opt: replace each
  # with a copy of its target from the cache. Drop any other absolute link.
  find "$tmp" -type l | while IFS= read -r link; do
    target=$(readlink "$link")
    case "$target" in
      /opt/amiga/*)
        src="$tmp/${target#/opt/amiga/}"
        rm "$link"
        if [ -e "$src" ]; then cp -R "$src" "$link"; fi
        ;;
      /*) rm "$link" ;;
    esac
  done

  # The compiler's own <...> search order for each C runtime it supports, as
  # paths under /opt/amiga. The runtime flag changes the list (m68k puts the
  # runtime's include dir first; MorphOS -noixemul adds includestd).
  case "$t" in
    m68k-amigaos) crts="default -noixemul -mcrt=clib2 -mcrt=ixemul" ;;
    ppc-amigaos)  crts="default -mcrt=clib4 -mcrt=clib2" ;;
    ppc-morphos)  crts="default -noixemul" ;;
  esac
  {
    echo "# $t-gcc <...> include search order inside $image, per C runtime flag."
    echo "# First match wins. Read /opt/amiga/X from the cache at cache/toolchain/$t/X."
    echo "# Paths under /opt/amiga/lib/gcc* are GCC internals and are not cached."
    docker run --rm --entrypoint sh "$image" -c '
      prefix=$(cd -P /opt/amiga && pwd)
      for crt in '"$crts"'; do
        echo
        echo "[$crt]"
        [ "$crt" = default ] && flag= || flag=$crt
        echo | '"$t"'-gcc $flag -x c -E -Wp,-v - 2>&1 >/dev/null \
          | sed -n "/<\.\.\.> search starts here:/,/End of search list/p" \
          | sed -n "s/^ //p" \
          | while read -r d; do
              [ -d "$d" ] || continue
              d=$(cd -P "$d" && pwd)
              echo "/opt/amiga${d#$prefix}"
            done
      done
    '
  } > "$tmp/search-path.txt"

  echo "$id" > "$tmp/.image-id"
  rm -rf "$dest"
  mv "$tmp" "$dest"
  echo "$t: $(du -sh "$dest" | cut -f1) of headers in $dest" >&2
  available=1
done

if [ "$available" = 1 ]; then
  echo "$ROOT"
else
  echo "No toolchain headers are available." >&2
  exit 1
fi
