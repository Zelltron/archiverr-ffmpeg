#!/bin/sh
# check-source-versions.sh on a small status file:  sh test/check-source-versions.test.sh
set -eu
CHECK="$(cd "$(dirname "$0")/.." && pwd)/check-source-versions.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

cat > "$T/status" <<'S'
Package: libexpat1
Version: 2.9.0-1~deb13u1
Source: expat

Package: libx264-dev
Source: x264 (2:0.164.3108+git31e19f9-2)
Version: 2:0.164.3108+git31e19f9-2+b1
Description: a library
 Version: not a field

Package: zlib1g
Source: zlib
Version: 1:1.3.dfsg+really1.3.1-1

Package: archiverr-ffmpeg
Source: ffmpeg (7:7.1.5-0+deb13u1+archiverr)
Version: 7:7.1.5-0+deb13u1+archiverr

S
cat > "$T/names" <<'S'
expat_2.9.0-1.deb13u1.dsc
expat_2.9.0.orig.tar.gz
x264_0.164.3108+git31e19f9-2.dsc
zlib_1.3.dfsg+really1.3.1-1.dsc
S

failed=0
passes() { if "$@" > "$T/log" 2>&1; then echo "ok    $what"; else echo "FAIL  $what"; cat "$T/log"; failed=1; fi; }
fails() { if "$@" > "$T/log" 2>&1; then echo "FAIL  $what"; failed=1; elif grep -q -- "$says" "$T/log"; then echo "ok    $what"; else echo "FAIL  $what"; cat "$T/log"; failed=1; fi; }
attached() { sh "$CHECK" attached "$T/status" < "$1"; }

what="the same versions pass, as GitHub names the files"; passes attached "$T/names"
what="and as they are named on disk"; sed 's/1\.deb13/1~deb13/' "$T/names" > "$T/disk"; passes attached "$T/disk"
what="an older source fails and is named"; says="the image has expat 2.9.0-1~deb13u1, attached: expat_2.8.0-1.dsc"
sed 's/^expat_2.9.0-1.deb13u1/expat_2.8.0-1/' "$T/names" > "$T/older"; fails attached "$T/older"
what="a missing source fails"; says="the image has zlib"; grep -v zlib "$T/names" > "$T/less"; fails attached "$T/less"
what="every library is on the list"; passes sh "$CHECK" listed "$T/status"
what="a library nobody lists fails"; says="not in mirror-sources.sh: newlib"
{ cat "$T/status"; printf 'Package: newlib\nVersion: 1-1\n'; } > "$T/more"; fails sh "$CHECK" listed "$T/more"
: > "$T/empty"
what="an empty status file fails"; says="no packages"; fails sh "$CHECK" listed "$T/empty"
exit $failed
