#!/usr/bin/env bash
# Installs the self-hosted GitHub Actions runner that deploys main (.github/workflows/deploy.yml).
# Run once, as root, on the k3s node:
#
#   sudo bash setup.sh
#
# It needs a registration token only when it registers: GitHub → repo Settings → Actions → Runners →
# New self-hosted runner (valid for one hour; used once, then the runner has its own key). It prompts,
# or reads RUNNER_TOKEN. Re-running is safe: it skips what is in place, and registers again by itself
# when GitHub has deleted the runner (offline for 14 days, or removed in Settings).
#
#   sudo bash setup.sh                 install, or repair
#   sudo bash setup.sh --reregister    drop the current registration and register anew
set -euo pipefail

REREGISTER=0
case "${1:-}" in
  "") ;;
  --reregister) REREGISTER=1 ;;
  *) echo "usage: sudo bash setup.sh [--reregister]" >&2; exit 1 ;;
esac

REPO_URL=https://github.com/Village-Platform/backend
RUNNER_USER=github-runner
RUNNER_LABELS=village-prod
RUNNER_HOME=/home/$RUNNER_USER
RUNNER_DIR=$RUNNER_HOME/actions-runner

say() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root"
for cmd in docker k3s kubectl git curl python3 tar sha256sum visudo journalctl; do
  command -v "$cmd" >/dev/null || die "$cmd not found"
done
K3S_BIN=$(command -v k3s)

say "User $RUNNER_USER (docker group: it builds images, which makes it root-equivalent)"
id "$RUNNER_USER" &>/dev/null || useradd --system --create-home --home-dir "$RUNNER_HOME" --shell /bin/bash "$RUNNER_USER"
usermod -aG docker "$RUNNER_USER"

say "kubeconfig (k3s admin; bin/deploy applies deploy/k8s and deploy/observability)"
install -d -m 700 -o "$RUNNER_USER" -g "$RUNNER_USER" "$RUNNER_HOME/.kube"
install -m 600 -o "$RUNNER_USER" -g "$RUNNER_USER" /etc/rancher/k3s/k3s.yaml "$RUNNER_HOME/.kube/config"

say "sudoers: exactly the two k3s ctr commands bin/deploy runs"
sudoers=$(mktemp)
cat >"$sudoers" <<EOF
# Managed by deploy/runner/setup.sh. k3s' containerd socket is root-only.
$RUNNER_USER ALL=(root) NOPASSWD: $K3S_BIN ctr images import -, $K3S_BIN ctr images ls -q
EOF
visudo -cf "$sudoers" >/dev/null || die "generated sudoers file is invalid"
install -m 440 "$sudoers" /etc/sudoers.d/github-runner
rm -f "$sudoers"

# GitHub deletes a runner that has not connected for 14 days (or someone removes it from the Runners
# page); it then logs this and never picks up a job again. Its credentials are useless from then on.
registration_deleted() {
  journalctl -u 'actions.runner.*' -o cat --no-pager 2>/dev/null |
    grep -iE 'registration has been deleted|Listening for Jobs' | tail -1 | grep -qi 'deleted'
}

if [[ ! -x "$RUNNER_DIR/config.sh" ]]; then
  case "$(uname -m)" in
    x86_64) arch=x64 ;;
    aarch64 | arm64) arch=arm64 ;;
    *) die "unsupported architecture $(uname -m)" ;;
  esac

  say "Downloading the latest actions/runner (linux-$arch)"
  release=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest)
  read -r version sha < <(python3 -c '
import json, re, sys
r = json.load(sys.stdin)
arch = sys.argv[1]
m = re.search(r"<!-- BEGIN SHA linux-%s -->([0-9a-f]{64})<!-- END SHA linux-%s -->" % (arch, arch), r["body"])
print(r["tag_name"].lstrip("v"), m.group(1) if m else "")
' "$arch" <<<"$release")
  [[ -n "$version" && -n "$sha" ]] || die "could not read the runner version and checksum from the release"
  tarball=actions-runner-linux-$arch-$version.tar.gz
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/$tarball" "https://github.com/actions/runner/releases/download/v$version/$tarball"
  echo "$sha  $tmp/$tarball" | sha256sum -c --quiet || die "checksum mismatch for $tarball"
  install -d -o "$RUNNER_USER" -g "$RUNNER_USER" "$RUNNER_DIR"
  tar -xzf "$tmp/$tarball" -C "$RUNNER_DIR"
  chown -R "$RUNNER_USER:$RUNNER_USER" "$RUNNER_DIR"
  rm -rf "$tmp"
  "$RUNNER_DIR/bin/installdependencies.sh" >/dev/null

fi

if [[ -f "$RUNNER_DIR/.runner" ]]; then
  if [[ "$REREGISTER" == 1 ]]; then
    reason="--reregister"
  elif registration_deleted; then
    reason="GitHub deleted this runner's registration"
  else
    reason=
  fi
  if [[ -z "$reason" ]]; then
    say "Runner already registered ($RUNNER_DIR), keeping it (--reregister forces a new registration)"
  else
    say "Re-registering: $reason"
    (cd "$RUNNER_DIR" && { ./svc.sh stop || true; ./svc.sh uninstall || true; })
    # config.sh remove needs the registration to still exist on GitHub; dropping the local files is
    # GitHub's documented reset. --replace below takes over the name if GitHub still lists it.
    rm -f "$RUNNER_DIR/.runner" "$RUNNER_DIR/.credentials" "$RUNNER_DIR/.credentials_rsaparams" "$RUNNER_DIR/.service"
  fi
fi

if [[ ! -f "$RUNNER_DIR/.runner" ]]; then
  say "Registering with $REPO_URL (label $RUNNER_LABELS)"
  # From the environment (sudo RUNNER_TOKEN=… bash setup.sh) or a prompt, never the command line.
  token=${RUNNER_TOKEN:-}
  if [[ -z "$token" ]]; then
    read -rsp "Registration token: " token
    echo
  fi
  [[ -n "$token" ]] || die "empty token"
  # --disableupdate is not used: GitHub stops queueing jobs for runners that fall too far behind.
  sudo -u "$RUNNER_USER" -H bash -c 'cd "$1" && ./config.sh --unattended --url "$2" --token "$3" \
    --name "$(hostname)-deploy" --labels "$4" --work _work --replace' _ "$RUNNER_DIR" "$REPO_URL" "$token" "$RUNNER_LABELS"
  unset token RUNNER_TOKEN
fi

say "systemd service"
cd "$RUNNER_DIR"
if ! ls /etc/systemd/system/actions.runner.*.service &>/dev/null; then
  ./svc.sh install "$RUNNER_USER"
fi
./svc.sh start
./svc.sh status | sed -n '1,5p'

say "Done. Check the runner shows Idle under Settings → Actions → Runners, then see deploy/runner/README.md."
