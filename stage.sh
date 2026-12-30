#!/bin/sh
# Stage the self-contained ffmpeg tree onto the shared directory/volume the
# Archiverr container mounts read-only at /opt/archiverr-ffmpeg (or wherever
# FFMPEG_BIN/FFPROBE_BIN point). Contract consumed by Archiverr:
#   /shared/ffmpeg, /shared/ffprobe   binaries (RPATH=$ORIGIN/lib)
#   /shared/lib/                      every non-glibc shared library
#   /shared/LICENSES/                 license texts (GPL corresponding-source pointer)
#   /shared/VERSION                   "ffmpeg version ..." + source= + revision= lines
#   /shared/DRIVERS                   one "<file> <debian package>" line per staged VA driver (may be empty)
#   /shared/lib/dri/                  VA drivers (amd64 builds), for LIBVA_DRIVERS_PATH
#   /shared/.archiverr-ffmpeg         written first; says that this directory is ours
#   /shared/.ready                    written last; the compose healthcheck tests it
set -e

# Only our own files are ever replaced or removed: the names at the top of
# /tree. Anything else in /shared stays.
#
# Refuse when /shared holds somebody else's files (a bind mount pointed at the
# wrong host directory): exiting non-zero leaves .ready unwritten, so the
# healthcheck fails visibly. It is ours when
#   - .archiverr-ffmpeg is there. It is written before anything is copied, so a
#     start cut off halfway (power cut, full disk) is known on the next one; or
#   - it holds a whole tree of a release from before that mark; or
#   - every file in it is one of ours, or the beginning of one: what a cut-off
#     start of such a release left behind.
# lost+found (a fresh filesystem) and hidden files are nobody's sign: a NAS puts
# its own in every folder. They do not count, and they are left alone.
MARK=/shared/.archiverr-ffmpeg

whole_tree() {
    [ -f /shared/ffmpeg ] && [ -f /shared/ffprobe ] && [ -d /shared/lib ] &&
        head -n 1 /shared/VERSION 2>/dev/null | grep -q '^ffmpeg version '
}

only_our_files() {
    find /shared -mindepth 1 -name '.*' -prune -o -name 'lost+found' -prune -o ! -type d -print |
        while IFS= read -r file; do
            ours="/tree/${file#/shared/}"
            [ -f "$file" ] && [ -f "$ours" ] || { echo "$file"; break; }
            head -c "$(wc -c < "$file")" "$ours" | cmp -s - "$file" || { echo "$file"; break; }
        done | grep -q . && return 1
    return 0
}

if [ ! -f "$MARK" ] && ! whole_tree && ! only_our_files; then
    echo "[ffmpeg-provider] refusing to use /shared: it holds files that are not Archiverr's ffmpeg."
    echo "[ffmpeg-provider] Nothing was changed. Give this container a volume or an empty folder of its own."
    exit 1
fi

rm -f /shared/.ready
echo "Archiverr's ffmpeg-provider keeps its files here and replaces them at every start." > "$MARK"
for ours in /tree/*; do
    rm -rf "/shared/${ours#/tree/}"
done

cp -a /tree/. /shared/
touch /shared/.ready
echo "[ffmpeg-provider] staged $(ls /shared/ | wc -l) entries at /shared"
echo "[ffmpeg-provider] $(head -1 /shared/VERSION)"
exec tail -f /dev/null
