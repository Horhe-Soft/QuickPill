import Quickshell
import QtQuick

// Синтаксис кнопок:
//   iconOn / iconOff       — глифы для активного / неактивного состояния
//   label                  — заголовок
//   sublabelOn / sublabelOff — подпись для активного / неактивного состояния
//   checkCmd               — любая команда (systemctl is-active, pgrep и т.д.).
//                            Если она завершается с кодом 0 — кнопка считается активной.
//                            Если checkCmd не указан — кнопка работает как обычное разовое действие.
//   cmd                    — команда, запускаемая по клику
//   onClick                — JS-обработчик вместо cmd
//   bindReserveSpace       — привязка к parentWindow.reserveSpace
//   isEnabled              — показывать ли кнопку в ExpandedMenu (по умолчанию true)
//   isCompact              — компактная кнопка половинной ширины (по умолчанию false)
//
//   Пример
// {
//    isEnabled: true,
//    isCompact: false,
//    iconOn: "󰕥",
//    iconOff: "󰦜",
//    label: "Example",
//    sublabelOn: "On",
//    sublabelOff: "Off",
//    checkCmd: "systemctl is-active --quiet example",
//    cmd: "kitty sh -c '" + root.scriptsDir + "/example.sh'"
// }


QtObject {
    id: root

    required property var parentWindow

    readonly property string scriptsDir: Quickshell.shellPath("scripts")

    property var actions: [
        {
            isEnabled: true,
            iconOn: "󰯄",
            iconOff: "󰦜",
            label: "AmneziaVPN",
            sublabelOn: "Активен",
            sublabelOff: "Отключен",
            checkCmd: "pgrep -x AmneziaVPN",
            cmd: "AmneziaVPN"
        },
        {
            isEnabled: true,
            iconOn: "󰕥",
            iconOff: "󰦜",
            label: "Zapret2",
            sublabelOn: "Активен",
            sublabelOff: "Отключен",
            checkCmd: "systemctl is-active --quiet zapret2",
            cmd: "kitty --class zapret2 sh -c '" + root.scriptsDir + "/zapret-control.sh'"
        },
        {
            isEnabled: true,
            iconOff: "",
            label: "Диспетчер задач",
            sublabelOff: "Открыть Btop++",
            cmd: "kitty -e btop"
        },
        {
            isEnabled: true,
            iconOff: "",
            iconOn: "",
            label: "Отступ панели",
            sublabelOff: "Окна под чёлкой",
            sublabelOn: "Место занято",
            bindReserveSpace: true,
            onClick: function() {
                if (root.parentWindow) {
                    root.parentWindow.reserveSpace = !root.parentWindow.reserveSpace
                }
            }
        },
        {
            isEnabled: true,
            iconOff: "∑",
            label: "Калькулятор",
            sublabelOff: "Открыть окно калькулятора",
            onClick: function() {
                if (root.parentWindow) root.parentWindow.calculatorVisible = true
            }
        },
        {
            isEnabled: true,
            iconOn: "󱩌",
            iconOff: "󰹐",
            label: "Ночной режим",
            sublabelOn: "Активен",
            sublabelOff: "Отключен",
            checkCmd: "[ \"$(hyprctl hyprsunset identity get)\" = false ]",
            cmd: "'" + root.scriptsDir + "/night-light-toggle.sh'"
        },
        {
            isEnabled: true,
            iconOff: "󱔢",
            label: "Проверить обновления",
            sublabelOff: "Основной репозиторий",
            cmd: "kitty --title 'System updates' '" + root.scriptsDir + "/system-updates.sh'"
        },
        {
            isEnabled: true,
            iconOff: "󰌾",
            label: "Блокировка",
            sublabelOff: "Hyprlock",
            cmd: "hyprlock",
            isCompact: false
        },
        // Выключены, перечислены больше как примеры/запасные
        {
            isEnabled: false,
            iconOff: "󰄀",
            label: "Скриншот",
            sublabelOff: "Область экрана",
            cmd: "'" + root.scriptsDir + "/screenshot.sh' area"
        },
        {
            isEnabled: false,
            iconOff: "󰄀",
            label: "Скриншот",
            sublabelOff: "Полный экран",
            cmd: "'" + root.scriptsDir + "/screenshot.sh' full"
        },
        {
            isEnabled: false,
            iconOff: "",
            label: "Применить обои и тему",
            sublabelOff: "Меняет тему под текущие обои",
            cmd: "'" + root.scriptsDir + "/theme-updater.sh'"
        }
    ]
}
