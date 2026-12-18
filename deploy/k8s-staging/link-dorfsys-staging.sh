#!/usr/bin/env bash
# Copies Aghour staging's DorfSys credentials (made by deploy/k8s/setup-dorfsys-keys.sh staging) into
# DorfSys staging's secret dorfsys-env as AGHOUR_TOKEN_PUBLIC_KEYS, AGHOUR_EVENTS_URL and AGHOUR_EVENTS_SECRET,
# then restarts its api. Nothing is typed or printed: the values go from one secret to the other on the node.
#
#   ssh root@192.168.0.12 'bash -s' < deploy/k8s-staging/link-dorfsys-staging.sh
set -euo pipefail
SRC=village-staging; DST=dorfsys-staging
get() { kubectl -n $SRC get secret village-env -o jsonpath="{.data.$1}" | base64 -d; }

kid=$(get DORFSYS_TOKEN_KEY_ID)
webhook=$(get DORFSYS_WEBHOOK_SECRET)
pub=$(get DORFSYS_TOKEN_PRIVATE_KEY | sed 's/\\n/\n/g' | openssl ec -pubout 2>/dev/null)
[ -n "$kid" ] && [ ${#webhook} -ge 32 ] && grep -q "BEGIN PUBLIC KEY" <<<"$pub" || { echo "Aghour staging keys missing" >&2; exit 1; }

patch=$(KID=$kid PUB=$pub WEBHOOK=$webhook python3 - <<'PY'
import json, os
keys = json.dumps({os.environ["KID"]: os.environ["PUB"] + "\n"})
print(json.dumps({"stringData": {
    "AGHOUR_TOKEN_PUBLIC_KEYS": keys,
    "AGHOUR_EVENTS_URL": "https://aghour-staging.dorfsys.com/api/v1/dorfsys/events",
    "AGHOUR_EVENTS_SECRET": os.environ["WEBHOOK"],
}}))
PY
)
kubectl -n $DST patch secret dorfsys-env --type merge -p "$patch" >/dev/null
echo "Patched $DST/dorfsys-env with key id $kid"
kubectl -n $DST rollout restart deploy/api >/dev/null
kubectl -n $DST rollout status deploy/api --timeout=5m
