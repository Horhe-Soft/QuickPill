#!/usr/bin/env bash

# Очищаем экран
clear

# Определение сервиса (systemd или init-скрипт)
if systemctl is-active --quiet zapret2 2>/dev/null; then
    STATUS="\e[32m● АКТИВЕН (Running)\e[0m"
else
    STATUS="\e[31m○ ОСТАНОВЛЕН (Stopped)\e[0m"
fi

echo -e "\e[1;34m╔══════════════════════════════════════╗\e[0m"
echo -e "\e[1;34m║           УПРАВЛЕНИЕ ZAPRET2         ║\e[0m"
echo -e "\e[1;34m╚══════════════════════════════════════╝\e[0m"
echo -e " Статус: $STATUS"
echo ""
echo -e " \e[1m[1]\e[0m Запустить (Start)"
echo -e " \e[1m[2]\e[0m Остановить (Stop)"
echo -e " \e[1m[3]\e[0m Перезапустить (Restart)"
echo -e " \e[1m[q]\e[0m Выход"
echo ""

# Читаем ровно 1 символ без ожидания нажатия Enter
read -n 1 -r -p "Выберите действие [1-3 / q]: " KEY
echo ""

case "$KEY" in
    1)
        echo "Запуск..."
        sudo systemctl start zapret2
        ;;
    2)
        echo "Остановка..."
        sudo systemctl stop zapret2
        ;;
    3)
        echo "Перезапуск..."
        sudo systemctl restart zapret2
        ;;
    q)
        exit 0
        ;;
    *)
        echo "Неизвестный код!"
        exit 1
        ;;
esac
