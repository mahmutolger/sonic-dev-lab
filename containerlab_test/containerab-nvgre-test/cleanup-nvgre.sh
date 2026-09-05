#!/usr/bin/env bash
set -Eeuo pipefail
LAB="${LAB:-sonic-nvgre-lab}"
SONIC="clab-${LAB}-sonic"
if docker inspect "$SONIC" >/dev/null 2>&1; then
  docker exec "$SONIC" bash -lc 'config nvgre-tunnel-map remove tunnel1 map1 >/dev/null 2>&1 || true'
  docker exec "$SONIC" bash -lc 'config nvgre-tunnel-map remove tunnel1 map2 >/dev/null 2>&1 || true'
  docker exec "$SONIC" bash -lc 'config nvgre-tunnel remove tunnel1 >/dev/null 2>&1 || true'
fi
# containerlab is not on root's PATH under sudo — resolve the full path.
CONTAINERLAB="$(command -v containerlab 2>/dev/null || echo /home/mahmut/.local/bin/containerlab)"
"$CONTAINERLAB" destroy -t topology-nvgre.yml --cleanup
