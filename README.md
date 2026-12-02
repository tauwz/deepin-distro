## deepin-dev-iso

**A custom deepin 25.x developer ISO — AI coding stack, English UI, Chinese input, and a built-in AI Chinese tutor.**

[![deepin](https://img.shields.io/badge/deepin-25.3.0-blueviolet)](https://www.deepin.org/en)
[![platform](https://img.shields.io/badge/platform-Debian%20%7C%20Ubuntu%20%7C%20deepin-blue)](#requirements)
[![shell](https://img.shields.io/badge/made%20with-Bash-4EAA25?logo=gnu-bash&logoColor=white)](build.sh)
[![license](https://img.shields.io/badge/license-MIT-green)](#license)
[![build](https://img.shields.io/badge/build-local%20root%20host-orange)](#build-the-iso)

*One script turns the official deepin ISO into your ideal Linux dev workstation.*

</div>

---

## Table of contents

- [What's baked in](#whats-baked-in)
- [How it works](#how-it-works)
- [Requirements](#requirements)
- [Build the ISO](#build-the-iso)
- [Test in a VM](#test-in-a-vm)
- [Already installed deepin? Skip the remaster](#already-installed-deepin-skip-the-remaster)
- [First-run notes](#first-run-notes)
- [The AI Chinese Tutor](#the-ai-chinese-tutor)
- [Customizing](#customizing)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Project structure](#project-structure)
- [Acknowledgments](#acknowledgments)
- [License](#license)

## What's baked in

| Tool | Install method | Notes |
|---|---|---|
| **deepin 25.3.0** (DDE) | base image | English (`en_US.UTF-8`) default, `zh_CN` locale kept |
| **Visual Studio Code** | official `.deb`, latest stable | |
| **Antigravity** (Google) | official CLI (`agy`) + standalone IDE tarball | IDE URL auto-resolved from the official download page; sign in with a Google account on first launch |
| **OpenCode** | `npm i -g opencode-ai@latest` | terminal AI coding agent |
| **Gemini CLI** | `npm i -g @google/gemini-cli` | free tier |
| **Node.js LTS 22.x** | official tarball → `/opt/nodejs`, symlinked to `/usr/local/bin` | |
| **nvm** | cloned to `/opt/nvm`, copied to `~/.nvm` on first login | per-user version switching |
| **Python 3** | `python3-full` + `pip` + `venv` (system) | |
| **Rust (stable)** | rustup, shared toolchain in `/opt/rustup` + `/opt/cargo` | |
| **Go** | latest stable → `/usr/local/go` | |
| **Docker** | `docker.io`, service enabled, users in `docker` group | |
| **GitHub CLI** | official apt repo | |
| **Dev CLI kit** | git, htop, tmux, ripgrep, fd-find, fzf, jq, vim, neovim, build-essential, cmake, openssh-client | |
| **zsh + oh-my-zsh** | default shell, dev-oriented `.zshrc` | |
| **fcitx5 + Pinyin** | `fcitx5-chinese-addons`, US keyboard + Pinyin pre-configured | toggle with <kbd>Ctrl</kbd>+<kbd>Space</kbd> |
| **AI Chinese Tutor** | custom Flask app → `/opt/ai-chinese-tutor`, menu entry | see [below](#the-ai-chinese-tutor) |

## How it works

```mermaid
flowchart TD
    A[Official deepin 25.3.0 ISO<br/>~7.2 GB] -->|download + SHA256 verify| B[xorriso osirrox extract<br/>no loop mount needed]
    B --> C[capture El Torito / hybrid<br/>boot options + volume label]
    C --> D[unpack live squashfs<br/>compression auto-detected]
    D --> E[chroot with /dev /proc /sys<br/>chroot-setup.sh installs the stack]
    E --> F[repack squashfs<br/>original compression reused]
    F --> G[xorriso -as mkisofs<br/>rebuilt with captured boot config]
    G --> H[deepin-25.3.0-dev-amd64.iso<br/>+ .sha256]
```

## Requirements

- A **Debian / Ubuntu / deepin** machine (or VM) where you have **root**
- ~**30 GB** free disk space
- ~**1 hour** (mostly `mksquashfs`)
- One-time install of the build tools:

```bash
sudo apt-get install -y xorriso squashfs-tools curl wget rsync
```

## Build the ISO

```bash
git clone https://github.com/YOUR_USERNAME/deepin-dev-iso.git
cd deepin-dev-iso
sudo ./build.sh          # workdir defaults to ./work
```

Or point the workdir at a bigger disk:

```bash
sudo ./build.sh /mnt/big/work
```

Output:

```
output/deepin-25.3.0-dev-amd64.iso
output/deepin-25.3.0-dev-amd64.iso.sha256
```

The build is restartable — the base ISO download is skipped/resumed if it
already exists, and every download URL is verified live at build time.

## Test in a VM

Before flashing a USB stick, boot it in QEMU:

```bash
qemu-system-x86_64 -enable-kvm -m 8G -smp 4 \
  -device virtio-vga-gl -display gtk,gl=on \
  -drive file=output/deepin-25.3.0-dev-amd64.iso,media=cdrom
```

> [!IMPORTANT]
> The **live session runs from RAM** — first boot feels slow with this much
> software. **Install to disk** for daily use.

## Already installed deepin? Skip the remaster

`chroot-setup.sh` is idempotent and doubles as a plain post-install script:

```bash
sudo ./chroot-setup.sh
```

## First-run notes

| Tool | What to do |
|---|---|
| **Gemini API key** (free) | Get one at [aistudio.google.com/apikey](https://aistudio.google.com/apikey) — needed by the AI Chinese Tutor (paste into its header) and optionally Gemini CLI (`gemini` → sign in with Google instead) |
| **OpenCode** | Run `opencode` inside a project directory and log in on first use |
| **Antigravity** | Launch *Antigravity IDE* from the app grid; sign in with a Google account. `agy` is the terminal CLI |
| **Pinyin** | <kbd>Ctrl</kbd>+<kbd>Space</kbd> or the tray icon toggles Chinese input |

> [!NOTE]
> Auto-updates of baked-in tools are not configured. Rerun `chroot-setup.sh`
> (or rebuild) to refresh versions.

## The AI Chinese Tutor

A small, self-contained app for learning Chinese with AI — installed as a
desktop entry under **Education → AI Chinese Tutor**.

- Conversational tutor that always answers with **汉字 → pīnyīn → English → vocabulary note**
- Four practice modes: **free chat**, **sentence building**, **HSK vocab drill**, **graded reading**
- Level selector: HSK 1–2 through HSK 5–6
- Uses your own Gemini API key, stored in your browser's localStorage only —
  requests go directly to Google, nowhere else
- Runs locally at `http://127.0.0.1:8123` (Flask + system Python venv)

## Customizing

Everything lives in [`config.sh`](config.sh):

- `DEEPIN_VER` / `DEEPIN_ISO_URL` — base image version
- `APT_PACKAGES` — extra apt packages to bake in
- `NODE_LTS_MAJOR` — Node.js LTS line (default `22`)
- `NPM_GLOBALS` — global npm packages (default: opencode + Gemini CLI)
- `TUTOR_PORT` / `TUTOR_MODEL_DEFAULT` — AI tutor settings

To add your own apps: drop files into [`app/`](app/) and extend
[`chroot-setup.sh`](chroot-setup.sh).

## Troubleshooting

<details>
<summary><b>Build fails at "ISO rebuild failed"</b></summary>

Requires `xorriso >= 1.4.8` (for `-report_el_torito as_mkisofs`). Check with
`xorriso --version`, then rerun.
</details>

<details>
<summary><b>Antigravity IDE step is skipped</b></summary>

The build continues without it by design — Google sometimes changes the
download page structure. Re-run the resolver manually inside the chroot, or
install from <a href="https://antigravity.google/download">antigravity.google/download</a>
afterwards. The CLI (`agy`) is unaffected.
</details>

<details>
<summary><b>Live session is slow / runs out of RAM</b></summary>

Expected: the whole desktop plus the dev stack runs from RAM in live mode.
Use at least 8 GB RAM for testing, or install to disk.
</details>

<details>
<summary><b>Newer deepin release breaks the build</b></summary>

Scripts locate the squashfs and boot config dynamically, so minor layout
changes are absorbed automatically. For bigger changes, check the
<a href="#how-it-works">pipeline steps</a> against the new ISO layout.
</details>

## FAQ

<details>
<summary><b>Why remaster instead of an installer script?</b></summary>

Both are supported — `chroot-setup.sh` works on an installed system. The
remaster gives you a bootable ISO where everything is present before the
first login, which is handy for demo machines, offline environments, and
quick VM resets.
</details>

<details>
<summary><b>Is the ISO safe to share?</b></summary>

It contains only public software and no keys or accounts. API keys are
entered at runtime and never baked in.
</details>

<details>
<summary><b>ARM64 support?</b></summary>

deepin publishes ARM64 images and the scripts resolve per-architecture
URLs (Node, Go, VS Code, Antigravity, gh). x86-64 is the primary tested
target.
</details>

## Project structure

```
deepin-dev-iso/
├── config.sh              # all versions, packages and settings
├── build.sh               # remaster pipeline (run as root)
├── chroot-setup.sh        # dev stack installer (chroot or post-install)
├── app/
│   ├── ai_chinese_tutor.py   # Gemini-powered Chinese tutor (Flask)
│   ├── run.sh                # launcher: starts server + opens browser
│   └── ai-chinese-tutor.desktop
├── output/                # built ISO + checksum (created by build.sh)
└── work/                  # scratch space (created by build.sh)
```

## Acknowledgments

- [deepin](https://www.deepin.org/en) — the base distribution
- [Google Antigravity](https://antigravity.google) — agentic IDE and CLI
- [OpenCode](https://opencode.ai) — terminal AI coding agent
- [Gemini CLI](https://github.com/google-gemini/gemini-cli)
- [VS Code](https://code.visualstudio.com), [nvm](https://github.com/nvm-sh/nvm),
  [oh-my-zsh](https://github.com/ohmyzsh/ohmyzsh),
  [rustup](https://rustup.rs), [Go](https://go.dev)

## License

Released under the [MIT License](LICENSE). All bundled third-party tools
keep their own licenses.

---

<div align="center">
<sub>Built with a single bash script. Star the repo if it saved you an afternoon.</sub>
</div>
