#!/usr/bin/env bash
# Adds the database-backup keys to the village-env Secret, and checks them against R2.
# Run on the node as root, in a real terminal (it prompts):
#
#   ssh -t root@<node> bash /root/setup-backup-secrets.sh
#
# Safe to re-run (e.g. to rotate the R2 token): it replaces the R2_* keys, keeps an existing
# BACKUP_PASSPHRASE (old backups need it), drops lines that are not KEY=value, and saves a copy of
# the file first. It never prints a secret, except a newly generated passphrase, once.
set -euo pipefail

ENV_FILE=${ENV_FILE:-/root/village-secrets.env}
NAMESPACE=village
R2_ENDPOINT=https://1df1239cc86bc1b3794fc1f8511c80ea.r2.cloudflarestorage.com
R2_BUCKET=aghour-db-backups
RCLONE_IMAGE=rclone/rclone:1.75.2

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
die() { printf '\n\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }

[ -f "$ENV_FILE" ] || die "$ENV_FILE not found. Run this on the node, as root."
command -v kubectl >/dev/null || die "kubectl not found. Run this on the node."
[ -r /dev/tty ] || die "No terminal. Use: ssh -t root@<node> bash /root/setup-backup-secrets.sh"
umask 077

# 1. Back up the file.
backup="$ENV_FILE.bak-$(date +%Y%m%d-%H%M%S)"
cp -p "$ENV_FILE" "$backup"
chmod 600 "$backup"
say "1/5 Saved a copy: $backup"

# 2. Clean it: keep comments, blank lines and KEY=value lines; drop the keys this script owns.
old_pass=$(grep -E '^BACKUP_PASSPHRASE=' "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)
old_hc=$(grep -E '^BACKUP_HEALTHCHECK_URL=https?://' "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)
# A passphrase from the broken paste would be empty or a shell command, not base64.
[[ "$old_pass" =~ ^[A-Za-z0-9+/=]{32,}$ ]] || old_pass=""

say "2/5 Cleaning $ENV_FILE"
# Leftovers of a pasted setup snippet (K=, S=, P=, or a value that is a command) go too.
leftover='^(K|S|P)=|=.*\$\('
junk=$(grep -n -v -E '^([A-Za-z_][A-Za-z0-9_]*=|[[:space:]]*#|[[:space:]]*$)' "$ENV_FILE" || true)
junk=$(printf '%s\n%s' "$junk" "$(grep -n -E "$leftover" "$ENV_FILE" || true)" | grep -v '^$' | sort -n -u -t: -k1,1 || true)
if [ -n "$junk" ]; then
  echo "Removing lines that are not KEY=value (start of each line shown):"
  printf '%s\n' "$junk" | cut -c1-36 | sed 's/^/  line /'
else
  echo "No malformed lines."
fi
tmp=$(mktemp "$ENV_FILE.XXXXXX")
grep -E '^([A-Za-z_][A-Za-z0-9_]*=|[[:space:]]*#|[[:space:]]*$)' "$ENV_FILE" \
  | grep -v -E "$leftover" \
  | grep -v -E '^(R2_ENDPOINT|R2_BUCKET|R2_ACCESS_KEY_ID|R2_SECRET_ACCESS_KEY|BACKUP_PASSPHRASE|BACKUP_HEALTHCHECK_URL)=' \
  > "$tmp" || true

# 3. Ask for the token (input hidden). Paste each value, then press Enter.
say "3/5 R2 API token (from the Cloudflare tab). Input is hidden: paste, then Enter."
ask() {
  local prompt=$1 pattern=$2 value
  while true; do
    read -rsp "$prompt: " value </dev/tty; echo >/dev/tty
    value=$(printf '%s' "$value" | tr -d '[:space:]')
    if [[ "$value" =~ $pattern ]]; then printf '%s' "$value"; return; fi
    echo "  That does not look right (${#value} characters). Try again." >/dev/tty
  done
}
key_id=$(ask "Access Key ID (32 characters)" '^[A-Za-z0-9]{32}$')
secret=$(ask "Secret Access Key (64 characters)" '^[A-Za-z0-9]{64}$')
read -rp "healthchecks.io ping URL (optional, Enter to skip${old_hc:+, keeps the current one}): " hc </dev/tty
hc=${hc:-$old_hc}
[ -z "$hc" ] || [[ "$hc" =~ ^https?:// ]] || die "The ping URL must start with https://"

if [ -n "$old_pass" ]; then
  pass=$old_pass
  new_pass=0
else
  pass=$(openssl rand -base64 32)
  new_pass=1
fi

{
  echo "R2_ENDPOINT=$R2_ENDPOINT"
  echo "R2_BUCKET=$R2_BUCKET"
  echo "R2_ACCESS_KEY_ID=$key_id"
  echo "R2_SECRET_ACCESS_KEY=$secret"
  echo "BACKUP_PASSPHRASE=$pass"
  [ -z "$hc" ] || echo "BACKUP_HEALTHCHECK_URL=$hc"
} >> "$tmp"
chmod 600 "$tmp"
mv "$tmp" "$ENV_FILE"

# 4. Reload the Secret.
say "4/5 Reloading the $NAMESPACE/village-env Secret"
kubectl -n "$NAMESPACE" create secret generic village-env --from-env-file="$ENV_FILE" \
  --dry-run=client -o yaml | kubectl apply -f -
echo "Keys now in the Secret:"
kubectl -n "$NAMESPACE" get secret village-env \
  -o go-template='{{range $k, $v := .data}}  {{$k}}{{"\n"}}{{end}}'

# 5. Prove the token works: list the bucket from inside the cluster (reads only, writes nothing).
say "5/5 Checking the token against R2"
kubectl -n "$NAMESPACE" delete job r2-check --ignore-not-found >/dev/null
kubectl -n "$NAMESPACE" apply -f - >/dev/null <<YAML
apiVersion: batch/v1
kind: Job
metadata:
  name: r2-check
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 600
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: rclone
          image: $RCLONE_IMAGE
          args: [ "lsf", "--max-depth", "1", "r2:$R2_BUCKET" ]
          env:
            - { name: RCLONE_CONFIG_R2_TYPE, value: s3 }
            - { name: RCLONE_CONFIG_R2_PROVIDER, value: Cloudflare }
            - { name: RCLONE_CONFIG_R2_NO_CHECK_BUCKET, value: "true" }
            - name: RCLONE_CONFIG_R2_ENDPOINT
              valueFrom: { secretKeyRef: { name: village-env, key: R2_ENDPOINT } }
            - name: RCLONE_CONFIG_R2_ACCESS_KEY_ID
              valueFrom: { secretKeyRef: { name: village-env, key: R2_ACCESS_KEY_ID } }
            - name: RCLONE_CONFIG_R2_SECRET_ACCESS_KEY
              valueFrom: { secretKeyRef: { name: village-env, key: R2_SECRET_ACCESS_KEY } }
YAML
result=""
for _ in $(seq 1 60); do
  result=$(kubectl -n "$NAMESPACE" get job r2-check \
    -o jsonpath='{.status.succeeded}{"/"}{.status.failed}' 2>/dev/null || true)
  case "$result" in 1/*|*/1) break ;; esac
  sleep 2
done
kubectl -n "$NAMESPACE" logs job/r2-check 2>/dev/null | grep -v 'Config file .* not found' || true
kubectl -n "$NAMESPACE" delete job r2-check --ignore-not-found >/dev/null

case "$result" in
  1/*) say "R2 token works: the backup CronJob can reach the bucket." ;;
  */1) die "R2 rejected the token (logs above). Check the keys and run this again; the old file is $backup." ;;
  *)   die "The check did not finish in 2 minutes. See: kubectl -n $NAMESPACE get pods" ;;
esac

if [ "$new_pass" = 1 ]; then
  say "BACKUP PASSPHRASE: save this in your password manager now. Backups cannot be read without it."
  printf '\n    %s\n\n' "$pass"
  read -rp "Press Enter once it is saved (the screen will be cleared)... " _ </dev/tty
  clear
else
  say "Kept the existing BACKUP_PASSPHRASE."
fi
say "Done. Once the backup CronJob is deployed, run it once:"
echo "  kubectl -n $NAMESPACE create job --from=cronjob/db-backup backup-manual"
echo "  kubectl -n $NAMESPACE logs job/backup-manual -c upload"
echo "Then delete the copy with old values: rm $backup"
