#!/bin/sh
# Does a release carry the corresponding source? Reads the names of the files
# attached to it, one per line, and compares them with what ./mirror-sources.sh
# of that release collects: FFmpeg at the pinned commit, nv-codec-headers, and
# every Debian source package on its list (the .dsc and the code itself).
#
# Usage: ./check-sources.sh [DIR] < names
#   DIR: a folder with that release's Dockerfile and mirror-sources.sh
# publish.yml runs it; nothing is pushed to the registry when it fails.
set -eu

DIR="${1:-.}"
names="$(cat)"
ref="$(sed -n 's/^ARG FFMPEG_REF=//p' "$DIR/Dockerfile" | head -1)"
nvcodec="$(sed -n 's/^ARG NVCODEC_TAG=//p' "$DIR/Dockerfile" | head -1)"
packages="$(tr '\n' ' ' < "$DIR/mirror-sources.sh" | tr -d '\\' | sed -n 's/.*for src in \(.*\); do .*/\1/p')"
[ -n "$ref" ] && [ -n "$nvcodec" ] && [ -n "$packages" ] || {
    echo "cannot read from $DIR which sources the release needs"; exit 1; }

missing=0
need() { # a pattern for grep, what to call it
    printf '%s\n' "$names" | grep -q -- "$1" || { echo "missing: $2"; missing=1; }
}
need "^rpi-ffmpeg-$ref\.tar\.gz\$" "rpi-ffmpeg-$ref.tar.gz"
need "^nv-codec-headers-$nvcodec\.tar\.gz\$" "nv-codec-headers-$nvcodec.tar.gz"
for src in $packages; do
    name="$(printf '%s' "$src" | sed 's/\./\\./g')"
    need "^${name}_.*\.dsc\$" "$src (.dsc)"
    need "^${name}_.*\.orig\.tar\.[a-z0-9]*\$" "$src (.orig.tar)"
done

[ "$missing" = 0 ] || { echo "attach all of ./mirror-sources.sh's output to the release first"; exit 1; }
echo "all sources are there: FFmpeg, nv-codec-headers and $(echo $packages | wc -w) Debian packages"
