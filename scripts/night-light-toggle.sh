#!/usr/bin/env bash

STATUS="$(hyprctl hyprsunset temperature)"

if [[ "$STATUS" == "5000" ]]; then
    hyprctl hyprsunset identity true
else
    hyprctl hyprsunset temperature 5000
fi
