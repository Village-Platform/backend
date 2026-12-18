#!/usr/bin/env bash
# Gives staging its own DorfSys credentials, in one go. Run it on your laptop, once:
#
#   deploy/k8s-staging/setup-dorfsys-keys.sh
#
# 1. makes an ES256 key pair and a webhook secret (new ones, never production's),
# 2. puts DORFSYS_TOKEN_KEY_ID, DORFSYS_TOKEN_PRIVATE_KEY and DORFSYS_WEBHOOK_SECRET into the village-env
#    Secret of village-staging over ssh (a merge patch: the other keys stay, and the private key is not
#    written to the Secret's last-applied annotation),
# 3. restarts web, and
# 4. prints what DorfSys staging needs: the public key under its kid, and the webhook secret.
#
# The private key never reaches your terminal or any file outside a 0700 temp dir that is removed on exit.
# Refuses to run if staging already has a key (rotating means giving DorfSys the new public key BESIDE the
# old one first, docs/food-ordering.md); ROTATE=1 replaces it anyway. DRY_RUN=1 generates and prints
# everything except the private key and the ssh calls, to see what it does.
#
#   DEPLOY_HOST=root@192.168.0.12   the node (default)
set -euo pipefail

DEPLOY_HOST=${DEPLOY_HOST:-root@192.168.0.12}
NS=village-staging
SECRET=village-env

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
die() { printf '\n\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }
node() { ssh -o BatchMode=yes "$DEPLOY_HOST" "$@"; }

for tool in openssl python3 ssh; do command -v "$tool" >/dev/null || die "$tool not found."; done
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

say "1/4 Checking the staging secret"
if [[ -z "${DRY_RUN:-}" ]]; then
  node "kubectl -n $NS get secret $SECRET >/dev/null" ||
    die "Secret $SECRET not found in $NS. Create it first (deploy/k8s-staging/README.md, one-time setup)."
  existing=$(node "kubectl -n $NS get secret $SECRET -o jsonpath='{.data.DORFSYS_TOKEN_PRIVATE_KEY}'")
  if [[ -n "$existing" && -z "${ROTATE:-}" ]]; then
    die "Staging already has DORFSYS_TOKEN_PRIVATE_KEY. Rotating needs the new public key in DorfSys beside the old one first; ROTATE=1 replaces it."
  fi
fi
echo "ok"

say "2/4 Generating a key pair and a webhook secret"
openssl ecparam -name prime256v1 -genkey -noout -out "$work/private.pem" 2>/dev/null
openssl ec -in "$work/private.pem" -pubout -out "$work/public.pem" 2>/dev/null
kid="aghour-staging-$(date +%Y%m%d)"
webhook=$(openssl rand -hex 32)
# One line, "\n" written out for each line break: how DorfsysToken reads DORFSYS_TOKEN_PRIVATE_KEY.
KID=$kid WEBHOOK=$webhook PRIVATE_FILE=$work/private.pem python3 - >"$work/patch.json" <<'PY'
import json, os
pem = open(os.environ["PRIVATE_FILE"]).read().strip().replace("\n", "\\n")
print(json.dumps({"stringData": {
    "DORFSYS_TOKEN_KEY_ID": os.environ["KID"],
    "DORFSYS_TOKEN_PRIVATE_KEY": pem,
    "DORFSYS_WEBHOOK_SECRET": os.environ["WEBHOOK"],
}}))
PY
echo "key id: $kid"

say "3/4 Writing the keys to $NS/$SECRET and restarting web"
if [[ -n "${DRY_RUN:-}" ]]; then
  echo "DRY_RUN: would patch $SECRET and restart deploy/web on $DEPLOY_HOST"
else
  node "kubectl -n $NS patch secret $SECRET --type merge -p \"\$(cat)\" >/dev/null" <"$work/patch.json"
  node "kubectl -n $NS rollout restart deploy/web >/dev/null && kubectl -n $NS rollout status deploy/web --timeout=5m" ||
    die "web did not come back. Inspect: kubectl -n $NS get pods / logs deploy/web"
fi

say "4/4 Give this to DorfSys staging"
cat <<DONE

AGHOUR_TOKEN_PUBLIC_KEYS: add this public key under the kid "$kid":

$(cat "$work/public.pem")

AGHOUR_EVENTS_SECRET (the webhook secret, shown only now):

  $webhook

Order events go to: https://aghour-staging.dorfsys.com/api/v1/dorfsys/events

Then check, signed in on staging: POST /api/v1/dorfsys/token answers 201, and that token is accepted by
GET https://staging-api.dorfsys.com/aghour/me/orders.
DONE
