#!/bin/sh
# Collect the exact corresponding sources for a release of the
# archiverr-ffmpeg image, for attaching to the GitHub release.
#
# GPLv3 §6 "Corresponding Source" = the FFmpeg tree we compile (the
# Raspberry Pi fork at the pinned commit — NOT the ffmpeg.org tarball),
# the nv-codec-headers we build against, and the source of every
# copyleft library whose binary we redistribute in lib/. Permissive
# libraries are mirrored too for completeness.
#
# Usage: ./mirror-sources.sh [FFMPEG_REF] [NVCODEC_REF]
#   defaults: the ARG values in Dockerfile
# Output: ./sources/
set -eu

FFMPEG_REPO="jc-kynesim/rpi-ffmpeg"
FFMPEG_REF="${1:-$(sed -n 's/^ARG FFMPEG_REF=//p' Dockerfile | head -1)}"
NVCODEC_TAG="$(sed -n 's/^ARG NVCODEC_TAG=//p' Dockerfile | head -1)"
NVCODEC_REF="${2:-$(sed -n 's/^ARG NVCODEC_REF=//p' Dockerfile | head -1)}"
OUT="$(pwd)/sources"
mkdir -p "$OUT"

echo "==> ${FFMPEG_REPO} @ ${FFMPEG_REF}"
curl -fsSL "https://github.com/${FFMPEG_REPO}/archive/${FFMPEG_REF}.tar.gz" \
     -o "$OUT/rpi-ffmpeg-${FFMPEG_REF}.tar.gz"

# By the commit the image builds: a tag can be moved. The name keeps the tag.
echo "==> nv-codec-headers ${NVCODEC_TAG} @ ${NVCODEC_REF}"
curl -fsSL "https://github.com/FFmpeg/nv-codec-headers/archive/${NVCODEC_REF}.tar.gz" \
     -o "$OUT/nv-codec-headers-${NVCODEC_TAG}.tar.gz"

echo "==> Debian source packages for bundled libraries"
# Inside the image the build starts from. Debian serves its newest versions, to
# the build as well as here: publish.yml compares the two before it tags the
# image (check-source-versions.sh).
docker run --rm -v "$OUT":/out -w /out debian:trixie-slim sh -c '
  set -e
  missing=""
  # non-free: only for intel-media-driver-non-free, the full Intel VA driver
  # the amd64 tree stages (MIT; its kernels exist only as compiled binaries).
  sed -i "s/^Types: deb$/Types: deb deb-src/; s/^Components: main$/Components: main non-free/" /etc/apt/sources.list.d/debian.sources
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends dpkg-dev ca-certificates >/dev/null
  # GPL (mandatory) + the rest of the bundled runtime libs (completeness).
  # elfutils (libelf, LGPL-3+/GPL-2+), lm-sensors (libsensors, LGPL-2.1),
  # libedit and libbsd/libmd come in with Mesa in the VA_DRIVERS=intel,amd build.
  # The last two lines came in with the VA drivers too (MIT and the like);
  # check-source-versions.sh finds a library that is missing here.
  for src in x264 libass dav1d freetype fontconfig fribidi harfbuzz \
             glib2.0 graphite2 libpng1.6 brotli expat libunibreak numactl \
             openssl zlib bzip2 pcre2 libzstd zvbi ocl-icd \
             libdrm systemd libva libvpl libcap2 gcc-14 \
             intel-media-driver-non-free intel-gmmlib intel-vaapi-driver onevpl-intel-gpu mesa llvm-toolchain-19 \
             elfutils lm-sensors libedit libbsd libmd \
             libpciaccess libx11 libxau libxcb libxdmcp libxshmfence \
             libffi libxml2 ncurses xz-utils z3; do
    apt-get source --download-only "$src" 2>/dev/null || { echo "no source for $src"; missing="$missing $src"; }
  done
  [ -z "$missing" ] || { echo "MISSING, the release is not complete:$missing"; exit 1; }
'
ls -la "$OUT"
echo "Attach the contents of ./sources/ to the GitHub release."
