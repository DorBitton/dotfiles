#!/usr/bin/env bash
# ==============================================================================
# Sovereign 2026 Environment Installer for Ubuntu / Debian / WSL
# ==============================================================================
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_BIN="$HOME/.local/bin"
mkdir -p "$LOCAL_BIN" "$HOME/bin" "$HOME/go/bin" "$HOME/.config/alacritty" "$HOME/.claude" "$HOME/.gemini/config"

echo "============================================================"
echo " 🚀 Setting up Sovereign 2026 CLI Environment"
echo "============================================================"

# ------------------------------------------------------------------------------
# 1. Install System Packages via APT
# ------------------------------------------------------------------------------
if command -v apt-get &>/dev/null; then
    echo "📦 [1/6] Installing system packages via apt..."
    sudo apt-get update -y
    sudo apt-get install -y \
        curl wget git tmux neovim fzf ripgrep fd-find bat eza btop \
        xclip wl-clipboard w3m w3m-img golang-go nodejs npm alacritty \
        starship zoxide atuin unzip
fi

# Fix Debian/Ubuntu binary name aliases for bat and fd
[ -x /usr/bin/batcat ] && ln -sf /usr/bin/batcat "$LOCAL_BIN/bat"
[ -x /usr/bin/fdfind ] && ln -sf /usr/bin/fdfind "$LOCAL_BIN/fd"

# ------------------------------------------------------------------------------
# 2. Install Standalone CLI Tools (DevPod, Chezmoi, GitHub CLI)
# ------------------------------------------------------------------------------
echo "🛠️  [2/6] Installing CLI tools to $LOCAL_BIN..."

# chezmoi
if ! command -v chezmoi &>/dev/null && [ ! -f "$LOCAL_BIN/chezmoi" ]; then
    echo "  -> Installing chezmoi..."
    sh -c "$(curl -fsLS get.chezmoi.io)" -- -b "$LOCAL_BIN"
fi

# devpod
if ! command -v devpod &>/dev/null && [ ! -f "$LOCAL_BIN/devpod" ]; then
    echo "  -> Installing devpod..."
    curl -fsSL "https://github.com/loft-sh/devpod/releases/latest/download/devpod-linux-amd64" -o "$LOCAL_BIN/devpod"
    chmod +x "$LOCAL_BIN/devpod"
fi

# gh (GitHub CLI)
if ! command -v gh &>/dev/null && [ ! -f "$LOCAL_BIN/gh" ]; then
    echo "  -> Installing GitHub CLI (gh)..."
    GH_VER=$(curl -s "https://api.github.com/repos/cli/cli/releases/latest" | grep -Po '"tag_name": "v\K[^"]*')
    if [ -n "$GH_VER" ]; then
        curl -fsSL "https://github.com/cli/cli/releases/download/v${GH_VER}/gh_${GH_VER}_linux_amd64.tar.gz" | tar -xz -C /tmp
        mv "/tmp/gh_${GH_VER}_linux_amd64/bin/gh" "$LOCAL_BIN/"
        rm -rf "/tmp/gh_${GH_VER}_linux_amd64"
    fi
fi

# btop (if not installed via apt)
if ! command -v btop &>/dev/null && [ ! -f "$LOCAL_BIN/btop" ]; then
    echo "  -> Installing btop..."
    BTOP_VER=$(curl -s "https://api.github.com/repos/aristocratos/btop/releases/latest" | grep -Po '"tag_name": "v\K[^"]*')
    if [ -n "$BTOP_VER" ]; then
        curl -fsSL "https://github.com/aristocratos/btop/releases/download/v${BTOP_VER}/btop-x86_64-unknown-linux-musl.tar.gz" | tar -xz -C /tmp
        mv /tmp/btop/bin/btop "$LOCAL_BIN/"
        rm -rf /tmp/btop
    fi
fi

# bash-preexec (atuin needs it to record bash history)
if [ ! -f "$HOME/.bash-preexec.sh" ]; then
    echo "  -> Installing bash-preexec..."
    curl -fsSL "https://raw.githubusercontent.com/rcaloras/bash-preexec/master/bash-preexec.sh" -o "$HOME/.bash-preexec.sh"
fi

# tmux plugins for session save & restore
for plugin in tmux-resurrect tmux-continuum; do
    if [ ! -d "$HOME/.tmux/plugins/$plugin" ]; then
        echo "  -> Installing $plugin..."
        git clone --depth 1 "https://github.com/tmux-plugins/$plugin" "$HOME/.tmux/plugins/$plugin"
    fi
done

# ------------------------------------------------------------------------------
# 2b. Kubernetes & IaC Tools (kubectl, terraform, helm, k9s, kubectx/kubens, stern, k3d, tflint)
# ------------------------------------------------------------------------------
echo "☸️  [2/6] Installing Kubernetes & IaC tools to $LOCAL_BIN..."

gh_latest() { curl -fsSL "https://api.github.com/repos/$1/releases/latest" | grep -Po '"tag_name": "\K[^"]*'; }
missing() { ! command -v "$1" &>/dev/null && [ ! -f "$LOCAL_BIN/$1" ]; }

if missing kubectl; then
    echo "  -> Installing kubectl..."
    KUBECTL_VER=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
    curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VER}/bin/linux/amd64/kubectl" -o "$LOCAL_BIN/kubectl"
    chmod +x "$LOCAL_BIN/kubectl"
fi

if missing terraform; then
    echo "  -> Installing terraform..."
    TF_VER=$(curl -fsSL https://checkpoint-api.hashicorp.com/v1/check/terraform | grep -Po '"current_version":"\K[^"]*')
    curl -fsSL "https://releases.hashicorp.com/terraform/${TF_VER}/terraform_${TF_VER}_linux_amd64.zip" -o /tmp/terraform.zip
    unzip -oq /tmp/terraform.zip terraform -d "$LOCAL_BIN" && rm /tmp/terraform.zip
fi

if missing helm; then
    echo "  -> Installing helm..."
    HELM_VER=$(gh_latest helm/helm)
    curl -fsSL "https://get.helm.sh/helm-${HELM_VER}-linux-amd64.tar.gz" | tar -xz -C /tmp linux-amd64/helm
    mv /tmp/linux-amd64/helm "$LOCAL_BIN/" && rm -rf /tmp/linux-amd64
fi

if missing k9s; then
    echo "  -> Installing k9s..."
    K9S_VER=$(gh_latest derailed/k9s)
    curl -fsSL "https://github.com/derailed/k9s/releases/download/${K9S_VER}/k9s_Linux_amd64.tar.gz" | tar -xz -C "$LOCAL_BIN" k9s
fi

for tool in kubectx kubens; do
    if missing "$tool"; then
        echo "  -> Installing $tool..."
        KCTX_VER=$(gh_latest ahmetb/kubectx)
        curl -fsSL "https://github.com/ahmetb/kubectx/releases/download/${KCTX_VER}/${tool}_${KCTX_VER}_linux_x86_64.tar.gz" | tar -xz -C "$LOCAL_BIN" "$tool"
    fi
done

if missing stern; then
    echo "  -> Installing stern..."
    STERN_VER=$(gh_latest stern/stern)
    curl -fsSL "https://github.com/stern/stern/releases/download/${STERN_VER}/stern_${STERN_VER#v}_linux_amd64.tar.gz" | tar -xz -C "$LOCAL_BIN" stern
fi

if missing k3d; then
    echo "  -> Installing k3d..."
    K3D_VER=$(gh_latest k3d-io/k3d)
    curl -fsSL "https://github.com/k3d-io/k3d/releases/download/${K3D_VER}/k3d-linux-amd64" -o "$LOCAL_BIN/k3d"
    chmod +x "$LOCAL_BIN/k3d"
fi

if missing tflint; then
    echo "  -> Installing tflint..."
    TFLINT_VER=$(gh_latest terraform-linters/tflint)
    curl -fsSL "https://github.com/terraform-linters/tflint/releases/download/${TFLINT_VER}/tflint_linux_amd64.zip" -o /tmp/tflint.zip
    unzip -oq /tmp/tflint.zip tflint -d "$LOCAL_BIN" && rm /tmp/tflint.zip
fi

# ------------------------------------------------------------------------------
# 3. Configure DevPod Docker Provider
# ------------------------------------------------------------------------------
echo "🐳 [3/6] Configuring DevPod..."
if command -v devpod &>/dev/null || [ -f "$LOCAL_BIN/devpod" ]; then
    "$LOCAL_BIN/devpod" provider add docker 2>/dev/null || true
    "$LOCAL_BIN/devpod" provider use docker 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# 4. Link Dotfiles & Configurations
# ------------------------------------------------------------------------------
echo "🔗 [4/6] Linking configuration files..."

# Backup existing files if they are not symlinks
backup_if_exists() {
    local target="$1"
    if [ -f "$target" ] && [ ! -L "$target" ]; then
        mv "$target" "${target}.bak.$(date +%s)"
    fi
}

backup_if_exists "$HOME/.bashrc"
ln -sf "$DOTFILES_DIR/bash/.bashrc" "$HOME/.bashrc"

backup_if_exists "$HOME/.bash_aliases"
ln -sf "$DOTFILES_DIR/bash/.bash_aliases" "$HOME/.bash_aliases"

backup_if_exists "$HOME/.tmux.conf"
ln -sf "$DOTFILES_DIR/tmux/.tmux.conf" "$HOME/.tmux.conf"

backup_if_exists "$HOME/.config/alacritty/alacritty.toml"
ln -sf "$DOTFILES_DIR/alacritty/alacritty.toml" "$HOME/.config/alacritty/alacritty.toml"

backup_if_exists "$HOME/.config/starship.toml"
ln -sf "$DOTFILES_DIR/starship/starship.toml" "$HOME/.config/starship.toml"

# Link ask-ai
install -m 755 "$DOTFILES_DIR/bin/ask-ai" "$LOCAL_BIN/ask-ai"

# Link AI Agent Instructions (Claude Code & Gemini / Antigravity)
mkdir -p "$HOME/.claude" "$HOME/.gemini/config"
backup_if_exists "$HOME/.claude/CLAUDE.md"
ln -sf "$DOTFILES_DIR/ai/AGENTS.md" "$HOME/.claude/CLAUDE.md"
backup_if_exists "$HOME/.gemini/config/GEMINI.md"
ln -sf "$DOTFILES_DIR/ai/AGENTS.md" "$HOME/.gemini/config/GEMINI.md"
backup_if_exists "$HOME/.gemini/config/AGENTS.md"
ln -sf "$DOTFILES_DIR/ai/AGENTS.md" "$HOME/.gemini/config/AGENTS.md"

# ------------------------------------------------------------------------------
# 5. Setup Neovim (LazyVim)
# ------------------------------------------------------------------------------
echo "📝 [5/6] Setting up Neovim & LazyVim..."
# Symlink the whole config dir so edits made in Neovim land in this repo
if [ -d "$HOME/.config/nvim" ] && [ ! -L "$HOME/.config/nvim" ]; then
    mv "$HOME/.config/nvim" "$HOME/.config/nvim.bak.$(date +%s)"
fi
ln -sfn "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"

# ------------------------------------------------------------------------------
# 6. Default Shell Setup
# ------------------------------------------------------------------------------
echo "🐚 [6/6] Checking default login shell..."
if [ "$SHELL" != "/bin/bash" ] && command -v chsh &>/dev/null; then
    echo "  -> Setting default shell to /bin/bash (may prompt for password)..."
    chsh -s /bin/bash 2>/dev/null || echo "  -> Run 'chsh -s /bin/bash' to finish shell setup."
fi

echo "============================================================"
echo " ✅ Installation complete!"
echo " 💡 Reload shell with: source ~/.bashrc"
echo " 💡 Type 'help-all' to view available learning cheat sheets."
echo "============================================================"
