#!/bin/sh
# What stage.sh does with the directory it is given. Runs stage.sh itself on
# throwaway folders (its /tree and /shared swapped for them):
#   sh test/stage.test.sh
# CI also runs it inside the image, on Alpine's busybox (build.yml).
set -eu
STAGE="${STAGE:-$(cd "$(dirname "$0")/.." && pwd)/stage.sh}"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
TREE="$T/tree"
SHARED="$T/shared"
sed -e "s#/tree#$TREE#g" -e "s#/shared#$SHARED#g" -e 's#^exec tail .*#exit 0#' "$STAGE" > "$T/stage.sh"

mkdir -p "$TREE/lib/dri" "$TREE/LICENSES"
echo "the ffmpeg binary" > "$TREE/ffmpeg"
echo "the ffprobe binary" > "$TREE/ffprobe"
echo "a library" > "$TREE/lib/libx264.so.164"
echo "a license" > "$TREE/LICENSES/x264.copyright"
echo "ffmpeg version 7.1.5-Archiverr" > "$TREE/VERSION"
: > "$TREE/DRIVERS"

failed=0
fresh() { rm -rf "$SHARED"; mkdir -p "$SHARED"; }
run() { sh "$T/stage.sh" > "$T/log" 2>&1; }
no() { echo "FAIL  $1"; sed 's/^/      /' "$T/log"; failed=1; }
stages() {
    if run && [ -f "$SHARED/.ready" ] && cmp -s "$TREE/ffmpeg" "$SHARED/ffmpeg" \
        && cmp -s "$TREE/VERSION" "$SHARED/VERSION" && [ -f "$SHARED/lib/libx264.so.164" ]; then
        echo "ok    $1"
    else no "$1"; fi
}
refuses() {
    before="$(cd "$SHARED" && find . -type f -exec cksum {} + | sort)"
    if run; then no "$1 (it went on)"; return; fi
    after="$(cd "$SHARED" && find . -type f -exec cksum {} + | sort)"
    if [ "$before" = "$after" ]; then echo "ok    $1"; else no "$1 (files changed)"; fi
}

fresh; stages "an empty volume"
stages "a second start"
mkdir -p "$SHARED/lib"; echo old > "$SHARED/lib/libx264.so.100"
stages "an update"
[ ! -e "$SHARED/lib/libx264.so.100" ] || no "an update leaves no old library"

fresh; mkdir "$SHARED/lost+found"; stages "a fresh filesystem"
fresh; echo note > "$SHARED/.DS_Store"; stages "an empty folder with a hidden file"
[ -f "$SHARED/.DS_Store" ] || no "a hidden file that is not ours stays"

fresh; cp -a "$TREE/." "$SHARED/"; touch "$SHARED/.ready"; echo older > "$SHARED/ffmpeg"
stages "a tree of a release before the mark"

fresh; run; rm "$SHARED/.ready" "$SHARED/VERSION" "$SHARED/ffprobe"; echo x > "$SHARED/ffmpeg"
stages "a copy cut off halfway"
fresh; mkdir "$SHARED/lib"; printf 'the ffm' > "$SHARED/ffmpeg"; cp "$TREE/lib/libx264.so.164" "$SHARED/lib/"
stages "a copy cut off halfway by a release before the mark"
fresh; : > "$SHARED/ffmpeg"; stages "a copy cut off at its first file"

fresh; echo film > "$SHARED/film.mkv"; refuses "somebody's folder"
fresh; echo film > "$SHARED/film.mkv"; echo 1.0 > "$SHARED/VERSION"; refuses "somebody's folder with a VERSION file"
fresh; echo film > "$SHARED/film.mkv"; touch "$SHARED/.ready"; refuses "somebody's folder with a .ready file"
fresh; mkdir "$SHARED/lib"; echo mine > "$SHARED/lib/own.so"; refuses "somebody's folder with a lib directory"
fresh; echo "my own build" > "$SHARED/ffmpeg"; echo "ffmpeg version mine" > "$SHARED/VERSION"; refuses "somebody's own ffmpeg"
fresh; mkdir "$SHARED/.secrets"; echo key > "$SHARED/.secrets/key"; echo env > "$SHARED/.env"; stages "a folder with only hidden files"
[ -f "$SHARED/.secrets/key" ] && [ -f "$SHARED/.env" ] || no "hidden files stay"

exit "$failed"
