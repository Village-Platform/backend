#!/usr/bin/env bash
# Gives an environment its DorfSys credentials, in one go. Run it on your laptop, once per environment:
#
#   deploy/k8s/setup-dorfsys-keys.sh staging
#   deploy/k8s/setup-dorfsys-keys.sh production
#
# 1. makes an ES256 key pair and a webhook secret, new for this environment (never reuse another's),
# 2. puts DORFSYS_TOKEN_KEY_ID, DORFSYS_TOKEN_PRIVATE_KEY and DORFSYS_WEBHOOK_SECRET into the village-env
#    Secret over ssh (a merge patch: the other keys stay, and the private key is not written to the
#    Secret's last-applied annotation),
#    production also writes them to /root/village-secrets.env on the node (after a dated copy), the file
#    the Secret is created from (deploy/k8s/README.md): without that, the next re-apply would drop them,
# 3. restarts web, and
# 4. prints what DorfSys needs: the public key under its kid, and the webhook secret (shown only once).
#
# The private key never reaches your terminal or any file outside a 0700 temp dir removed on exit.
# Refuses to run if the environment already has a key: changing it breaks ordering until DorfSys holds
# the new public key, so give DorfSys the new one BESIDE the old one first (AGHOUR_TOKEN_PUBLIC_KEYS is
# keyed by kid, docs/food-ordering.md), then ROTATE=1. DRY_RUN=1 generates and prints everything except
# the ssh calls, to see what it does. Production asks you to type its name first.
#
#   DEPLOY_HOST=root@192.168.0.12   the node (default)
set -euo pipefail

DEPLOY_HOST=${DEPLOY_HOST:-root@192.168.0.12}
SECRET=village-env
KEYS="DORFSYS_TOKEN_KEY_ID DORFSYS_TOKEN_PRIVATE_KEY DORFSYS_WEBHOOK_SECRET"

case "${1:-}" in
  staging)
    NS=village-staging
    KID_PREFIX=aghour-staging
    ENV_FILE=
    EVENTS_URL=https://aghour-staging.dorfsys.com/api/v1/dorfsys/events
    DORFSYS_URL=https://staging-api.dorfsys.com
    ;;
  production)
    NS=village
    KID_PREFIX=aghour
    ENV_FILE=/root/village-secrets.env
    EVENTS_URL=https://aghour.dorfsys.com/api/v1/dorfsys/events
    DORFSYS_URL=https://api.dorfsys.com
    ;;
  *) sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
ENVIRONMENT=$1

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
die() { printf '\n\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }
node() { ssh -o BatchMode=yes "$DEPLOY_HOST" "$@"; }

for tool in openssl python3 ssh; do command -v "$tool" >/dev/null || die "$tool not found."; done
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

say "1/4 Checking the $ENVIRONMENT secret ($NS/$SECRET)"
if [[ -z "${DRY_RUN:-}" ]]; then
  node "kubectl -n $NS get secret $SECRET >/dev/null" ||
    die "Secret $SECRET not found in $NS. Create it first (deploy/k8s/README.md, deploy/k8s-staging/README.md)."
  existing=$(node "kubectl -n $NS get secret $SECRET -o jsonpath='{.data.DORFSYS_TOKEN_PRIVATE_KEY}'")
  if [[ -n "$existing" && -z "${ROTATE:-}" ]]; then
    die "$ENVIRONMENT already has DORFSYS_TOKEN_PRIVATE_KEY. Give DorfSys the new public key beside the old one first, then ROTATE=1."
  fi
  if [[ -n "$existing" ]]; then
    echo "ROTATE=1: replacing the existing key. Orders fail until DorfSys holds the new public key."
  fi
fi
if [[ "$ENVIRONMENT" == production && -z "${DRY_RUN:-}" ]]; then
  [[ -r /dev/tty ]] || die "No terminal to confirm on."
  printf 'This changes LIVE credentials on %s. Type "production" to go on: ' "$DEPLOY_HOST" >/dev/tty
  read -r answer </dev/tty
  [[ "$answer" == production ]] || die "Not confirmed."
fi
echo "ok"

say "2/4 Generating a key pair and a webhook secret"
openssl ecparam -name prime256v1 -genkey -noout -out "$work/private.pem" 2>/dev/null
openssl ec -in "$work/private.pem" -pubout -out "$work/public.pem" 2>/dev/null
kid="$KID_PREFIX-$(date +%Y%m%d)"
webhook=$(openssl rand -hex 32)
# One line, "\n" written out for each line break: how DorfsysToken reads DORFSYS_TOKEN_PRIVATE_KEY.
KID=$kid WEBHOOK=$webhook PRIVATE_FILE=$work/private.pem OUT=$work python3 - <<'PY'
import json, os
pem = open(os.environ["PRIVATE_FILE"]).read().strip().replace("\n", "\\n")
values = {
    "DORFSYS_TOKEN_KEY_ID": os.environ["KID"],
    "DORFSYS_TOKEN_PRIVATE_KEY": pem,
    "DORFSYS_WEBHOOK_SECRET": os.environ["WEBHOOK"],
}
open(os.path.join(os.environ["OUT"], "patch.json"), "w").write(json.dumps({"stringData": values}))
open(os.path.join(os.environ["OUT"], "values.env"), "w").write("".join(f"{k}={v}\n" for k, v in values.items()))
PY
echo "key id: $kid"

say "3/4 Writing the keys and restarting web"
if [[ -n "${DRY_RUN:-}" ]]; then
  echo "DRY_RUN: would ${ENV_FILE:+update $ENV_FILE, then }patch $NS/$SECRET and restart deploy/web on $DEPLOY_HOST"
else
  if [[ -n "$ENV_FILE" ]]; then
    # Dated copy first; replace the three keys, keep every other line, keep mode 600.
    node "set -e; f=$ENV_FILE; [ -f \$f ] || { echo \"\$f not found\" >&2; exit 1; }; \
      cp -p \$f \$f.bak-\$(date +%Y%m%d-%H%M%S); t=\$(mktemp); chmod 600 \$t; \
      grep -vE '^(${KEYS// /|})=' \$f > \$t || true; cat >> \$t; mv \$t \$f; chmod 600 \$f" <"$work/values.env" ||
      die "Could not update $ENV_FILE; nothing else was changed."
    echo "Updated $ENV_FILE (a dated .bak copy sits beside it)"
  fi
  node "kubectl -n $NS patch secret $SECRET --type merge -p \"\$(cat)\" >/dev/null" <"$work/patch.json"
  node "kubectl -n $NS rollout restart deploy/web >/dev/null && kubectl -n $NS rollout status deploy/web --timeout=5m" ||
    die "web did not come back. Inspect: kubectl -n $NS get pods / logs deploy/web"
fi

say "4/4 Give this to DorfSys $ENVIRONMENT"
cat <<DONE

AGHOUR_TOKEN_PUBLIC_KEYS: add this public key under the kid "$kid":

$(cat "$work/public.pem")

AGHOUR_EVENTS_SECRET (the webhook secret, shown only now):

  $webhook

Order events go to: $EVENTS_URL

Then check, signed in on $ENVIRONMENT: POST /api/v1/dorfsys/token answers 201, and that token is accepted by
GET $DORFSYS_URL/aghour/me/orders.
DONE
