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
#   No arguments means all three. Uses images already on this machine; set
#   PULL=1 to docker pull them first (each image is 1.5-3.5 GB).
#   IMAGE_REPO overrides the image name (default sacredbanana/amiga-compiler).
#
# A target is skipped when its image is missing, and re-copied only when the
# image ID changes. Prints the cache root on the last line of stdout when at
# least one target is available; exits non-zero when none is.
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="$SKILL_DIR/cache/toolchain"
IMAGE_REPO="${IMAGE_REPO:-sacredbanana/amiga-compiler}"

if [ $# -gt 0 ]; then
  TARGETS=("$@")
else
  TARGETS=(m68k-amigaos ppc-amigaos ppc-morphos)
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "docker not found: cannot read the toolchain headers." >&2
  exit 1
fi
if ! docker info >/dev/null 2>&1; then
  echo "The Docker daemon is not reachable: cannot read the toolchain headers." >&2
  exit 1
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
  if [ "${PULL:-0}" = 1 ]; then
    docker pull "$image" >&2 || echo "docker pull $image failed; using the local copy if there is one." >&2
  fi
  if ! id=$(docker image inspect --format '{{.Id}}' "$image" 2>/dev/null); then
    echo "$image is not on this machine; skipping $t (docker pull $image, or rerun with PULL=1)." >&2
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
