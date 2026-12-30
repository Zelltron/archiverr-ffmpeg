# Changelog

## Unreleased

Needs a release to reach installs (AW-473):

- `stage.sh`: a start that is cut off while it copies (power cut, full disk) is
  done again at the next one. Until now every later start refused the
  half-copied directory, and Archiverr waited for it until somebody removed the
  volume by hand.
- `stage.sh` replaces its own files only and never empties the directory. A
  folder mounted by mistake was emptied when it held a file named `VERSION` or
  only hidden files; now the container refuses it, and hidden files stay.
- The directory has one more file, `.archiverr-ffmpeg`, which says that it is
  ours. A volume staged by an older release is taken over as it is.
- `publish.yml` pushes only when the release carries every source archive
  (`check-sources.sh`), not when any file is attached, and `mirror-sources.sh`
  fails when a source package cannot be fetched.
- `dovi_reshape`: a damaged Dolby Vision RPU can no longer give samples above
  10 bits, and a frame whose properties cannot be copied is an error, not a
  frame without them (AW-482).
- A hardware seek drops a pre-roll frame only when the trim filter would: the
  start is rounded to the frame's time base as trim does. A frame less than
  half a tick before the asked start was lost (AW-482).
- `publish.yml` compares the version of every bundled library with the attached
  source (`check-source-versions.sh`) before it tags the image, and
  `mirror-sources.sh` fetches nv-codec-headers by the pinned commit (AW-482).
- `build.yml` checks that `mirror-sources.sh` lists every bundled library. It
  found eleven missing, which the Intel and AMD drivers brought in:
  libpciaccess, libx11, libxau, libxcb, libxdmcp, libxshmfence, libffi,
  libxml2, ncurses, xz-utils and z3. All have permissive licences that ask for
  no source, so earlier releases lack nothing they owe (AW-482).

- New build check: `denoise_vaapi` with its `denoise` option. Archiverr runs
  it after `tonemap_vaapi` on Intel (with the `procamp_vaapi` brightness gain
  the picture's grain is lifted with its shadows; AW-424). v2.8.0 already
  has the filter, so nothing in the tree changes and no release is needed
  for this alone.

## v2.8.0 — 2026-12-25

Minor: Intel's full VA driver in the amd64 tree (AW-424). Same FFmpeg source,
patches, configure flags and decode paths, and nothing changes on arm64, so
no new Pi real-hardware figure is needed.

- `VA_DRIVERS=intel` stages Intel's full iHD build, Debian's
  `intel-media-va-driver-non-free`, in place of `intel-media-va-driver`. The
  two are one source at one version (25.2.3 today); Debian's default build
  leaves out the video-processing and encode kernels that Intel publishes
  only as compiled binaries.
- Why: the first run on real Intel hardware (N100, 2026-12-25, v2.7.0 under
  Archiverr 1.18.105) played a 4K HDR10 title with sound and a black picture.
  `tonemap_vaapi` returned black frames while ffmpeg exited 0, and Archiverr's
  `h264_qsv` probe failed. The same ffmpeg command with the full driver
  swapped in gave a normal picture, and the Quick Sync probe passed.
- Licence: the whole package, kernels included, is MIT (Expat), with
  BSD-3-Clause for a bundled test library. Its copyright file is staged as
  `LICENSES/intel-media-va-driver-non-free.copyright`, and the build fails
  without it. Debian files the package under non-free only because the
  kernels come without source. FFmpeg is built and linked as before, with no
  `--enable-nonfree`.
- Debian's non-free component is turned on in the driver step only, after
  FFmpeg is compiled. An apt pin lets that one package through, and the build
  fails if any other package from non-free or contrib is installed, or if the
  staged iHD is not the full build.
- `mirror-sources.sh` collects `intel-media-driver-non-free` in place of
  `intel-media-driver`.
- About 23 MB more on amd64 (iHD grows from 18 MB to 41 MB). `DRIVERS` now
  names `intel-media-va-driver-non-free`, which Archiverr prints at boot.
- Real-hardware check (Intel N100, Alder Lake-N, 2026-12-25): this tree,
  built on that machine from commit b1f5d76 with `VA_DRIVERS=intel,amd` and
  run under Archiverr 1.18.105. `tonemap_vaapi` on the 4K HDR10 clip that
  came out black now gives a normal picture (measured on the output frames),
  and Archiverr's `h264_qsv` probe passes with no change to Archiverr. Its
  boot log: `methods: qsv, vaapi`, `best encoder: qsv`, `Intel GPU filters:
  scaling on the GPU (h264_vaapi), HDR10 tone mapping on the GPU`. One 4K
  HDR10 title to 1080p: `speed=3.8x` (90 fps) at 26% CPU, against 1.04x at
  83% CPU with the tone map on the CPU. Three such streams at once ran at
  1.45x each, four at 1.09x each.
- New build check: `procamp_vaapi` with its `b` and `c` options. The N100's
  tone-mapped picture is right in colour but darker than the CPU chain's
  (Intel's video processor does this; Jellyfin corrects it the same way), so
  Archiverr adds a brightness step on the GPU next to `tonemap_vaapi`.
- Intel's own feature table lists HDR10 tone mapping from Ice Lake and Tiger Lake on (Alder Lake-N
  included) and not on Broadwell, Skylake, Apollo/Gemini Lake, the Kaby,
  Coffee and Comet Lake family or Elkhart/Jasper Lake, full build or not, so
  Archiverr still needs its own check of the tone-mapped picture (Archiverr
  PR 845).
- Archiverr's `docker-compose.yml`, `docker-compose.customer.yml` and
  `docker-compose.truenas.yml` need the new tag once it is released, and
  THIRD_PARTY_NOTICES section D needs the new package name.

## v2.7.0 — 2026-11-24

Minor: one new patch, same FFmpeg source, configure
flags and decode paths, so decode speed is unchanged (no new Pi
real-hardware figure needed for decode; the new filter's cost on a Pi is not
measured yet).

- New `dovi_reshape` video filter (patch 0006, AW-279): applies the
  reshaping curves of a Dolby Vision RPU on the CPU. Dolby Vision profile 5
  has no HDR10 base layer, and FFmpeg could only undo its per-scene
  reshaping through `libplacebo` (Vulkan). Archiverr uses the filter in its
  H.264 transcode, previews and trick-play of profile 5 titles, so they get
  correct colours on clients that do not play Dolby Vision.
- Build-stage assertions for that chain: `dovi_reshape`, `extractplanes`,
  `lut3d` and `mergeplanes` with its `mapNs` options. The verify stage runs
  the chain on the HDR10 probe clip (no RPU, so a pass-through).
- Checked against libplacebo on Dolby's profile 5 test stream (mean
  difference 0.002 of the PQ signal); MMR chroma mapping is implemented but
  has not met a sample. See MAINTENANCE.md, "Dolby Vision reshaping: how it
  was verified".
- Needs an Archiverr build with Dolby Vision support (AW-279) to use the
  filter; older builds behave as with v2.6.0. An Archiverr build with AW-279
  on an older sidecar still converts profile 5, without the reshaping
  (natural colours, but flatter and drifting between scenes). Archiverr's
  `docker-compose.yml`, `docker-compose.customer.yml` and
  `docker-compose.truenas.yml` need the new tag once it is released.

## v2.6.0 — 2026-11-17

Minor release: Intel and AMD GPUs from the published image. Same FFmpeg
source, patches and configure flags, so decode speed is unchanged (no new Pi
real-hardware figure needed). Nothing in this entry has run on real Intel or
AMD hardware: CI proves the filters are built and the drivers stage and
resolve, and Archiverr proves each chain on the host at startup.

- The published amd64 image is built with `VA_DRIVERS=intel,amd`: Mesa's
  `radeonsi` VA driver is staged beside the Intel ones, so an AMD GPU works
  without a local build. About 135 MB more (Mesa and LLVM). Local builds
  still default to `intel`.
- Build-stage assertions for the Intel/AMD GPU chain Archiverr now uses:
  `scale_vaapi` (with `force_original_aspect_ratio` and
  `force_divisible_by`), `tonemap_vaapi` (`p`, `t`, `m`), `hwmap`
  (`derive_device`), `hwupload`, and on amd64 the `h264_qsv` encoder with
  `forced_idr`. All of them were already compiled in; a build that loses one
  now fails.
- The verify stage decodes `test/probe-hdr10.hevc`, the HDR10 clip Archiverr
  bundles for its `tonemap_vaapi` proof, and checks it still reports Main 10,
  PQ and mastering-display metadata.
- The Docker Scout scan in CI runs on the `intel,amd` build, the variant
  that ships.
- Needs an Archiverr build with the Intel/AMD GPU chain to use the filters;
  older builds behave as with v2.5.0. Archiverr's `docker-compose.yml`,
  `docker-compose.customer.yml` and `docker-compose.truenas.yml` need the new
  tag once it is released.

## v2.5.0 — 2026-11-16

Minor release: NVIDIA transcodes keep their frames on the GPU (AW-246).
Same FFmpeg source and decode paths; three new patches, one new configure
flag. Nothing changes on the Raspberry Pi (no CUDA device), so no new Pi
real-hardware figure is needed.

- `scale_cuda` and `tonemap_cuda` are built in (`--enable-cuda-llvm`; clang
  in the build stage compiles the kernels, nothing from it is staged).
  `patches/0003` to `0005` are jellyfin-ffmpeg's CUDA header update, enhanced
  `scale_cuda` (dithering when it reduces bit depth) and `tonemap_cuda`
  (BT.2390 HDR to SDR), LGPL-2.1-or-later, code unchanged. Their notice is
  staged as `LICENSES/cuda-filter-patches.NOTICE`.
- The build fails if either filter, or the options Archiverr passes, is
  missing.
- Real hardware (RTX 3080, driver 595.99, 4K HEVC HDR10 3840x1600 to 1080p
  `h264_nvenc`, 300 s to null): `speed=22.3x` at 0.23 CPU cores with frames
  kept on the GPU, against `speed=9.06x` at 12.5 cores with the download and
  CPU filters. Eight streams at once hold 2.42x each on half a core in total;
  NVDEC is the limit. Picture against the CPU LUT: SSIM 0.993, PSNR 46 dB.
- Needs an Archiverr build that uses the filters (the AW-246 PR); older
  Archiverr builds ignore them and behave as with v2.4.1.

## v2.4.1 — 2026-10-27

Patch release: vulnerability scanning. Same FFmpeg source, patches, configure
flags and decode paths as v2.4.0, so decode speed is unchanged (no new Pi
real-hardware figure needed). Rebuilt on current Debian trixie packages.

- The image carries `/sbom`, a minimal Debian root (`etc/os-release` and a
  `var/lib/dpkg/status` with the exact packages behind every staged library,
  the statically linkable -dev packages, and FFmpeg as Debian source `ffmpeg`
  at the built version), so Docker Scout can see what the tree ships instead
  of only the Alpine staging layer. Outside `/tree`; the staging contract is
  unchanged.
- The build workflow scans `/sbom` with Docker Scout once the repo has
  `DOCKERHUB_USERNAME` / `DOCKERHUB_TOKEN` secrets.
- The scanner root lists FFmpeg as Debian's trixie revision of the same
  point release plus `+archiverr` (`FFMPEG_DEBIAN_EQUIV`, bump it with
  `FFMPEG_VERSION`), so fixes upstream 7.1.5 already carries are not
  reported as open (CVE-2026-38347, CVE-2026-30997).
- Staging image base `alpine:3.20` (end of life 2026-04-01) → `alpine:3.24`.

## v2.4.0 — 2026-10-22

Minor release: HEVC decode only, no HEVC encoder of any kind. Same FFmpeg
source, patches and decode paths as v2.3.0, so decode speed is unchanged
(no new Pi real-hardware figure needed).

- HEVC is now decode only: the hardware HEVC encoders (`hevc_nvenc`,
  `hevc_vaapi`, `hevc_qsv`, `hevc_v4l2m2m`) are disabled at configure time
  (`--disable-encoder='hevc_*,libx265,libkvazaar'`), so the published image
  contains no HEVC encoder at all (codec patents, AW-172). Archiverr never
  selected them: transcodes and Optimize output H.264 and HEVC is only
  decoded or copied. All HEVC decoders, hardware and software, are
  unchanged. The verify stage now fails if `-encoders` lists anything HEVC
  or H.265, replacing the libx265-only check. No Archiverr change is needed;
  its startup log simply stops listing `hevc_*` encoders.

## v2.3.0 — 2026-10-19

Minor release: no HEVC software encoder (libx265 removed). Same FFmpeg source, patches and hardware paths as v2.2.0.

- No HEVC software encoder: `libx265` (and `libnuma`) are no longer built in
  or staged. Archiverr never encodes HEVC in software; its only use was the
  hardware probe's 24-frame test clip, which Archiverr now ships
  (`hevcProbeClip.ts`). This keeps the published image free of an HEVC
  encoder (codec patents, AW-172). Hardware HEVC encoders (`hevc_vaapi`,
  `hevc_qsv`, `hevc_nvenc`, `hevc_v4l2m2m`) are unchanged. The verify stage
  decodes the same clip from `test/probe.hevc` and fails if `libx265` is
  present. Needs an Archiverr build with the bundled clip: older builds encode
  the probe clip with libx265 and fall back to software decode without it.

## v2.2.0 — 2026-09-29

Minor release: faster seeks on hardware-decoded 4K sources. Same FFmpeg
source and hardware paths as v2.1.0; one new patch.

- `patches/0002-fftools-skip-hw-preroll-before-seek.patch`: with an
  accurate `-ss` the decoder now drops hardware frames that precede the seek
  start before the hwaccel downloads them, instead of copying every pre-roll
  frame to system memory for the trim filter to discard. Pure hardware
  decode on a Pi 5 runs at about 130 fps against about 50 fps with the copy,
  so the first segment after a seek that lands 8 s past a keyframe arrives
  about 3 s sooner. Output is unchanged; software decode is unaffected.
  `-loglevel verbose` reports `Dropped N hardware frame(s) before the seek
  start`.

- `mirror-sources.sh`: the Debian source packages behind `libigdgmm12` and
  `libmfx-gen1.2` are `intel-gmmlib` and `onevpl-intel-gpu` (the v2.1.0 run
  used the wrong names; both archives were added to the v2.1.0 release by hand).

## v2.1.0 — 2026-09-29

Minor release: bundled VA drivers for Intel hosts (AW-28). Same FFmpeg
source, patches and hardware paths as v2.0.1.

- New build arg `VA_DRIVERS` (default `intel`; `intel,amd`; `none`). amd64
  images now stage `iHD_drv_video.so`, `i965_drv_video.so` (under
  `lib/dri/`, rpath `$ORIGIN/..`) and the oneVPL GPU runtime
  `libmfx-gen.so.1.2` (in `lib/`) with their dependency closure, about 30 MB.
  `intel,amd` adds Mesa's `radeonsi_drv_video.so` and LLVM (about 135 MB).
  arm64 images stage nothing.
- Staging contract gains `DRIVERS` (one `<file> <debian package>` line per
  staged driver, empty when none) and `lib/dri/`. Archiverr 
  sets `LIBVA_DRIVERS_PATH` / `ONEVPL_SEARCH_PATH` to the tree and logs
  `DRIVERS` at boot.
- Build assertions: staged drivers exist for the selected variant and `ldd`
  resolves them inside the tree (build stage and the verify stage).
- CI builds both `intel` and `intel,amd` on amd64 on every push.
- `mirror-sources.sh` also mirrors intel-media-driver, gmmlib,
  intel-vaapi-driver, onevpl-gpu, mesa and llvm-toolchain-19.
- Image label `io.archiverr.va-drivers` records the variant.
- Runtime verification on Intel hardware is pending (no host available);
  the probes in Archiverr still disable a path that does not work.

## v2.0.1 — 2026-09-29

Patch release: the amd64 build fix and the staging guard. Same FFmpeg source
(fork commit `950ab032`), same patches, same hardware paths as v2.0.0; the
arm64 tree is byte-for-byte equivalent apart from the provenance labels.


- **amd64 build fix.** The first native amd64 CI run
  (https://github.com/Zelltron/archiverr-ffmpeg/actions/runs/36493019155)
  showed v2.0.0 cannot build on x86: `configure` stops with `nasm/yasm not
  found or too old`. `nasm` is now installed on amd64 builds; this release is
  the first tag that builds on x86 (CI-verified, not runtime-verified).
- `stage.sh` refuses to empty `/shared` when it holds foreign files (anything
  other than `lost+found`, dot-entries, or a previous ffmpeg tree with
  `VERSION`/`.ready`): it prints `[ffmpeg-provider] refusing to empty /shared:
  it holds files that are not a previous ffmpeg tree` and exits 1, so the
  compose healthcheck fails visibly instead of a misdirected bind mount being
  wiped. A freshly formatted partition (only `lost+found`) stages normally.
- nv-codec-headers is pinned by commit (`ARG NVCODEC_REF`, the commit tag
  `n12.2.72.0` points at) instead of by tag. Same headers as v2.0.0.
- `mirror-sources.sh` also archives the Debian sources of `libcap2`
  (transitive via libudev) and `gcc-14` (libgcc_s / libstdc++ runtime).
- CI: `.github/workflows/build.yml` builds the image natively on amd64
  (build-stage assertions + verify stage) on every push.
- Docs: libvpl is MIT (not Apache-2.0); VAAPI/QSV/NVIDIA need runtimes neither
  image ships, so they currently disable themselves at startup.

## v2.0.0 — 2026-09-28

- Source: Raspberry Pi FFmpeg fork (`jc-kynesim/rpi-ffmpeg`) at
  `950ab0323334111e1a4cdc6b037eadfaf0524167` (`test/7.1.5/main`), replacing
  the ffmpeg.org 7.1.3 tarball. Version string `7.1.5-Archiverr`.
- Hardware decode: `-hwaccel drm` (V4L2 request API, Pi 4/5 rpivid HEVC),
  VAAPI, Intel QSV via libvpl (amd64), NVIDIA nvdec/nvenc/cuvid via
  nv-codec-headers n12.2.72.0. New bundled libs: libdrm, libudev, libva,
  libva-drm, libvpl (amd64).
- Carries `patches/0001-v4l2-request-dma-heap-opt-in.patch`: makes the V4L2
  request-API decoder's dma-heap frame pools opt-in via
  `ARCHIVERR_V4L2_DMAHEAP=1`. Stock Pi kernels' CMA heap (320 MB measured) is
  too small for 4K HEVC pools and dma-heap allocation fails with ENOMEM;
  default behavior now uses the driver's MMap buffers, which run at full speed
  on this hardware (see measurements below). Details in
  MAINTENANCE.md "Patches we carry".
- Staging contract: adds `VERSION` (provenance) next to `.ready`. Archiverr
  mounts the tree at `/opt/archiverr-ffmpeg` from this release on.
- Corresponding source: `mirror-sources.sh` now archives the fork commit and
  nv-codec-headers, plus Debian sources for libdrm, systemd (libudev), libva,
  libvpl.
- Measured on a Pi 5 (Ubuntu 24.04, kernel 6.8.0-1060-raspi), Free Solo (2018)
  2160p HEVC Main 10, 20 s clip: software decode 0.77x, software decode +
  libx264 ultrafast 1080p 0.57x; with `-hwaccel drm`: decode 1.68x (40 fps),
  decode + libx264 1080p 1.11x. A re-run with `/dev/dma_heap` passed through
  gave 1.65x and 1.12x; the patch still forced MMap in that run, so it shows
  only that the device node's presence makes no difference, not that MMap is
  faster than dma-heap (dma-heap could not be measured: it fails with ENOMEM
  on the stock CMA heap). Verbose log line proving the hwaccel engaged:
  `Hwaccel V4L2 HEVC stateless V4; devices: /dev/media0,/dev/video19; buffers: src MMap, dst MMap; swfmt rpi4_10; V4L2fmt NC30`.
- Known gap: amd64 is unverified in this release (no x86 host available);
  see MAINTENANCE.md "Known gaps".

## v1.1.0 — 2026-09-04

- Added libzvbi (DVB teletext) and OpenCL filter support.

## v1.0.0 — 2026-09-04

- First self-contained FFmpeg 7.1.3 sidecar replacing the jellyfin/jellyfin
  staging image.
