#!/usr/bin/env bash
# Погода для InfoPanel.qml.
#
# Вывод — одна строка, поля разделены «|» (в QML разбирается обычным split):
#   <температура>|<ощущается>|<описание>|<влажность>|<ветер>|<иконка>
# Пример: "-10°C|-17°C|Слабый снег|85%|18km/h|<глиф>"
#
# Данные кешируются ($XDG_CACHE_HOME/quickshell), потому что InfoPanel
# опрашивает скрипт по таймеру и иначе каждый раз ходил бы в wttr.in.
# В кеше хранятся только 5 полей от wttr.in — иконка подбирается при выводе.

set -uo pipefail

CITY="${WEATHER_CITY:-}" # указать, если нужен конкретный город
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
CACHE_FILE="$CACHE_DIR/weather$CITY.txt"
CACHE_TTL=600   # секунд: сколько отдавать кеш, не обращаясь в сеть
TIMEOUT=6       # секунд на ответ wttr.in

# Регистронезависимый разбор кириллицы требует UTF-8 локали.
case "${LC_ALL:-}${LC_CTYPE:-}${LANG:-}" in
    *[Uu][Tt][Ff]*) ;;
    *) export LC_ALL=C.UTF-8 ;;
esac

# Иконка по описанию погоды (%C с lang=ru).
# Ветки проверяются сверху вниз, поэтому специфичные случаи стоят выше общих.
# Пустая строка = иконка не показывается (Text в InfoPanel скрыт).
weather_icon() {
    local desc="${1:-}"
    desc="${desc,,}"

    case "$desc" in
        *гроз*|*гром*)
            printf '%s' "󰖓" ;;  # гроза
        *град*)
            printf '%s' "󰖒" ;;  # град
        *"ледяной дождь"*|*"ледяная крупа"*)
            printf '%s' "󰖘" ;;  # ледяные осадки
        *"мокрый снег"*|*"дождь со снегом"*|*"снег с дождём"*|*"снег с дождем"*)
            printf '%s' "󰙿" ;;  # смешанные осадки
        *ливень*|*"сильный дождь"*)
            printf '%s' "󰖖" ;;  # сильный дождь
        *дожд*|*морось*)
            printf '%s' "󰖗" ;;  # обычный дождь
        *"сильный снег"*|*снегопад*|*метель*|*позём*|*позем*)
            printf '%s' "󰼶" ;;  # сильный снег
        *снег*|*moderate*)
            printf '%s' "󰖘" ;;  # обычный снег
        *туман*|*дымка*|*мгла*)
            printf '%s' "󰖚" ;;  # ухудшение видимости
        *"переменная облачность"*|*"облачно с прояснениями"*|*"небольшая облачность"*)
            printf '%s' "󰖕" ;;  # облачно с прояснениями
        *пасмурн*|*"сплошная облачность"*)
            printf '%s' "󰖐" ;;  # пасмурно
        *облач*)
            printf '%s' "󰼰" ;;  # облачно
        *ясно*|*солнечн*|*"чистое небо"*)
            printf '%s' "󰖙" ;;  # ясно
        *)
            printf '%s' "󱣶" ;;  # неизвестное описание
    esac
}

fetch_weather() {
    local raw temp feels desc hum wind

    raw=$(curl -sf --max-time "$TIMEOUT" \
        "https://wttr.in/${CITY}?format=%t|%f|%C|%h|%w&lang=ru") || return 1

    # При ошибке wttr.in отдаёт текст без разделителей — такой ответ не нужен.
    [[ "$raw" == *"|"*"|"*"|"*"|"* ]] || return 1

    IFS='|' read -r temp feels desc hum wind <<< "$raw"

    # %w отдаёт стрелку направления перед скоростью («↗18km/h») — оставляем только число.
    # При штиле цифр нет (например, «Calm») — оставляем текст как есть.
    if [[ "$wind" == *[0-9]* ]]; then
        wind="${wind#"${wind%%[0-9]*}"}"
    fi

    printf '%s|%s|%s|%s|%s\n' "$temp" "$feels" "$desc" "$hum" "$wind"
}

# На вход — 5 полей из кеша/сети, на выход — они же плюс иконка под описание.
print_weather() {
    local temp feels desc hum wind
    IFS='|' read -r temp feels desc hum wind <<< "$1"

    printf '%s|%s|%s|%s|%s|%s\n' \
        "$temp" "$feels" "$desc" "$hum" "$wind" "$(weather_icon "$desc")"
}

mkdir -p "$CACHE_DIR"

# Кеш ещё свежий — сеть не трогаем.
if [[ -s "$CACHE_FILE" ]] \
    && (( $(date +%s) - $(stat -c %Y "$CACHE_FILE") < CACHE_TTL )); then
    print_weather "$(< "$CACHE_FILE")"
    exit 0
fi

if fresh=$(fetch_weather); then
    printf '%s\n' "$fresh" > "$CACHE_FILE"
    print_weather "$fresh"
elif [[ -s "$CACHE_FILE" ]]; then
    # Сеть недоступна — показываем последние удачные данные.
    print_weather "$(< "$CACHE_FILE")"
else
    print_weather "-|—|Нет данных|—|—"
fi
