#!/bin/bash
# build-sonic-vs.sh — Build a full SONiC virtual switch image from sonic-buildimage
#
# Runs the complete sonic-buildimage pipeline end-to-end to produce either:
#
#   * the docker-sonic-vs Docker image   (SONIC_VS_TARGET=docker, default)
#   * the sonic-vs.img bootable VM image (SONIC_VS_TARGET=img, for GNS3/KVM)
#
# Steps:
#   1. make init                       (initialize submodules, only if needed)
#   2. make configure PLATFORM=vs      (write .platform, only if needed)
#   3. make <target>                   (the long full-VS image build)
#   4. docker load (docker target only)
#
# Usage:
#   ./build-sonic-vs.sh                         # build docker image + load it
#   SONIC_VS_TARGET=img ./build-sonic-vs.sh     # build sonic-vs.img for GNS3
#   ./build-sonic-vs.sh -h                      # show help
#
# Environment variables (all optional):
#   SONIC_BUILDIMAGE_ROOT  — path to sonic-buildimage repo (default: auto-detect)
#   SONIC_VS_TARGET        — "docker" (default) or "img" (GNS3/KVM disk image)
#   SONIC_VS_IMAGE         — Docker image name/tag to load as (docker target only)
#                            (default: docker-sonic-vs:latest)
#   USERNAME               — login username baked into the image (default: SONiC
#                            default "admin")
#   PASSWORD               — login password baked into the image (default: SONiC
#                            default "YourPaSsWoRd")
#   SONIC_BUILD_JOBS       — build parallelism passed to make (default: unset/auto)
#   BUILD_SKIP_TEST        — set to y to skip package tests (faster iteration)
#   PLATFORM               — platform to configure (default: vs)
#   SKIP_INIT              — 1 = skip `make init`
#   SKIP_CONFIGURE         — 1 = skip `make configure`
#   BUILD_ONLY             — 1 = skip `docker load` (docker target only)
#
# Prerequisites:
#   - git, make, docker CLI on $PATH; docker daemon running (user in docker group)
#   - a sonic-buildimage checkout (set SONIC_BUILDIMAGE_ROOT or use the default)
#   - ~100+ GiB free disk and 8+ GiB RAM (the full build is large and slow)
#
# Linux-only (uses Docker).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib/container-detect.sh"

# --- Help ------------------------------------------------------------------
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo "Usage: $0"
    echo ""
    echo "  Builds a full sonic-vs image from sonic-buildimage."
    echo ""
    echo "  Environment:"
    echo "    SONIC_BUILDIMAGE_ROOT    path to sonic-buildimage (default: auto-detect)"
    echo "    SONIC_VS_TARGET          docker (default) | img (GNS3/KVM disk image)"
    echo "    SONIC_VS_IMAGE           docker image tag (docker target only)"
    echo "    USERNAME                 login username (default: admin)"
    echo "    PASSWORD                 login password (default: YourPaSsWoRd)"
    echo "    SONIC_BUILD_JOBS         build parallelism (default: auto)"
    echo "    BUILD_SKIP_TEST          y = skip package tests"
    echo "    PLATFORM                 platform (default: vs)"
    echo "    SKIP_INIT                1 = skip make init"
    echo "    SKIP_CONFIGURE           1 = skip make configure"
    echo "    BUILD_ONLY               1 = skip docker load"
    exit 0
fi

check_cmd git
check_cmd make
check_cmd docker

# --- Resolve paths ---------------------------------------------------------
SONIC_DEV_LAB="$(dirname "$SCRIPT_DIR")"
SONIC_ROOT="${SONIC_BUILDIMAGE_ROOT:-$(dirname "$SONIC_DEV_LAB")/sonic-buildimage}"
SONIC_ROOT="$(cd "$SONIC_ROOT" 2>/dev/null && pwd || echo "$SONIC_ROOT")"

VS_IMAGE="${SONIC_VS_IMAGE:-docker-sonic-vs:latest}"
PLATFORM="${PLATFORM:-vs}"

# --- Select build target ---------------------------------------------------
SONIC_VS_TARGET="${SONIC_VS_TARGET:-docker}"
case "$SONIC_VS_TARGET" in
    docker)
        MAKE_TARGET="target/docker-sonic-vs.gz"
        OUTPUT="$SONIC_ROOT/target/docker-sonic-vs.gz"
        DO_LOAD=1
        ;;
    img|kvm)
        MAKE_TARGET="target/sonic-vs.img.gz"
        OUTPUT="$SONIC_ROOT/target/sonic-vs.img.gz"
        DO_LOAD=0
        ;;
    *)
        echo "ERROR: unknown SONIC_VS_TARGET '$SONIC_VS_TARGET' (use 'docker' or 'img')" >&2
        exit 1
        ;;
esac

# --- Pre-flight checks -----------------------------------------------------
echo "=== build-sonic-vs: pre-flight ==="
echo "  SONIC_ROOT : $SONIC_ROOT"
echo "  PLATFORM   : $PLATFORM"
echo "  target     : $SONIC_VS_TARGET  (make $MAKE_TARGET)"
echo "  output     : $OUTPUT"
echo "  USERNAME   : ${USERNAME:-(default admin)}"
echo "  PASSWORD   : ${PASSWORD:+<set> (len ${#PASSWORD})}"
echo ""

if [ ! -d "$SONIC_ROOT" ] || [ ! -f "$SONIC_ROOT/Makefile" ]; then
    echo "ERROR: sonic-buildimage not found at $SONIC_ROOT" >&2
    echo "  Set SONIC_BUILDIMAGE_ROOT to the repo path, or clone it there first." >&2
    exit 1
fi
echo "  [check] sonic-buildimage present"

# --- make init (submodules) ------------------------------------------------
if [ "${SKIP_INIT:-0}" = "1" ]; then
    echo "  SKIP_INIT=1 — skipping 'make init'"
elif [ -d "$SONIC_ROOT/.git" ] && git -C "$SONIC_ROOT" submodule status 2>/dev/null | grep -q '^-'; then
    echo ""
    echo "=== make init (submodules not initialized) ==="
    (cd "$SONIC_ROOT" && make init) || { echo "ERROR: 'make init' failed" >&2; exit 1; }
else
    echo "  [check] submodules already initialized — skipping 'make init'"
fi

# --- make configure (platform) ---------------------------------------------
if [ "${SKIP_CONFIGURE:-0}" = "1" ]; then
    echo "  SKIP_CONFIGURE=1 — skipping 'make configure'"
elif [ "$(cat "$SONIC_ROOT/.platform" 2>/dev/null)" != "$PLATFORM" ]; then
    echo ""
    echo "=== make configure PLATFORM=$PLATFORM ==="
    (cd "$SONIC_ROOT" && make configure PLATFORM="$PLATFORM") \
        || { echo "ERROR: 'make configure PLATFORM=$PLATFORM' failed" >&2; exit 1; }
else
    echo "  [check] .platform already '$PLATFORM' — skipping 'make configure'"
fi

# --- Build the image -------------------------------------------------------
echo ""
echo "=== building $SONIC_VS_TARGET (this is the long step; can take 30-90+ min) ==="

BUILD_ARGS=()
[ -n "${SONIC_BUILD_JOBS:-}" ] && BUILD_ARGS+=("SONIC_BUILD_JOBS=$SONIC_BUILD_JOBS")
[ -n "${BUILD_SKIP_TEST:-}" ] && BUILD_ARGS+=("BUILD_SKIP_TEST=$BUILD_SKIP_TEST")
[ -n "${USERNAME:-}" ] && BUILD_ARGS+=("USERNAME=$USERNAME")
[ -n "${PASSWORD:-}" ] && BUILD_ARGS+=("PASSWORD=$PASSWORD")

(cd "$SONIC_ROOT" && make "${BUILD_ARGS[@]}" "$MAKE_TARGET") \
    || { echo "ERROR: build failed — review the make output above" >&2; exit 1; }

if [ ! -f "$OUTPUT" ]; then
    echo "ERROR: build finished but output not found at $OUTPUT" >&2
    exit 1
fi
echo ""
echo "  built: $OUTPUT ($(du -h "$OUTPUT" 2>/dev/null | cut -f1))"

# --- Load into Docker (docker target only) ---------------------------------
if [ "$DO_LOAD" = "0" ]; then
    echo ""
    echo "=== build-sonic-vs: done (img target — no docker load needed) ==="
    echo "  GNS3/KVM disk image: $OUTPUT"
    echo "  Import this file into GNS3 (QEMU/KVM appliance)."
    exit 0
fi

if [ "${BUILD_ONLY:-0}" = "1" ]; then
    echo ""
    echo "=== build-sonic-vs: BUILD_ONLY=1 — skipping docker load ==="
    echo "  Tarball ready at: $OUTPUT"
    echo "  Load it later with:  docker load -i $OUTPUT"
    exit 0
fi

echo ""
echo "=== loading image into Docker ==="
LOAD_OUT="$(docker load -i "$OUTPUT" 2>&1)" || {
    echo "ERROR: 'docker load' failed" >&2
    echo "$LOAD_OUT" >&2
    exit 1
}
echo "$LOAD_OUT"

# If the loaded image has a different name than the requested VS_IMAGE, tag it.
LOADED_IMAGE="$(echo "$LOAD_OUT" | grep -oE 'Loaded image:.*' | sed 's/^Loaded image: *//' | head -1)"
if [ -n "$LOADED_IMAGE" ] && [ "$LOADED_IMAGE" != "$VS_IMAGE" ]; then
    docker tag "$LOADED_IMAGE" "$VS_IMAGE"
    echo "  tagged $LOADED_IMAGE -> $VS_IMAGE"
fi

# --- Summary ---------------------------------------------------------------
echo ""
echo "=== build-sonic-vs: done ==="
if docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -qx "$VS_IMAGE"; then
    echo "  Image available: $VS_IMAGE"
else
    echo "  WARNING: image '$VS_IMAGE' not found after load (loaded '$LOADED_IMAGE'?)"
fi
echo ""
echo "  Next steps:"
echo "    Run it:                 ./run-sonic-vs.sh"
echo "    Inspect:                docker run --rm -it --privileged $VS_IMAGE bash"
echo "    Use in containerlab:    set image: $VS_IMAGE in the .clab.yml"
