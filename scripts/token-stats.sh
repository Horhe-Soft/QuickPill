#!/usr/bin/env bash
# token-stats.sh — баланс кредитов RouterAI и расход с прошлого замера.
#
# Прямой запуск печатает отчёт из двух строк и дописывает замер в JSONL-лог:
#   Баланс: <N>
#   Потрачено: <M>
# При source побочных эффектов нет — исполняется только main() при прямом запуске.
#
# Переменные:
#   ROUTERAI_API_KEY     — обязательный ключ (по умолчанию читается из ~/.config/.api/env)
#   ROUTERAI_CREDITS_LOG — путь к JSONL-логу (по умолчанию $XDG_RUNTIME_DIR/routerai_credits.jsonl)
#   ROUTERAI_CACHE_TTL   — сколько секунд отдавать последний замер без запроса к API (60)

set -euo pipefail

# printf "%.2f" должен использовать точку независимо от локали пользователя.
export LC_NUMERIC=C

credits_log=${ROUTERAI_CREDITS_LOG:-${XDG_RUNTIME_DIR:-/tmp}/routerai_credits.jsonl}
cache_ttl=${ROUTERAI_CACHE_TTL:-60}
credits_url=https://routerai.ru/api/v1/credits

load_env() {
    local env_file="${XDG_CONFIG_HOME:-$HOME/.config}/.api/env"
    [[ -r $env_file ]] || return 0
    set -a
    # shellcheck disable=SC1090
    . "$env_file"
    set +a
}

# Свежий ли замер: ts в ISO8601 моложе $cache_ttl секунд.
record_is_fresh() {
    jq -e --argjson ttl "$cache_ttl" '
        (now - (.ts | fromdateiso8601)) < $ttl
    ' <<<"$1" >/dev/null 2>&1
}

# Возвращает через stdout строку замера (JSON) и дописывает её в лог.
# Если последний замер свежее TTL, отдаёт его без обращения к API.
fetch_credits() {
    : "${ROUTERAI_API_KEY:?Не задан ROUTERAI_API_KEY}"
    local lock="${credits_log}.lock"
    local resp code body last prev record

    mkdir -p "$(dirname "$credits_log")"

    # flock сериализует параллельные запуски: иначе два процесса прочтут
    # одинаковый prev и запишут двойной расход.
    exec 9>>"$lock"
    if ! flock -w 5 9; then
        echo "RouterAI: не удалось захватить lock $lock" >&2
        return 1
    fi

    last=$(tail -n 1 "$credits_log" 2>/dev/null || true)
    if [[ -n $last ]] && record_is_fresh "$last"; then
        printf '%s\n' "$last"
        return 0
    fi

    if ! resp=$(curl -sS --connect-timeout 5 --max-time 15 \
        -w $'\n%{http_code}' "$credits_url" \
        -H "Authorization: Bearer $ROUTERAI_API_KEY"); then
        echo "RouterAI: сетевая ошибка" >&2
        return 1
    fi
    code=${resp##*$'\n'}
    body=${resp%$'\n'*}

    if ((code < 200 || code >= 300)); then
        printf '%s\n' "$body" | jq -r '.error.message // .message // tostring' >&2 2>/dev/null \
            || printf '%s\n' "$body" >&2
        echo "RouterAI HTTP $code" >&2
        return 1
    fi

    prev=""
    if [[ -n $last ]]; then
        prev=$(jq -r '.credits // empty' <<<"$last" 2>/dev/null || true)
    fi

    # Один проход jq: проверка ответа, округление баланса до 2 знаков,
    # дельта с прошлым замером и метка времени.
    if ! record=$(printf '%s\n' "$body" | jq -c --arg prev "$prev" '
        (.data.credits // error("в ответе нет .data.credits")) as $c
        | (($c * 100 | round) / 100) as $c
        | (if $prev == "" then null else ($prev | tonumber) end) as $p
        | (if $p == null then 0
           else ((($p - $c) * 100 | round) / 100) end) as $d
        | {ts: (now | strftime("%Y-%m-%dT%H:%M:%SZ")),
           credits: $c,
           spent_since_last: $d}
    '); then
        return 1
    fi

    printf '%s\n' "$record" >>"$credits_log"
    printf '%s\n' "$record"
}

main() {
    load_env
    local record
    if ! record=$(fetch_credits); then
        printf 'Баланс: —\nПотрачено: —\n'
        return 1
    fi
    printf 'Баланс: %.2f\n' "$(jq -r '.credits' <<<"$record")"
    printf 'Потрачено: %.2f\n' "$(jq -r '.spent_since_last' <<<"$record")"
}

# Побочные эффекты только при прямом запуске, не при source.
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
