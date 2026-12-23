import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "Palette.js" as Palette

// Информационный блок развернутого меню (ExpandedMenu): часы, нагрузка CPU/RAM и погода.
// Новые блоки добавляются в дочерний RowLayout (карточка — Rectangle с теми же
// размерами/радиусом/цветами) или новой строкой в этот ColumnLayout.
ColumnLayout {
    id: root
    spacing: 10

    // Активность блока: пока меню скрыто, таймеры не опрашивают систему.
    property bool active: false

    property string hwScriptCmd: Quickshell.shellPath("bin/hw-stats-gen.kexe")
    property string hwInfo: "CPU: —% • RAM: —%"

    // Скрипт печатает строку: температура|ощущается|описание|влажность|ветер|иконка
    property string weatherScriptCmd: Quickshell.shellPath("scripts/get-weather.sh")

    property string weatherTemp: "—"
    property string weatherFeels: "—"
    property string weatherDesc: "Загрузка…"
    property string weatherHumidity: "—"
    property string weatherWind: "—"

    // Иконка текущей погоды (шестое поле скрипта). Пусто — карточка без глифа.
    property string weatherIcon: ""

    // Скрипт печатает две строки: "Баланс: N" и "Потрачено: M".
    property string tokenScriptCmd: Quickshell.shellPath("scripts/token-stats.sh")

    property string tokenBalance: "—"
    property string tokenSpent: "—"

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        // Карточка с датой и временем
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 14
            color: Palette.surface
            border.color: Palette.borderSubtle
            border.width: 1

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Text {
                    text: "󱑎"
                    color: Palette.textMuted
                    font.family: "feather"
                    font.pixelSize: 15
                }

                Text {
                    id: timeText
                    text: Qt.formatTime(new Date(), "HH:mm")
                    color: Palette.textPrimary
                    font.family: "Google Sans"
                    font.pixelSize: 18
                    font.bold: true
                }

                Text {
                    id: dateText
                    Layout.fillWidth: true
                    text: Qt.formatDate(new Date(), "ddd, d MMM")
                    color: Palette.textMuted
                    font.family: "Google Sans"
                    font.pixelSize: 12
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
            }

            Timer {
                interval: 1000
                repeat: true
                running: root.active
                triggeredOnStart: true
                onTriggered: {
                    let now = new Date()
                    timeText.text = Qt.formatTime(now, "HH:mm:ss")
                    dateText.text = Qt.formatDate(now, "ddd, d MMM")
                }
            }
        }

        // Карточка с текущей погодой
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 14
            color: Palette.surface
            border.color: Palette.borderSubtle
            border.width: 1

            Process {
                id: weatherProc
                command: ["bash", root.weatherScriptCmd]
                stdout: SplitParser {
                    onRead: data => {
                        let line = data.trim()
                        if (line === "") return

                        let parts = line.split("|")
                        if (parts.length < 5) return

                        root.weatherTemp = parts[0].trim()
                        root.weatherFeels = parts[1].trim()
                        root.weatherDesc = parts[2].trim()
                        root.weatherHumidity = parts[3].trim()
                        root.weatherWind = parts[4].trim()
                        root.weatherIcon = parts.length > 5 ? parts[5].trim() : ""
                    }
                }
            }

            Timer {
                interval: 600000
                repeat: true
                running: root.active
                triggeredOnStart: true
                onTriggered: {
                    if (!weatherProc.running) weatherProc.running = true
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                // Иконка погоды (глиф из шестого поля скрипта).
                Text {
                    text: root.weatherIcon
                    visible: root.weatherIcon !== ""
                    color: Palette.textMuted
                    font.family: "feather"
                    font.pixelSize: 15
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.weatherTemp
                        color: Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.weatherDesc + " • ощущ. " + root.weatherFeels
                        color: Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 11
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        // Карточка с нагрузкой CPU и RAM
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 14
            color: Palette.surface
            border.color: Palette.borderSubtle
            border.width: 1

            Process {
                id: hwProc
                command: [root.hwScriptCmd]
                stdout: SplitParser {
                    onRead: data => {
                        let line = data.trim()
                        if (line !== "") root.hwInfo = line
                    }
                }
            }

            Timer {
                interval: 2000
                repeat: true
                running: root.active
                triggeredOnStart: true
                onTriggered: hwProc.running = true
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Text {
                    text: ""
                    color: Palette.textMuted
                    font.family: "feather"
                    font.pixelSize: 15
                }

                Text {
                    Layout.fillWidth: true
                    text: root.hwInfo
                    color: Palette.textSecondary
                    font.family: "Google Sans"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
            }
        }

        // Карточка с балансом и расходом кредитов
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 14
            color: Palette.surface
            border.color: Palette.borderSubtle
            border.width: 1

            Process {
                id: tokenProc
                command: ["bash", root.tokenScriptCmd]
                stdout: SplitParser {
                    onRead: data => {
                        let line = data.trim()
                        if (line === "") return

                        // Формат строки: "<метка>: <значение>".
                        let sep = line.indexOf(":")
                        if (sep < 0) return
                        let label = line.slice(0, sep).trim().toLowerCase()
                        let value = line.slice(sep + 1).trim()

                        if (label === "баланс") root.tokenBalance = value
                        else if (label === "потрачено") root.tokenSpent = value
                    }
                }
            }

            Timer {
                interval: 600000
                repeat: true
                running: root.active
                triggeredOnStart: true
                onTriggered: {
                    if (!tokenProc.running) tokenProc.running = true
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Text {
                    text: ""
                    visible: text !== ""
                    color: Palette.textMuted
                    font.family: "Google Sans"
                    font.pixelSize: 15
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Баланс: " + root.tokenBalance
                        color: Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Потрачено: " + root.tokenSpent
                        color: Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 11
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
