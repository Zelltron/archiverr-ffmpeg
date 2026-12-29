# ================================================================
# Archiverr ffmpeg-provider — self-built FFmpeg sidecar
# ================================================================
#
# Builds FFmpeg 7.1.5 from the Raspberry Pi FFmpeg fork
# (github.com/jc-kynesim/rpi-ffmpeg), pinned by commit, plus the
# patches in patches/ (GPL corresponding source = this repo + the fork
# archive at that commit), with exactly
# the features Archiverr uses (see server/routes/player/* and
# server/services/iptv):
#
#   - libx264                  software H.264 encode (GPL — stays in this
#                              sidecar, never in the Archiverr image).
#                              No HEVC encoder of any kind: no libx265,
#                              and the hardware HEVC encoders are
#                              disabled at configure time. Archiverr only
#                              decodes or remuxes HEVC, and leaving every
#                              HEVC encoder out keeps the published image
#                              decode-only (codec patents, AW-172).
#   - Hardware decode/encode paths:
#       -hwaccel drm           V4L2 request-API hwaccel for the Pi 4/5
#                              `rpivid` HEVC decoder (fork-only), plus
#                              the `unsand` sand→planar filter
#       h264_v4l2m2m / hevc_v4l2m2m  V4L2 stateful M2M codecs
#                              (HEVC decode only; see below)
#       VAAPI                  Intel/AMD decode + H.264 encode, and the
#                              scale_vaapi / tonemap_vaapi filters that
#                              keep frames on the GPU in between. On amd64
#                              the Intel VA driver staged beside FFmpeg is
#                              Intel's full build (see VA_DRIVERS below)
#       QSV (libvpl)           Intel Quick Sync, amd64 builds only
#       NVDEC / NVENC / cuvid  NVIDIA, via the MIT nv-codec-headers
#                              (driver libraries dlopen'ed at runtime)
#       scale_cuda / tonemap_cuda  NVIDIA filters that keep decoded frames
#                              on the GPU: resize, 10-bit to 8-bit and
#                              HDR to SDR tone mapping between NVDEC and
#                              NVENC (patches 0003-0005). Their kernels
#                              are compiled to PTX by clang at build time
#                              (--enable-cuda-llvm); no NVIDIA SDK, no
#                              nonfree libnpp.
#   - dovi_reshape             CPU filter that applies the reshaping
#                              curves of a Dolby Vision RPU (patch 0006),
#                              so a profile 5 picture can be converted
#                              to SDR without libplacebo and Vulkan
#   - libass + freetype/fontconfig/fribidi/harfbuzz  subtitle burn-in
#   - libdav1d                 fast AV1 software decode
#   - openssl                  TLS for IPTV https inputs
#   - libzvbi                  DVB teletext subtitle decode (IPTV)
#   - OpenCL filters           tonemap_opencl etc. — dormant on the Pi
#                              (no ICD), ready for Intel/AMD hosts
#   - native aac encoder, all native decoders (ac3/eac3/dts/truehd/...)
#
# Deliberately NOT included: libbluray (Archiverr never opens BDMV
# structures), libvpx/libopus/libvorbis/libtheora (only their encoders
# would add anything — Archiverr encodes h264/aac/eac3 only, and HEVC is
# only decoded or copied; the native decoders already cover playback of
# those formats).
#
# The binaries link their third-party libs dynamically, with
# RPATH=$ORIGIN/lib: every non-glibc dependency is staged into lib/
# next to the binaries, so the tree is fully self-contained, works at
# any mount path, and only requires the consuming image to provide a
# compatible glibc — which matches the Archiverr image
# (node:24-trixie-slim, same Debian trixie base). The tree also carries
# a VERSION provenance file (version line, source commit, revision).
#
# GPL COMPLIANCE: ffmpeg and libx264 are GPL. If this image is
# ever distributed (pushed to a public registry), the corresponding
# source must be offered — see README.md in this directory. The
# Archiverr image itself remains GPL-free; the child_process boundary
# is unchanged.
#
# Build (native arm64 on the Pi), from the root of this repo:
#   docker build -t archiverr-ffmpeg:v2.0.1 --build-arg GIT_COMMIT=$(git rev-parse HEAD) .
# ================================================================

# Raspberry Pi FFmpeg fork (upstream 7.1.5 + guarded Pi patches): the only
# FFmpeg with the V4L2 request-API hwaccel that drives the Pi 4/5 `rpivid`
# HEVC decoder (`-hwaccel drm`). Upstream FFmpeg (through 9.0) has none.
# Pinned by commit, not branch: the fork's test/ branches move.
# Declared once, globally, so VERSION and the image labels cannot disagree;
# each stage that uses them re-imports them with a bare ARG.
ARG FFMPEG_REPO=jc-kynesim/rpi-ffmpeg
ARG FFMPEG_REF=950ab0323334111e1a4cdc6b037eadfaf0524167
ARG FFMPEG_VERSION=7.1.5
# Debian trixie's revision of the same upstream point release; the scanner
# root (/sbom) lists FFmpeg at this version. Bump with FFMPEG_VERSION.
ARG FFMPEG_DEBIAN_EQUIV=7:7.1.5-0+deb13u1
# MIT headers only; the NVIDIA driver libraries are dlopen'ed at runtime.
# The build checks out NVCODEC_REF (the commit NVCODEC_TAG points at, so a
# moved tag cannot change the build); NVCODEC_TAG names the release archive
# that mirror-sources.sh collects. Bump both together.
ARG NVCODEC_TAG=n12.2.72.0
ARG NVCODEC_REF=c69278340ab1d5559c7d7bf0edf615dc33ddbba7
# VA-API / QSV runtime drivers staged into the tree (amd64 only; libva and
# libvpl dlopen them, Archiverr points LIBVA_DRIVERS_PATH / ONEVPL_SEARCH_PATH
# at lib/dri). Values: "intel" (iHD + legacy i965 + oneVPL GPU runtime, about
# 50 MB, all MIT), "intel,amd" (adds Mesa radeonsi, which drags in LLVM: about
# 135 MB more), "none". arm64 builds stage nothing whatever the value.
#
# iHD is Intel's full build, Debian's intel-media-va-driver-non-free (AW-424).
# Debian's other build of the same source, intel-media-va-driver, leaves out
# the video-processing and encode kernels Intel publishes only as compiled
# binaries. Without them tonemap_vaapi returns black frames while ffmpeg
# exits 0, and h264_qsv fails Archiverr's encoder probe (seen on an N100).
# The whole package, kernels included, is MIT (Expat): free to redistribute
# and to sell, notice staged in LICENSES/. Debian files it under non-free
# only because those kernels cannot be rebuilt from source.
ARG VA_DRIVERS=intel

# ──────────────────────────────────────────────────────────────
# Stage 1: build FFmpeg (glibc matches node:24-trixie-slim)
# ──────────────────────────────────────────────────────────────
FROM debian:trixie-slim AS build

ARG FFMPEG_REPO
ARG FFMPEG_REF
ARG FFMPEG_VERSION
ARG NVCODEC_TAG
ARG NVCODEC_REF

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential pkg-config curl ca-certificates xz-utils patchelf git patch \
    # Compiles the CUDA filter kernels (*.cu) to PTX for --enable-cuda-llvm.
    # Build-time only: nothing from clang or LLVM is linked or staged.
    clang \
    # GPL codecs (static .a from -dev packages)
    libx264-dev \
    # Subtitle burn-in stack
    libass-dev libfreetype-dev libfontconfig-dev libfribidi-dev \
    libharfbuzz-dev libexpat1-dev \
    # AV1 software decode
    libdav1d-dev \
    # TLS + compression (libzstd-dev: OpenSSL 3.5's static libs
    # reference -lzstd, so its .a must be present for the static link)
    libssl-dev zlib1g-dev libzstd-dev \
    # DVB teletext subtitle decoding
    libzvbi-dev \
    # OpenCL filter support (ICD loader only)
    ocl-icd-opencl-dev opencl-c-headers \
    # V4L2 request API (Pi rpivid) needs libdrm + libudev; VAAPI needs libva
    libdrm-dev libudev-dev libva-dev \
    && rm -rf /var/lib/apt/lists/*

# x86-only build deps: Intel oneVPL (QSV), and nasm for FFmpeg's (and
# dav1d's) x86 assembly — configure refuses to run on amd64 without it.
RUN set -e; if [ "$(dpkg --print-architecture)" = "amd64" ]; then \
      apt-get update && apt-get install -y --no-install-recommends libvpl-dev nasm \
      && rm -rf /var/lib/apt/lists/*; fi

# NVIDIA codec headers (MIT): enables nvdec/nvenc/cuvid at build time.
# The repo ships no LICENSE file; each header carries its own MIT notice,
# so the license file is assembled from those leading comment blocks.
RUN git init -q /build-nv \
    && git -C /build-nv fetch -q --depth 1 https://github.com/FFmpeg/nv-codec-headers.git "${NVCODEC_REF}" \
    && git -C /build-nv checkout -q FETCH_HEAD \
    && [ "$(git -C /build-nv rev-parse HEAD)" = "${NVCODEC_REF}" ] \
    && make -C /build-nv install PREFIX=/usr \
    && for h in /build-nv/include/ffnvcodec/*.h; do \
         printf '==> %s <==\n' "$(basename "$h")"; sed -n '1,/\*\//p' "$h"; echo; \
       done > /usr/share/nv-codec-headers.LICENSE \
    && grep -q 'Permission is hereby granted' /usr/share/nv-codec-headers.LICENSE \
    && rm -rf /build-nv

WORKDIR /build
RUN curl -fsSL "https://github.com/${FFMPEG_REPO}/archive/${FFMPEG_REF}.tar.gz" -o ffmpeg.tar.gz \
    && tar -xzf ffmpeg.tar.gz --strip-components=1 \
    && rm ffmpeg.tar.gz

# Archiverr patches on top of the fork (-p1 against the source tree).
COPY patches/ /build/patches/
RUN set -e; for p in /build/patches/*.patch; do patch -p1 < "$p"; done

# --enable-version3: OpenSSL 3 (Apache-2.0) is GPLv3-compatible but not
# GPLv2-compatible. (libvpl is MIT and needs no such flag.)
# --enable-v4l2-request/--enable-libdrm/--enable-libudev/--enable-sand:
#   the fork's Pi decode path (hevc hwaccel "drm", unsand filter).
# --enable-vaapi: Intel/AMD. --enable-libvpl: Intel QSV (amd64 only).
# --enable-ffnvcodec/nvdec/nvenc/cuvid: NVIDIA via MIT headers.
# --enable-cuda-llvm: the CUDA filters (scale_cuda, tonemap_cuda, ...).
#   Explicit so a build without clang fails here instead of silently
#   dropping them (configure only auto-detects it).
# V4L2 M2M (h264/hevc_v4l2m2m) still auto-enables from kernel headers
# (linux-libc-dev). Do not add libv4l2-dev — that is for the unrelated
# --enable-libv4l2 userspace wrapper.
# --disable-encoder='hevc_*': drops hevc_nvenc, hevc_vaapi, hevc_qsv and
#   hevc_v4l2m2m (configure matches the glob). Archiverr never encodes
#   HEVC; its transcodes and Optimize output H.264 and HEVC is only
#   decoded or copied. The HEVC decoders, including the hardware ones,
#   stay. The verify stage fails if any HEVC encoder is present (AW-172).
RUN set -e; \
    QSV_FLAGS=""; [ "$(dpkg --print-architecture)" = "amd64" ] && QSV_FLAGS="--enable-libvpl"; \
    ./configure \
        --prefix=/opt/ffmpeg \
        --extra-version=Archiverr \
        --disable-doc \
        --disable-ffplay \
        --disable-debug \
        --enable-gpl \
        --enable-version3 \
        --enable-openssl \
        --enable-zlib \
        --enable-libx264 \
        --enable-libdav1d \
        --enable-libass \
        --enable-libfreetype \
        --enable-libfontconfig \
        --enable-libfribidi \
        --enable-libharfbuzz \
        --enable-libzvbi \
        --enable-opencl \
        --enable-libdrm \
        --enable-libudev \
        --enable-v4l2-request \
        --enable-sand \
        --enable-vaapi \
        --enable-ffnvcodec \
        --enable-nvdec \
        --enable-nvenc \
        --enable-cuvid \
        --enable-cuda-llvm \
        --disable-encoder='hevc_*,libx265,libkvazaar' \
        $QSV_FLAGS \
    && make -j"$(nproc)" \
    && make install

# VA-API / QSV runtime drivers. Imported and installed here, after the
# compile, so a different VA_DRIVERS value never invalidates the FFmpeg
# build layers above.
#
# Intel's full iHD build lives in Debian's non-free component, so "intel"
# turns that component on, here only: FFmpeg above is compiled and linked
# with main alone. The apt pin lets exactly one package come from non-free,
# and the check after the install fails the build if anything else did.
ARG VA_DRIVERS
RUN set -e; \
    if [ "$(dpkg --print-architecture)" = "amd64" ] && [ "$VA_DRIVERS" != "none" ]; then \
        pkgs=""; \
        case ",$VA_DRIVERS," in *,intel,*) \
            pkgs="$pkgs intel-media-va-driver-non-free i965-va-driver libmfx-gen1.2"; \
            sed -i 's/^Components: main$/Components: main non-free/' /etc/apt/sources.list.d/debian.sources; \
            grep -q '^Components: main non-free$' /etc/apt/sources.list.d/debian.sources; \
            printf '%s\n' \
                'Package: *' 'Pin: release c=non-free' 'Pin-Priority: -1' '' \
                'Package: intel-media-va-driver-non-free' 'Pin: release c=non-free' 'Pin-Priority: 500' \
                > /etc/apt/preferences.d/non-free;; \
        esac; \
        case ",$VA_DRIVERS," in *,amd,*) pkgs="$pkgs mesa-va-drivers";; esac; \
        apt-get update && apt-get install -y --no-install-recommends $pkgs \
        && rm -rf /var/lib/apt/lists/*; \
        nonfree="$(dpkg-query -W -f='${Section} ${Package}\n' | grep -E '^(non-free|contrib)' || true)"; \
        echo "from non-free: ${nonfree:-nothing}"; \
        case ",$VA_DRIVERS," in \
            *,intel,*) [ "$nonfree" = "non-free/video intel-media-va-driver-non-free" ];; \
            *) [ -z "$nonfree" ];; \
        esac; \
    fi

# Assemble the self-contained tree: binaries at the root, every non-glibc
# shared-library dependency in lib/.
# The hardware-surface greps assert every hardware path (drm, VAAPI,
# CUDA/NVENC/cuvid and the CUDA scale and tone-map filters, V4L2 M2M,
# QSV on amd64) plus the teletext, OpenCL
# and unsand features were compiled in — the build fails if any is
# missing.
# glibc-family libs are excluded — they must come from the consuming
# container (node:24-trixie-slim ships a matching trixie glibc).
# patchelf sets RPATH=$ORIGIN/lib so the binaries find the staged libs
# at any mount path without LD_LIBRARY_PATH. --force-rpath emits
# old-style DT_RPATH (not DT_RUNPATH): DT_RPATH applies to the whole
# dependency chain, so transitive deps (harfbuzz→glib, freetype→png,
# ...) also resolve from the staged lib/ directory.
#
# GPL compliance: LICENSES/ is staged with the full tree — FFmpeg's
# license texts from the source tree, the nv-codec-headers MIT license,
# plus the Debian copyright file of every package whose .so is bundled
# in lib/.
# GIT_COMMIT is imported here, not earlier, so a new commit only
# invalidates this layer and not the FFmpeg compile above it.
ARG GIT_COMMIT=unknown
RUN set -e; \
    ARCH="$(dpkg --print-architecture)"; \
    mkdir -p /tree/lib /tree/LICENSES; \
    cp /opt/ffmpeg/bin/ffmpeg /opt/ffmpeg/bin/ffprobe /tree/; \
    for bin in /tree/ffmpeg /tree/ffprobe; do \
        ldd "$bin" | awk '/=> \//{print $3}' \
        | grep -vE '/(libc|libm|libmvec|libpthread|libdl|librt)\.so' \
        | grep -vE '/ld-linux'; \
    done | sort -u | xargs -I{} cp -L {} /tree/lib/; \
    patchelf --force-rpath --set-rpath '$ORIGIN/lib' /tree/ffmpeg /tree/ffprobe; \
    # VA drivers are dlopen'ed (libva: <LIBVA_DRIVERS_PATH>/<name>_drv_video.so;
    # libvpl: <ONEVPL_SEARCH_PATH>/libmfx-gen.so.1.2), so they and their own
    # dependency closure are staged by hand. DRIVERS lists what was staged
    # (empty on arm64 / VA_DRIVERS=none); Archiverr logs it at boot.
    : > /tree/DRIVERS; \
    if [ "$ARCH" = "amd64" ] && [ "$VA_DRIVERS" != "none" ]; then \
        mkdir -p /tree/lib/dri; \
        for drv in /usr/lib/x86_64-linux-gnu/dri/iHD_drv_video.so \
                   /usr/lib/x86_64-linux-gnu/dri/i965_drv_video.so \
                   /usr/lib/x86_64-linux-gnu/dri/radeonsi_drv_video.so \
                   /usr/lib/x86_64-linux-gnu/libmfx-gen.so.1.2; do \
            [ -e "$drv" ] || continue; \
            case "$drv" in *_drv_video.so) dest="/tree/lib/dri/$(basename "$drv")";; *) dest="/tree/lib/$(basename "$drv")";; esac; \
            cp -L "$drv" "$dest"; \
            ldd "$drv" | awk '/=> \//{print $3}' \
            | grep -vE '/(libc|libm|libmvec|libpthread|libdl|librt)\.so' | grep -vE '/ld-linux' \
            | while read -r dep; do [ -e "/tree/lib/$(basename "$dep")" ] || cp -L "$dep" /tree/lib/; done; \
            case "$dest" in /tree/lib/dri/*) patchelf --force-rpath --set-rpath '$ORIGIN/..' "$dest";; \
                            *) patchelf --force-rpath --set-rpath '$ORIGIN' "$dest";; esac; \
            echo "$(basename "$drv") $(dpkg -S "$drv" | cut -d: -f1)" >> /tree/DRIVERS; \
        done; \
        case ",$VA_DRIVERS," in *,intel,*) \
            test -e /tree/lib/dri/iHD_drv_video.so; test -e /tree/lib/dri/i965_drv_video.so; test -e /tree/lib/libmfx-gen.so.1.2; \
            # Intel's full build, not Debian's cut-down one (tonemap_vaapi and
            # the Quick Sync encoder need its kernels; no GPU here to run them).
            grep -qx 'iHD_drv_video.so intel-media-va-driver-non-free' /tree/DRIVERS;; esac; \
        case ",$VA_DRIVERS," in *,amd,*) test -e /tree/lib/dri/radeonsi_drv_video.so;; esac; \
        for f in /tree/lib/dri/*.so /tree/lib/libmfx-gen.so.*; do \
            [ -e "$f" ] || continue; \
            ldd "$f" | grep 'not found' && exit 1 || true; \
        done; \
    fi; \
    cat /tree/DRIVERS; \
    ls -la /tree/lib; \
    # Hardware surface assertions (build fails if any path is missing)
    /tree/ffmpeg -hide_banner -hwaccels | grep -qx drm; \
    /tree/ffmpeg -hide_banner -hwaccels | grep -qx vaapi; \
    /tree/ffmpeg -hide_banner -hwaccels | grep -qx cuda; \
    /tree/ffmpeg -hide_banner -h decoder=hevc | grep -E 'Supported hardware devices' | grep -q drm; \
    /tree/ffmpeg -hide_banner -decoders | grep -q hevc_v4l2m2m; \
    /tree/ffmpeg -hide_banner -decoders | grep -q hevc_cuvid; \
    /tree/ffmpeg -hide_banner -decoders | grep -q libzvbi_teletext; \
    /tree/ffmpeg -hide_banner -encoders | grep -q h264_v4l2m2m; \
    /tree/ffmpeg -hide_banner -encoders | grep -qE ' h264_nvenc '; \
    /tree/ffmpeg -hide_banner -encoders | grep -qE ' h264_vaapi '; \
    /tree/ffmpeg -hide_banner -filters | grep -q tonemap_opencl; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' scale_cuda '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' tonemap_cuda '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' hwupload_cuda '; \
    # Options Archiverr passes (sdrOutput.ts).
    /tree/ffmpeg -hide_banner -h filter=scale_cuda | grep -q force_divisible_by; \
    /tree/ffmpeg -hide_banner -h filter=tonemap_cuda | grep -q bt2390; \
    /tree/ffmpeg -hide_banner -filters | grep -q unsand; \
    # Dolby Vision profile 5 to SDR on the CPU (Archiverr sdrOutput.ts):
    # dovi_reshape (patch 0006) applies the RPU, then the planes go to lut3d
    # unconverted through extractplanes and mergeplanes.
    /tree/ffmpeg -hide_banner -filters | grep -qE ' dovi_reshape '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' extractplanes '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' lut3d '; \
    /tree/ffmpeg -hide_banner -h filter=mergeplanes | grep -q map2s; \
    # Intel / AMD GPU chain (Archiverr vaapiFilters.ts): VA-API decode,
    # scale_vaapi, tonemap_vaapi, then h264_vaapi, or h264_qsv through hwmap;
    # hwupload feeds h264_vaapi from a CPU filter chain. With the options
    # Archiverr passes.
    /tree/ffmpeg -hide_banner -filters | grep -qE ' scale_vaapi '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' tonemap_vaapi '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' hwmap '; \
    /tree/ffmpeg -hide_banner -filters | grep -qE ' hwupload '; \
    /tree/ffmpeg -hide_banner -h filter=scale_vaapi | grep -q force_original_aspect_ratio; \
    /tree/ffmpeg -hide_banner -h filter=scale_vaapi | grep -q force_divisible_by; \
    /tree/ffmpeg -hide_banner -h filter=tonemap_vaapi | grep -qE '^ +p +<string>'; \
    /tree/ffmpeg -hide_banner -h filter=tonemap_vaapi | grep -qE '^ +t +<string>'; \
    /tree/ffmpeg -hide_banner -h filter=tonemap_vaapi | grep -qE '^ +m +<string>'; \
    # procamp_vaapi: Intel's video processor tone-maps HDR10 darker than the
    # CPU and NVIDIA chains, so Archiverr corrects brightness and contrast on
    # the GPU around tonemap_vaapi (AW-424).
    /tree/ffmpeg -hide_banner -filters | grep -qE ' procamp_vaapi '; \
    /tree/ffmpeg -hide_banner -h filter=procamp_vaapi | grep -qE '^ +b +<float>'; \
    /tree/ffmpeg -hide_banner -h filter=procamp_vaapi | grep -qE '^ +c +<float>'; \
    # denoise_vaapi: the brightness gain lifts film grain with the shadows,
    # so Archiverr runs Intel's noise reduction after tonemap_vaapi (AW-424).
    /tree/ffmpeg -hide_banner -filters | grep -qE ' denoise_vaapi '; \
    /tree/ffmpeg -hide_banner -h filter=denoise_vaapi | grep -qE '^ +denoise +<int>'; \
    /tree/ffmpeg -hide_banner -h filter=hwmap | grep -q derive_device; \
    [ "$ARCH" != "amd64" ] || /tree/ffmpeg -hide_banner -decoders | grep -q hevc_qsv; \
    [ "$ARCH" != "amd64" ] || /tree/ffmpeg -hide_banner -encoders | grep -qE ' h264_qsv '; \
    [ "$ARCH" != "amd64" ] || /tree/ffmpeg -hide_banner -h encoder=h264_qsv | grep -q forced_idr; \
    # Provenance file read by Archiverr at boot
    printf '%s\nsource=https://github.com/%s/tree/%s\nrevision=%s\n' \
        "$(/tree/ffmpeg -version | head -1)" "$FFMPEG_REPO" "$FFMPEG_REF" "$GIT_COMMIT" > /tree/VERSION; \
    cat /tree/VERSION; \
    head -1 /tree/VERSION | grep -q "^ffmpeg version ${FFMPEG_VERSION}-Archiverr"; \
    cp /build/COPYING.GPLv3 /build/COPYING.GPLv2 /build/LICENSE.md /tree/LICENSES/; \
    cp /usr/share/nv-codec-headers.LICENSE /tree/LICENSES/nv-codec-headers.LICENSE; \
    # The CUDA filter patches come from jellyfin-ffmpeg; each patch file
    # starts with its origin and licence. Shipped as the notice for that code.
    for p in /build/patches/0003-*.patch /build/patches/0004-*.patch /build/patches/0005-*.patch; do \
        printf '==> %s <==\n' "$(basename "$p")"; sed -n '1,/^$/p' "$p"; \
    done > /tree/LICENSES/cuda-filter-patches.NOTICE; \
    grep -q 'jellyfin-ffmpeg' /tree/LICENSES/cuda-filter-patches.NOTICE; \
    for so in /tree/lib/*.so* /tree/lib/dri/*.so; do \
        [ -e "$so" ] || continue; \
        pkg=$(dpkg -S "$(basename "$so")" 2>/dev/null | head -1 | cut -d: -f1) || continue; \
        [ -n "$pkg" ] && [ -f "/usr/share/doc/$pkg/copyright" ] \
            && cp "/usr/share/doc/$pkg/copyright" "/tree/LICENSES/$pkg.copyright" || true; \
    done; \
    # The full Intel driver's MIT notice has to travel with every copy.
    if grep -q '^iHD_drv_video.so ' /tree/DRIVERS; then \
        grep -q 'Permission is hereby granted' /tree/LICENSES/intel-media-va-driver-non-free.copyright; \
    fi; \
    ls /tree/LICENSES

# Scan root for vulnerability scanners (Docker Scout in Archiverr's CI).
# The staging image is Alpine, so a scan of it sees Alpine's packages and
# none of what actually runs: the Debian libraries in /tree/lib and FFmpeg
# itself. /sbom is a minimal Debian root describing exactly those:
#   etc/os-release        Debian trixie, so advisories match the right distro
#   var/lib/dpkg/status   the dpkg stanza, with the exact version built
#                         against, of every package that owns a staged .so,
#                         plus the -dev packages FFmpeg may link statically
#                         (x264, OpenSSL, zlib, zstd, dav1d)
# FFmpeg is listed as Debian's source package `ffmpeg`, so Debian's tracker
# is the advisory source for it. Its version is FFMPEG_DEBIAN_EQUIV, the
# trixie revision that packages the same upstream point release, plus
# "+archiverr": Debian's first upload of a point release marks every fix
# that release carries as fixed in that revision, and a bare upstream
# version (7:7.1.5-0archiverr) sorts below it, which listed CVE-2026-38347
# and CVE-2026-30997 although n7.1.5 fixes both (checked in this fork's
# tree). Later Debian backports (+deb13u2 ...) still sort above and are
# reported. Bump FFMPEG_DEBIAN_EQUIV with FFMPEG_VERSION (see
# https://tracker.debian.org/pkg/ffmpeg). Approximate either way: the
# fork's own Pi patches are not covered. It lives outside /tree, so the
# staging contract (stage.sh) is unchanged; nothing reads it at runtime.
ARG FFMPEG_VERSION
ARG FFMPEG_DEBIAN_EQUIV
RUN set -e; \
    ARCH="$(dpkg --print-architecture)"; \
    mkdir -p /sbom/etc /sbom/var/lib/dpkg; \
    cp /etc/os-release /sbom/etc/os-release; \
    { for so in /tree/lib/*.so* /tree/lib/dri/*.so; do \
          [ -e "$so" ] || continue; \
          pkg=$(dpkg -S "$(basename "$so")" 2>/dev/null | head -1 | cut -d: -f1) || true; \
          [ -n "$pkg" ] && echo "$pkg"; \
          [ -n "$pkg" ] || echo "unowned: $so" >&2; \
      done; \
      printf '%s\n' libx264-dev libssl-dev zlib1g-dev libzstd-dev libdav1d-dev; \
    } | sort -u > /tmp/sbom-packages; \
    while read -r pkg; do dpkg-query -s "$pkg"; echo; done < /tmp/sbom-packages > /sbom/var/lib/dpkg/status; \
    case "$FFMPEG_DEBIAN_EQUIV" in "7:${FFMPEG_VERSION}-"*) ;; \
        *) echo "FFMPEG_DEBIAN_EQUIV=$FFMPEG_DEBIAN_EQUIV does not match FFMPEG_VERSION=$FFMPEG_VERSION"; exit 1;; esac; \
    printf 'Package: archiverr-ffmpeg\nStatus: install ok installed\nArchitecture: %s\nSource: ffmpeg (%s+archiverr)\nVersion: %s+archiverr\nDescription: FFmpeg %s (Raspberry Pi fork) built by archiverr-ffmpeg\n\n' \
        "$ARCH" "$FFMPEG_DEBIAN_EQUIV" "$FFMPEG_DEBIAN_EQUIV" "$FFMPEG_VERSION" >> /sbom/var/lib/dpkg/status; \
    grep -c '^Package:' /sbom/var/lib/dpkg/status; \
    rm /tmp/sbom-packages

# ──────────────────────────────────────────────────────────────
# Stage 2: verify against the REAL consumer base image
# ──────────────────────────────────────────────────────────────
# node:24-trixie-slim is exactly what the Archiverr prod image runs on
# (the runtime stage of Archiverr's Dockerfile.prod; keep the two in step
# when Archiverr moves Node majors). If the tree resolves, encodes and
# decodes here, it works in production.
FROM node:24-trixie-slim AS verify

COPY --from=build /tree /tree
# Same clips Archiverr's hardware probes decode (hevcProbeClip.ts): the
# 8-bit one, and the HDR10 one whose mastering-display metadata the
# tonemap_vaapi proof depends on.
COPY test/probe.hevc test/probe-hdr10.hevc /tmp/
RUN set -e; \
    ldd /tree/ffmpeg | grep 'not found' && exit 1 || true; \
    /tree/ffmpeg -version; \
    /tree/ffprobe -version; \
    /tree/ffmpeg -hide_banner -loglevel error \
        -f lavfi -i color=c=black:s=320x240:r=25:d=0.5 \
        -f lavfi -i sine=frequency=440:duration=0.5 \
        -c:v libx264 -c:a aac -f null -; \
    /tree/ffmpeg -hide_banner -loglevel error -f hevc -i /tmp/probe.hevc -f null -; \
    /tree/ffmpeg -hide_banner -loglevel error -f hevc -i /tmp/probe-hdr10.hevc -f null -; \
    /tree/ffprobe -v error -f hevc -read_intervals '%+#1' -show_frames /tmp/probe-hdr10.hevc > /tmp/hdr10.txt; \
    grep -q '^pix_fmt=yuv420p10le' /tmp/hdr10.txt; \
    grep -q '^color_transfer=smpte2084' /tmp/hdr10.txt; \
    grep -q 'Mastering display metadata' /tmp/hdr10.txt; \
    # The filter chain Archiverr runs for Dolby Vision profile 5, on a clip
    # without an RPU: dovi_reshape must pass such frames through.
    /tree/ffmpeg -hide_banner -loglevel error -f hevc -i /tmp/probe-hdr10.hevc \
        -vf 'scale=in_range=full:out_range=full,format=yuv444p10le,dovi_reshape,extractplanes=y+u+v[i][ct][cp];[i][ct][cp]mergeplanes=format=gbrp10le:map1s=1:map2s=2' \
        -f null -; \
    # Decode-only HEVC (AW-172): no libx265 and no hardware HEVC encoder.
    /tree/ffmpeg -hide_banner -encoders | grep -iE 'hevc|h\.?265' && exit 1 || true; \
    # VERSION format (separate commands: set -e ignores non-final && failures)
    [ "$(wc -l < /tree/VERSION)" -eq 3 ]; \
    sed -n 2p /tree/VERSION | grep -q '^source=https://github.com/'; \
    sed -n 3p /tree/VERSION | grep -q '^revision='; \
    test -f /tree/DRIVERS; \
    for f in /tree/lib/dri/*.so /tree/lib/libmfx-gen.so.*; do \
        [ -e "$f" ] || continue; \
        ldd "$f" | grep 'not found' && exit 1 || true; \
    done; \
    echo "verify OK"

# ──────────────────────────────────────────────────────────────
# Stage 3: tiny staging image
# ──────────────────────────────────────────────────────────────
# Never executes ffmpeg itself (the binaries are glibc-linked; this
# stage is musl). It only copies the tree onto the shared volume:
#   /shared/ffmpeg, /shared/ffprobe, /shared/lib/, /shared/VERSION,
#   /shared/.ready
# Copying from `verify` (not `build`) forces the verify stage to run.
FROM alpine:3.24

ARG FFMPEG_VERSION
ARG FFMPEG_REPO
ARG FFMPEG_REF
ARG VA_DRIVERS
ARG GIT_COMMIT=unknown

LABEL org.opencontainers.image.title="Archiverr ffmpeg-provider" \
      org.opencontainers.image.description="Self-contained FFmpeg ${FFMPEG_VERSION} sidecar for Archiverr, built from the Raspberry Pi FFmpeg fork (GPL isolation boundary). Corresponding source: see image.source and io.archiverr.ffmpeg.source." \
      org.opencontainers.image.source="https://github.com/Zelltron/archiverr-ffmpeg" \
      org.opencontainers.image.revision="${GIT_COMMIT}" \
      org.opencontainers.image.licenses="GPL-3.0-or-later" \
      org.opencontainers.image.version="${FFMPEG_VERSION}" \
      io.archiverr.va-drivers="${VA_DRIVERS}" \
      io.archiverr.ffmpeg.source="https://github.com/${FFMPEG_REPO}/tree/${FFMPEG_REF}"

COPY --from=verify /tree /tree
# Scanner root (see the build stage); not staged, not read at runtime.
COPY --from=build /sbom /sbom
COPY stage.sh /stage.sh
RUN chmod +x /stage.sh

HEALTHCHECK --interval=5s --timeout=3s --retries=12 --start-period=5s \
    CMD test -f /shared/.ready

CMD ["/stage.sh"]
