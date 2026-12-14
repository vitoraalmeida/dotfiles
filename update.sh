#!/bin/sh
set -eu

DOTFILES="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
HOME="${HOME:?}"

sync_dir() {
    SRC="$1"
    DEST="$2"
    shift 2

    [ -d "$SRC" ] || return 0

    mkdir -p "$(dirname "$DEST")"
    TEMP_DEST="$(mktemp -d "$(dirname "$DEST")/.sync.XXXXXX")"

    # -L: desreferencia symlinks (Stow cria links no $HOME, inclusive os
    # próprios diretórios de config; sem -L o find não os atravessa).
    find -L "$SRC" -mindepth 1 -maxdepth 1 | while IFS= read -r ITEM; do
        NAME="$(basename "$ITEM")"

        for EXCLUDE in "$@"; do
            [ "$NAME" = "$EXCLUDE" ] && continue 2
        done

        cp -aL "$ITEM" "$TEMP_DEST"/ 2>/dev/null || true
    done

    rm -rf "$DEST"
    mv "$TEMP_DEST" "$DEST"
}

# ~/.local/bin mistura nossos scripts (symlinks do Stow) com entry points
# gerados por pip/pipx e binários baixados. Sincroniza só os nomes que já
# existem no repo — para versionar um script novo, copie-o para cá antes.
sync_scripts() {
    SRC_DIR="$HOME/.local/bin"
    DEST_DIR="$DOTFILES/scripts/.local/bin"

    [ -d "$SRC_DIR" ] && [ -d "$DEST_DIR" ] || return 0

    TEMP_DEST="$(mktemp -d "$(dirname "$DEST_DIR")/.sync.XXXXXX")"

    find "$DEST_DIR" -mindepth 1 -maxdepth 1 -type f | while IFS= read -r ITEM; do
        NAME="$(basename "$ITEM")"
        SRC_ITEM="$SRC_DIR/$NAME"

        [ -e "$SRC_ITEM" ] || continue
        cp -aL "$SRC_ITEM" "$TEMP_DEST"/ 2>/dev/null || true
    done

    rm -rf "$DEST_DIR"
    mv "$TEMP_DEST" "$DEST_DIR"
}

sync_dir "$HOME/.config/niri" \
         "$DOTFILES/niri/.config/niri"

sync_dir "$HOME/.config/noctalia" \
         "$DOTFILES/noctalia/.config/noctalia"

sync_dir "$HOME/.config/alacritty" \
         "$DOTFILES/alacritty/.config/alacritty"

sync_dir "$HOME/.config/nvim" \
         "$DOTFILES/nvim/.config/nvim"

sync_dir "$HOME/.config/gtk-3.0" \
         "$DOTFILES/gtk/.config/gtk-3.0"

sync_dir "$HOME/.config/gtk-4.0" \
         "$DOTFILES/gtk/.config/gtk-4.0"

sync_dir "$HOME/.config/fontconfig" \
         "$DOTFILES/fontconfig/.config/fontconfig"

sync_dir "$HOME/.config/pipewire" \
         "$DOTFILES/pipewire/.config/pipewire"

sync_dir "$HOME/.config/ghostty" \
         "$DOTFILES/ghostty/.config/ghostty"

sync_scripts

# mimeapps.list é específico da máquina e mutável; não versionar.
sync_dir "$HOME/.local/share/applications" \
         "$DOTFILES/applications/.local/share/applications" \
         mimeapps.list

# Quando gerenciado pelo Stow, ~/.profile já É o arquivo do repo — nada a copiar.
if [ -f "$HOME/.profile" ] && [ ! -L "$HOME/.profile" ]; then
    cp -a "$HOME/.profile" "$DOTFILES/shell/.profile"
fi

if [ -f "$HOME/.local/state/noctalia/settings.toml" ]; then
    mkdir -p "$DOTFILES/snapshots/noctalia-state"
    cp -a \
        "$HOME/.local/state/noctalia/settings.toml" \
        "$DOTFILES/snapshots/noctalia-state/settings.toml"
    # O snapshot não pode versionar o $HOME real (contém o username):
    # o install.sh expande __HOME__ de volta ao restaurar.
    sed -i "s|$HOME|__HOME__|g" \
        "$DOTFILES/snapshots/noctalia-state/settings.toml"
fi

if command -v dconf >/dev/null 2>&1; then
    dconf dump /org/gnome/desktop/interface/ \
        > "$DOTFILES/dconf/gnome-interface.ini"
fi

PACKAGE_LIST="$(mktemp)"
if command -v xbps-query >/dev/null 2>&1 &&
   xbps-query -m > "$PACKAGE_LIST" 2>/dev/null
then
    sort "$PACKAGE_LIST" > "$DOTFILES/packages/xbps-manual.txt"
else
    echo "AVISO: não foi possível atualizar a lista de pacotes XBPS." >&2
fi
rm -f "$PACKAGE_LIST"

if command -v flatpak >/dev/null 2>&1; then
    PACKAGE_LIST="$(mktemp)"
    if flatpak list --app --columns=application > "$PACKAGE_LIST" 2>/dev/null; then
        sort "$PACKAGE_LIST" > "$DOTFILES/packages/flatpak-apps.txt"
    else
        echo "AVISO: não foi possível atualizar a lista de aplicativos Flatpak." >&2
    fi
    rm -f "$PACKAGE_LIST"
fi

echo "Snapshot atualizado."
echo
git -C "$DOTFILES" status --short
