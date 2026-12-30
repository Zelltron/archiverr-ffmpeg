#!/bin/sh
# The Debian libraries in an image against their source packages. STATUS is the
# image's /sbom/var/lib/dpkg/status, which names every one with its version.
#
# Usage: ./check-source-versions.sh listed STATUS
#          does mirror-sources.sh collect the source of each? (build.yml)
#        ./check-source-versions.sh attached STATUS < names
#          is the attached source of each the version in the image? names: the
#          files at the release, one per line (publish.yml)
set -eu

mode="${1:-}"
status="${2:-}"
here="$(cd "$(dirname "$0")" && pwd)"
[ -f "$status" ] || { echo "no such status file: $status"; exit 1; }

# "source version" for each package. Source: names it, with its version in
# brackets when that is not the package's own. FFmpeg itself is not Debian's.
sources="$(awk '
    function done_one() {
        if (pkg != "" && pkg != "archiverr-ffmpeg") print (src == "" ? pkg : src), (srcver == "" ? ver : srcver)
        pkg = src = ver = srcver = ""
    }
    /^$/ { done_one() }
    /^Package: / { pkg = $2 }
    /^Version: / { ver = $2 }
    /^Source: /  { src = $2; srcver = $3; gsub(/[()]/, "", srcver) }
    END { done_one() }
' "$status" | sort -u)"
[ -n "$sources" ] || { echo "no packages in $status"; exit 1; }

case "$mode" in
    listed)
        wanted=" $(tr '\n' ' ' < "$here/mirror-sources.sh" | tr -d '\\' | sed -n 's/.*for src in \(.*\); do .*/\1/p') "
        ;;
    attached) names="$(cat)" ;;
    *) echo "usage: $0 listed|attached STATUS"; exit 1 ;;
esac

bad="$(printf '%s\n' "$sources" | while read -r src ver; do
    if [ "$mode" = listed ]; then
        case "$wanted" in *" $src "*) ;; *) echo "not in mirror-sources.sh: $src" ;; esac
        continue
    fi
    # File names leave out the epoch ("2:"), and GitHub writes "~" as ".".
    file="${src}_${ver#*:}.dsc"
    printf '%s\n' "$names" | tr '~' '.' | grep -qxF -- "$(printf '%s' "$file" | tr '~' '.')" \
        || echo "the image has $src $ver, attached: $(printf '%s\n' "$names" | grep -F -- "${src}_" | grep '\.dsc$' | tr '\n' ' ')"
done)"

if [ -n "$bad" ]; then
    printf '%s\n' "$bad"
    [ "$mode" = listed ] || echo "run ./mirror-sources.sh again, replace the attached files and publish again"
    exit 1
fi
echo "$(printf '%s\n' "$sources" | wc -l) source packages: $mode"
