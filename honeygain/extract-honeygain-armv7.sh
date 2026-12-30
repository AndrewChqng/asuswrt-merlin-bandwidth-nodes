#!/usr/bin/env bash
set -euo pipefail

# Extracts honeygain/honeygain:latest (linux/arm/v7) and minimal armhf glibc libs
# from Docker Hub without requiring Docker or Podman.

OUT_DIR="${1:-./honeygain-bundle}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

echo "Fetching Docker Hub auth token..."
TOKEN="$(curl -fsSL "https://auth.docker.io/token?service=registry.docker.io&scope=repository:honeygain/honeygain:pull" | jq -r .token)"

echo "Fetching manifest index..."
INDEX_JSON="$(curl -fsSL -H "Authorization: Bearer $TOKEN" \
  -H "Accept: application/vnd.oci.image.index.v1+json,application/vnd.docker.distribution.manifest.list.v2+json" \
  "https://registry-1.docker.io/v2/honeygain/honeygain/manifests/latest")"

ARMV7_DIGEST="$(echo "$INDEX_JSON" | jq -r '.manifests[] | select(.platform.os=="linux" and .platform.architecture=="arm" and .platform.variant=="v7") | .digest' | head -n1)"
if [[ -z "$ARMV7_DIGEST" || "$ARMV7_DIGEST" == "null" ]]; then
  echo "Error: linux/arm/v7 manifest not found." >&2
  exit 1
fi
echo "Found linux/arm/v7 manifest: $ARMV7_DIGEST"

MANIFEST="$WORK_DIR/manifest.json"
curl -fsSL -H "Authorization: Bearer $TOKEN" \
  -H "Accept: application/vnd.oci.image.manifest.v1+json" \
  "https://registry-1.docker.io/v2/honeygain/honeygain/manifests/$ARMV7_DIGEST" -o "$MANIFEST"

ROOTFS="$WORK_DIR/rootfs"
mkdir -p "$ROOTFS"

echo "Downloading and extracting layers..."
for digest in $(jq -r '.layers[].digest' "$MANIFEST"); do
  tarball="$WORK_DIR/${digest#sha256:}.tar.gz"
  curl -fsSL -H "Authorization: Bearer $TOKEN" \
    "https://registry-1.docker.io/v2/honeygain/honeygain/blobs/$digest" -o "$tarball"
  tar -xzf "$tarball" -C "$ROOTFS"
done

mkdir -p "$OUT_DIR/lib"
cp "$ROOTFS/app/honeygain" "$OUT_DIR/honeygain"
cp "$ROOTFS/usr/lib/libhg.so.2.0.0" "$OUT_DIR/lib/"
cp "$ROOTFS/usr/lib/libmsquic.so.2" "$OUT_DIR/lib/"

for lib in \
  ld-linux-armhf.so.3 \
  libc.so.6 \
  libpthread.so.0 \
  libm.so.6 \
  libgcc_s.so.1 \
  libdl.so.2 \
  librt.so.1 \
  libresolv.so.2 \
  libnss_dns.so.2 \
  libnss_files.so.2; do
  cp -L "$ROOTFS/lib/arm-linux-gnueabihf/$lib" "$OUT_DIR/lib/$lib"
done

chmod +x "$OUT_DIR/honeygain" "$OUT_DIR/lib/ld-linux-armhf.so.3"
echo "Done! Bundle written to: $OUT_DIR"
