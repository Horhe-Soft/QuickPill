#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

WALLPAPER_DIR="${WALLPAPER_DIR:-$HOME/Pictures/.wallpapers}"
WALLPAPER_FILE=$(find "$WALLPAPER_DIR" -name "wallpaper.*")

hyprctl hyprpaper wallpaper ", $WALLPAPER_FILE, cover"
python "$SCRIPT_DIR/pic-to-theme.py" "$WALLPAPER_FILE" "$ROOT_DIR/Palette.js"

if killall quickshell && hyprctl dispatch "hl.dsp.exec_cmd('quickshell')"; then
    sleep 0.5
    notify-send -a "Стиль" "Обои и темы" "Цветовая палитра обновлена"
fi
