#!/usr/bin/env bash

# Список важных пакетов через |
IMPORTANT_PKGS="linux|linux-headers|systemd|hyprland|quickshell|kitty"

# Цвета для вывода (опционально)
BOLD="\033[1m"
YELLOW="\033[1;33m"
CYAN="\033[1;36m"
RESET="\033[0m"

echo -e "${YELLOW}${BOLD}ВАЖНЫЕ ОБНОВЛЕНИЯ:${RESET}\n"

# Получаем список один раз
UPDATES=$(checkupdates)

if [ -z "$UPDATES" ]; then
    echo "Система уже полностью обновлена"
    echo ""
    read -n 1 -r -p "Нажмите любую кнопку чтобы закрыть..."
    exit 0
fi

# Фильтруем важные пакеты
IMPORTANT_MATCHES=$(echo "$UPDATES" | grep -E "^(${IMPORTANT_PKGS}) ")

if [ -n "$IMPORTANT_MATCHES" ]; then
    echo "$IMPORTANT_MATCHES"
else
    echo "Нет критических обновлений."
fi

echo -e "\n${CYAN}${BOLD}ВСЕ ОБНОВЛЕНИЯ ($(echo "$UPDATES" | wc -l)):${RESET}\n"
echo "$UPDATES"

echo ""
read -n 1 -r -p "Нажмите Y/y чтобы начать обновление: " KEY

case "$KEY" in
    Y|y)
        echo "Продолжайте в открывшемся окне..."
        kitty --title 'Pacman Updates' $SHELL -c "sudo pacman -Syu"
        exit 0
        ;;
    *)
        exit 0
        ;;
esac
