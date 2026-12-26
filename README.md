# My Dotfiles

Personal configuration files for development environment.

## Structure

```
.
── brew/          # Homebrew packages
── kitty/         # Kitty terminal config
── nvim/          # Neovim (LazyVim)
── rex/           # Rex terminal config
── tmux/          # Tmux config
── zshrc/         # Zsh config
── codebuddy/     # CodeBuddy statusline
── opencode/      # OpenCode multi-agent workflow (rules, precheck, base schema & sync)
── antigravity/   # Antigravity cross-harness rules
── utils/         # Utility scripts
```

## Components

### Kitty
Terminal emulator with themes (Dracula, Tokyo Night) and custom keymaps.

### Neovim
LazyVim-based setup with LSP, fuzzy finding, and UI enhancements.

### Rex
Rex terminal config in `rex/init.lua`. When lanegraph is installed (found via
`LANEGRAPH_BIN`, `PATH`, or common install locations), `Option+Command+G`
toggles a centered floating lanegraph pane in the current tab. Without
lanegraph installed, the config still loads cleanly and simply skips the
shortcut.

### Tmux
Mouse support, status bar styling, and Kitty-style split shortcuts (`d`/`D`).

### Zsh
Oh My Zsh with autosuggestions, pyenv, nvs (Node), Go, and SSH status bar integration.

### Homebrew
Run `brew bundle install --file=brew/Brewfile` to install packages.

### CodeBuddy Statusline
Real-time session stats with token usage, git info, and tool counts.

### OpenCode & Antigravity Multi-Agent Workflow
Dual-mode OpenCode setup (`chief` coordinator with stripped write/shell/search/MCP tools vs `build` solo mode, plus Depth-1 `headless-worker`, zero-token `precheck.sh`, and four-part delegation rules) synced safely without secrets or machine-specific providers/MCPs.

```bash
# Symlink rules/scripts and deep-merge opencode.base.json into ~/.config/opencode/opencode.json
bash ~/Personal/dotfiles/opencode/sync.sh
```

## Installation

```bash
# Backup existing configs
# mv ~/.config/kitty ~/.config/kitty.bak
# mv ~/.config/nvim ~/.config/nvim.bak
# mv ~/.config/tmux ~/.config/tmux.bak
# mv ~/.zshrc ~/.zshrc.bak

# Symlink configs
ln -s ~/dotfiles/kitty ~/.config/kitty
ln -s ~/dotfiles/nvim ~/.config/nvim
mkdir -p ~/.config/rex
ln -sfn ~/dotfiles/rex/init.lua ~/.config/rex/init.lua
ln -s ~/dotfiles/tmux/tmux.conf ~/.config/tmux/tmux.conf
chmod +x ~/dotfiles/codebuddy/statusline.sh

# Source zsh config directly from local ~/.zshrc (run inside the dotfiles repo; avoids symlink pollution by CLI installers)
printf '\nexport DOTFILES="%s"\n[[ -f "$DOTFILES/zshrc/zshrc.conf" ]] && source "$DOTFILES/zshrc/zshrc.conf"\n' "$PWD" >> ~/.zshrc
```

---

*For personal use. Feel free to take inspiration.*
