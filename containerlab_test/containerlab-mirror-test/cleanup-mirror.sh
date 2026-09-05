#!/usr/bin/env bash
set -Eeuo pipefail
LAB="${LAB:-sonic-mirror-lab}"
SONIC="clab-${LAB}-sonic"
if docker inspect "$SONIC" >/dev/null 2>&1; then
  docker exec "$SONIC" bash -lc 'config acl remove table MIRROR_TEST >/dev/null 2>&1 || true'
  docker exec "$SONIC" bash -lc 'config mirror_session remove span_test >/dev/null 2>&1 || true'
  docker exec "$SONIC" bash -lc 'config mirror_session remove erspan_test >/dev/null 2>&1 || true'
fi
# containerlab is not on root's PATH under sudo — resolve the full path.
CONTAINERLAB="$(command -v containerlab 2>/dev/null || echo /home/mahmut/.local/bin/containerlab)"
"$CONTAINERLAB" destroy -t topology-mirror.yml --cleanup
