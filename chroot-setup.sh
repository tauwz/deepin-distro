#!/bin/bash
# ============================================================
# chroot-setup.sh — dev stack for deepin 25.x
#
# Runs INSIDE the unpacked live system as root (from build.sh),
# but is fully idempotent: it can also be run directly on an
# already-installed deepin 25 machine:
#     curl -O <this file> && sudo ./chroot-setup.sh
# ============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "${SCRIPT_DIR}/config.sh" ]; then
  # shellcheck source=config.sh
  source "${SCRIPT_DIR}/config.sh"
fi

# Defaults if config.sh was not found (post-install usage)
DEEPIN_VER="${DEEPIN_VER:-25.3.0}"
NODE_LTS_MAJOR="${NODE_LTS_MAJOR:-22}"
NPM_GLOBALS="${NPM_GLOBALS:-opencode-ai@latest @google/gemini-cli}"
TUTOR_PORT="${TUTOR_PORT:-8123}"
TUTOR_DIR="${TUTOR_DIR:-/opt/ai-chinese-tutor}"
TUTOR_MODEL_DEFAULT="${TUTOR_MODEL_DEFAULT:-gemini-2.0-flash}"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mWARN: %s\033[0m\n' "$*"; }
APT="apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
export DEBIAN_FRONTEND=noninteractive

# Architecture mapping (deepin 25.3 publishes amd64 + arm64 images)
case "$(uname -m)" in
  x86_64)  DEB_ARCH="amd64"; DEB_CODENAME="x64";    GO_ARCH="amd64";  AG_PLAT="linux-x64" ;;
  aarch64) DEB_ARCH="arm64"; DEB_CODENAME="arm64";  GO_ARCH="arm64";  AG_PLAT="linux-arm" ;;
  *) echo "ERROR: unsupported architecture $(uname -m)" >&2; exit 1 ;;
esac

# Normal users (uid >= 1000) — live-session and/or pre-created users
REAL_USERS="$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1}' /etc/passwd || true)"

# ============================================================
log "1/14 Locales: English default, Chinese available for fcitx5"
# ============================================================
sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/; s/^# *zh_CN.UTF-8/zh_CN.UTF-8/' /etc/locale.gen || true
grep -q '^en_US.UTF-8' /etc/locale.gen || echo "en_US.UTF-8 UTF-8" >> /etc/locale.gen
grep -q '^zh_CN.UTF-8' /etc/locale.gen || echo "zh_CN.UTF-8 UTF-8" >> /etc/locale.gen
locale-gen
update-locale LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8

# ============================================================
log "2/14 apt: base dev packages + fcitx5 (pinyin)"
# ============================================================
apt-get update
# shellcheck disable=SC2086
$APT install ${APT_PACKAGES[*]:-"git curl wget build-essential cmake pkg-config python3-full python3-pip python3-venv htop tmux ripgrep fd-find fzf jq vim neovim openssh-client zsh docker.io locales xdg-utils desktop-file-utils fcitx5 fcitx5-chinese-addons"}

# ============================================================
log "3/14 Visual Studio Code (latest stable .deb)"
# ============================================================
curl -fL --retry 3 -o /tmp/code.deb "https://update.code.visualstudio.com/latest/linux-deb-${DEB_CODENAME}/stable"
$APT install /tmp/code.deb && rm -f /tmp/code.deb

# ============================================================
log "4/14 GitHub CLI"
# ============================================================
install -d -m 755 /etc/apt/keyrings
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
  -o /etc/apt/keyrings/githubcli-archive-keyring.gpg
echo "deb [arch=${DEB_ARCH} signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
  > /etc/apt/sources.list.d/github-cli.list
apt-get update && $APT install gh || warn "gh CLI install failed — continuing"

# ============================================================
log "5/14 Node.js LTS (system-wide tarball -> /opt/nodejs)"
# ============================================================
NODE_META="$(curl -fsSL https://nodejs.org/dist/index.json)"
NODE_VER="$(python3 - "${NODE_LTS_MAJOR}" <<PY
import json, sys
data = json.loads('''${NODE_META}''')
for e in data:
    if e.get('lts') and e['version'].startswith('v${NODE_LTS_MAJOR}.'):
        print(e['version']); break
PY
)"
[ -n "${NODE_VER}" ] || NODE_VER="v${NODE_LTS_MAJOR}.0.0"
echo "  Node ${NODE_VER} (latest LTS in the ${NODE_LTS_MAJOR}.x line)"
rm -rf /opt/nodejs
curl -fL --retry 3 -o /tmp/node.tar.xz "https://nodejs.org/dist/${NODE_VER}/node-${NODE_VER}-linux-${DEB_CODENAME}.tar.xz"
mkdir -p /opt/nodejs
tar -xJf /tmp/node.tar.xz -C /opt/nodejs --strip-components=1 && rm -f /tmp/node.tar.xz
for b in node npm npx corepack; do ln -sf "/opt/nodejs/bin/$b" "/usr/local/bin/$b"; done

# ============================================================
log "6/14 npm globals: opencode + Gemini CLI"
# ============================================================
/opt/nodejs/bin/npm install -g ${NPM_GLOBALS}

# ============================================================
log "7/14 nvm (bootstrapped per user on first login)"
# ============================================================
rm -rf /opt/nvm
git clone --depth 1 https://github.com/nvm-sh/nvm.git /opt/nvm
cat > /etc/profile.d/nvm.sh <<'EOF'
# nvm: copied to ~/.nvm on first login so each user manages own versions
export NVM_DIR="$HOME/.nvm"
if [ -d /opt/nvm ] && [ ! -d "$NVM_DIR" ]; then cp -a /opt/nvm "$NVM_DIR"; fi
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
EOF
chmod 644 /etc/profile.d/nvm.sh

# ============================================================
log "8/14 zsh + oh-my-zsh (default shell for users)"
# ============================================================
git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh.git /etc/skel/.oh-my-zsh || true
cat > /etc/skel/.zshrc <<'EOF'
# ---- deepin-dev-iso default zsh config ----
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"
plugins=(git docker node npm command-not-found)
source "$ZSH/oh-my-zsh.sh"

# Dev tool paths (shared installs from the custom ISO)
export PATH="$PATH:/usr/local/go/bin:/opt/nodejs/bin"
export RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo
export PATH="/opt/cargo/bin:$PATH"
# For per-user cargo installs, uncomment:
# export CARGO_HOME="$HOME/.cargo" RUSTUP_HOME="$HOME/.rustup"

# Aliases
alias ll='ls -alF' la='ls -A' gs='git status' gd='git diff' code=code

# nvm (same bootstrap as /etc/profile.d/nvm.sh)
export NVM_DIR="$HOME/.nvm"
if [ -d /opt/nvm ] && [ ! -d "$NVM_DIR" ]; then cp -a /opt/nvm "$NVM_DIR"; fi
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
EOF
chmod 644 /etc/skel/.zshrc
# fcitx5: enable US keyboard + Pinyin out of the box
mkdir -p /etc/skel/.config/fcitx5
cat > /etc/skel/.config/fcitx5/profile <<'EOF'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=pinyin

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=pinyin
Layout=

[GroupOrder]
0=Default
EOF
chmod 644 /etc/skel/.config/fcitx5/profile
# Make zsh the default for new users and for existing ones
sed -i 's|^DSHELL=.*|DSHELL=/bin/zsh|' /etc/default/useradd 2>/dev/null || true
for u in ${REAL_USERS}; do
  chsh -s /bin/zsh "${u}" 2>/dev/null || true
  # deliver .zshrc + oh-my-zsh into an existing home directory
  if [ -d "/home/${u}" ] && [ ! -e "/home/${u}/.zshrc" ]; then
    cp /etc/skel/.zshrc "/home/${u}/.zshrc"
    cp -a /etc/skel/.oh-my-zsh "/home/${u}/" 2>/dev/null || true
    chown -R "${u}:${u}" "/home/${u}/.zshrc" "/home/${u}/.oh-my-zsh" 2>/dev/null || true
  fi
done

# ============================================================
log "9/14 Docker: enable service, add users to docker group"
# ============================================================
systemctl enable docker.service 2>/dev/null || true
getent group docker >/dev/null || groupadd docker
for u in ${REAL_USERS}; do usermod -aG docker "${u}" 2>/dev/null || true; done

# ============================================================
log "10/14 Rust (stable, shared toolchain in /opt)"
# ============================================================
export RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo
rm -rf /opt/rustup /opt/cargo
curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path
unset RUSTUP_HOME CARGO_HOME
cat > /etc/profile.d/rust.sh <<'EOF'
export RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo
export PATH="/opt/cargo/bin:$PATH"
EOF
chmod -R a+rX /opt/rustup /opt/cargo 2>/dev/null || true
chmod 644 /etc/profile.d/rust.sh

# ============================================================
log "11/14 Go (latest stable -> /usr/local/go)"
# ============================================================
GO_VER="$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1)"
echo "  ${GO_VER}"
curl -fL --retry 3 -o /tmp/go.tgz "https://go.dev/dl/${GO_VER}.linux-${GO_ARCH}.tar.gz"
rm -rf /usr/local/go && tar -C /usr/local -xzf /tmp/go.tgz && rm -f /tmp/go.tgz
cat > /etc/profile.d/go.sh <<'EOF'
export PATH="$PATH:/usr/local/go/bin"
EOF
chmod 644 /etc/profile.d/go.sh

# ============================================================
log "12/14 Antigravity (CLI + standalone IDE)"
# ============================================================
# CLI binary 'agy' — official bootstrapper into a shared bin dir
curl -fsSL https://antigravity.google/cli/install.sh | bash -s -- -d /usr/local/bin \
  || warn "Antigravity CLI install failed"

# Standalone IDE — resolve the official tarball from the download page
# (Google publishes direct storage.googleapis / edgedl URLs in the page HTML)
install_antigravity_ide() {
  local plat="${AG_PLAT}"
  local html_file url ver bin
  html_file="$(mktemp)"
  curl -fsSL --compressed --retry 3 -o "${html_file}" "https://antigravity.google/download"
  set +e
  read -r ver url <<< "$(python3 - "${html_file}" "${plat}" <<'PY'
import html, re, sys
from urllib.parse import unquote
t = html.unescape(open(sys.argv[1], errors='replace').read()).replace('\\/', '/')
p = sys.argv[2]
pats = [r'https?://[^"\'\s<>)]*/' + re.escape(p) + r'/(?:Antigravity%20IDE|Antigravity\+IDE|Antigravity IDE)\.tar\.gz']
for pat in pats:
    ms = re.findall(pat, t)
    if ms:
        u = unquote(ms[-1]); v = 'unknown'
        for m2 in (r'/antigravity-hub/([^/]+)/', r'/stable/([^/]+)/', r'/(\d+\.\d+\.\d+(?:-[^/]+)?)/'):
            mm = re.search(m2, u)
            if mm: v = mm.group(1).split('-', 1)[0]; break
        print(v, u); sys.exit(0)
sys.exit(1)
PY
)"
  set -e
  [ -n "${url:-}" ] || { warn "No Antigravity IDE tarball found for ${plat}"; return 1; }
  echo "  Antigravity IDE ${ver}"
  curl -fL --retry 3 -o /tmp/antigravity-ide.tar.gz "${url}"
  rm -rf /opt/antigravity-ide && mkdir -p /opt/antigravity-ide
  tar -xzf /tmp/antigravity-ide.tar.gz -C /opt/antigravity-ide --strip-components=1 && rm -f /tmp/antigravity-ide.tar.gz
  bin="$(find /opt/antigravity-ide -maxdepth 1 -type f -executable -name 'antigravity*' | head -1)"
  [ -n "${bin}" ] || bin="$(find /opt/antigravity-ide -maxdepth 1 -type f -executable | head -1)"
  [ -n "${bin}" ] || { warn "IDE binary not found after extraction"; return 1; }
  cat > /usr/share/applications/antigravity-ide.desktop <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Antigravity IDE
Comment=Google agentic development IDE
Exec=${bin} %F
Path=/opt/antigravity-ide
Icon=/opt/antigravity-ide/resources/app/resources/linux/code.png
Terminal=false
Categories=Development;IDE;
StartupNotify=true
EOF
  chmod +x /usr/share/applications/antigravity-ide.desktop
  echo "  installed -> ${bin}"
}
install_antigravity_ide || warn "Antigravity IDE skipped — see README for the one-line manual install"

# ============================================================
log "13/14 AI Chinese Tutor (learn Chinese with AI — Gemini powered)"
# ============================================================
rm -rf "${TUTOR_DIR}" && mkdir -p "${TUTOR_DIR}"
if [ -f /root/app/ai_chinese_tutor.py ]; then
  cp /root/app/ai_chinese_tutor.py "${TUTOR_DIR}/app.py"
else
  echo "ERROR: /root/app/ai_chinese_tutor.py missing (only when run outside build.sh); expected ${SCRIPT_DIR}" >&2
  cp "${SCRIPT_DIR}/app/ai_chinese_tutor.py" "${TUTOR_DIR}/app.py" 2>/dev/null \
    || { warn "tutor app source not found — skipped"; cp /dev/null "${TUTOR_DIR}/.skip"; }
fi
if [ ! -f "${TUTOR_DIR}/.skip" ]; then
  python3 -m venv "${TUTOR_DIR}/.venv"
  "${TUTOR_DIR}/.venv/bin/pip" install --quiet flask requests
  sed -e "s|@@TUTOR_DIR@@|${TUTOR_DIR}|g" -e "s|@@TUTOR_PORT@@|${TUTOR_PORT}|g" \
      -e "s|@@MODEL@@|${TUTOR_MODEL_DEFAULT}|g" < /root/app/run.sh > "${TUTOR_DIR}/run.sh" \
    || sed -e "s|@@TUTOR_DIR@@|${TUTOR_DIR}|g" -e "s|@@TUTOR_PORT@@|${TUTOR_PORT}|g" \
           -e "s|@@MODEL@@|${TUTOR_MODEL_DEFAULT}|g" \
           < "${SCRIPT_DIR}/app/run.sh" > "${TUTOR_DIR}/run.sh"
  chmod +x "${TUTOR_DIR}/run.sh"
  sed -e "s|@@TUTOR_PORT@@|${TUTOR_PORT}|g" < /root/app/ai-chinese-tutor.desktop \
    > /usr/share/applications/ai-chinese-tutor.desktop 2>/dev/null \
    || sed -e "s|@@TUTOR_PORT@@|${TUTOR_PORT}|g" < "${SCRIPT_DIR}/app/ai-chinese-tutor.desktop" \
       > /usr/share/applications/ai-chinese-tutor.desktop
  chmod 644 /usr/share/applications/ai-chinese-tutor.desktop
fi
rm -rf /root/app

# ============================================================
log "14/14 Cleanup (shrinks the final ISO)"
# ============================================================
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /var/cache/apt/archives/*.deb
find /var/log -type f -name '*.log' -exec truncate -s 0 {} \; 2>/dev/null || true
rm -rf /root/.cache /root/.npm /root/.cargo /root/.rustup 2>/dev/null || true

log "chroot-setup finished."
