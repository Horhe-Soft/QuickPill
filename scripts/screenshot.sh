#!/usr/bin/env bash

TMP_PREVIEW="$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/screenshot_preview_XXXXXX.png")"

case "$1" in
    area)
        GEOM=$(slurp) || exit 0
        grim -g "$GEOM" - | tee "$TMP_PREVIEW" | wl-copy -t image/png
        ;;
    full|*)
        grim - | tee "$TMP_PREVIEW" | wl-copy -t image/png
        ;;
esac

if [ "${PIPESTATUS[0]}" -eq 0 ]; then
    (
        ACTION=$(notify-send -a "Скриншот" \
                             -c screenshot \
                             -i "$TMP_PREVIEW" \
                             -A "default=Edit" \
                             -w \
                             "Успешно" \
                             "Снимок скопирован в буфер")

        if [ "$ACTION" = "default" ]; then
            satty -f "$TMP_PREVIEW"
        fi

        rm -f "$TMP_PREVIEW"
    ) &
fi
