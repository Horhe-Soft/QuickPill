#!/usr/bin/env bash

STATUS="$(hyprctl hyprsunset temperature)"

if [[ "$(hyprctl hyprsunset identity get)" == "false" ]]; then
    hyprctl hyprsunset identity true
else
    hyprctl hyprsunset temperature 5000
fi
