import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.SystemTray
import "Palette.js" as Palette

ColumnLayout {
    id: root
    spacing: 12

    required property var parentWindow
    required property string activeTitle
    required property string activeClass
    required property var workspaces

    property var activeTrayItem: null
    property var activeSubMenuEntry: null
    property bool keepOpen: trayPopup.visible || subMenuPopup.visible

    // Кнопки меню объявлены в Buttons.qml
    Buttons {
        id: buttons
        parentWindow: root.parentWindow
    }

    // Часы и нагрузка CPU/RAM объявлены в InfoPanel.qml

    // --- ВЕРХНЯЯ ПАНЕЛЬ: Воркспейсы + Заголовок ---
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 26
        spacing: 10

        Row {
            spacing: 4
            Layout.alignment: Qt.AlignVCenter

            Repeater {
                model: root.workspaces

                Rectangle {
                    id: expandedWsBadge
                    required property var modelData
                    property bool isFocused: Hyprland.focusedWorkspace
                        && Hyprland.focusedWorkspace.id === modelData.id

                    width: 24
                    height: 24
                    radius: isFocused ? 9 : height / 2

                    Behavior on radius {
                        NumberAnimation {
                            duration: Palette.motionStandard
                            easing.type: Easing.OutCubic
                        }
                    }

                    color: isFocused
                        ? Palette.surfaceActive
                        : (wsItemMouse.containsMouse ? Palette.surfaceHover : Palette.surface)
                    border.color: isFocused ? Palette.borderActive : Palette.border
                    border.width: 1

                    Behavior on color {
                        ColorAnimation { duration: Palette.motionFast }
                    }

                    scale: wsItemMouse.pressed ? 0.92 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 90 }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: expandedWsBadge.modelData.id
                        color: expandedWsBadge.isFocused || wsItemMouse.containsMouse
                            ? Palette.textPrimary
                            : Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 12
                        font.bold: expandedWsBadge.isFocused
                    }

                    MouseArea {
                        id: wsItemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: expandedWsBadge.modelData.activate()
                    }
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            color: Palette.borderDivider
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.activeTitle
                color: Palette.textSecondary
                font.family: "Google Sans"
                font.pixelSize: 13
                font.weight: Font.Medium
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }

            Text {
                Layout.maximumWidth: 180
                text: root.activeClass
                color: Palette.textTertiary
                font.family: "Google Sans"
                font.pixelSize: 12
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 0
        color: Palette.border
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 18
        spacing: 10

        Text {
            text: "Быстрые действия"
            color: Palette.textSecondary
            font.family: "Google Sans"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Palette.borderDivider
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 4
        columnSpacing: 10
        rowSpacing: 10

        Repeater {
            model: buttons.actions.filter(a => a.isEnabled !== false)

            Rectangle {
                id: tile
                required property var modelData

                property bool hasCheck: Boolean(modelData.checkCmd && modelData.checkCmd !== "")
                property bool polledActive: false
                property bool isPanelVisible: root.visible && (!root.parentWindow || root.parentWindow.visible)

                property bool isActive: modelData.bindReserveSpace
                    ? Boolean(root.parentWindow && root.parentWindow.reserveSpace)
                    : polledActive

                Layout.fillWidth: true
                Layout.columnSpan: tile.modelData.isCompact === true ? 1 : 2
                Layout.preferredHeight: 54
                radius: tile.isActive ? 18 : height / 2
                Behavior on radius {
                    NumberAnimation {
                        duration: Palette.motionStandard
                        easing.type: Easing.OutCubic
                    }
                }

                color: tile.isActive
                    ? (tileMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive)
                    : (tileMouse.containsMouse ? Palette.surfaceInactiveHover : Palette.surface)
                border.color: tile.isActive
                    ? Palette.borderStrong
                    : (tileMouse.containsMouse ? Palette.borderHover : Palette.borderSubtle)
                border.width: 1

                Behavior on color { ColorAnimation { duration: Palette.motionFast } }
                Behavior on border.color { ColorAnimation { duration: Palette.motionFast } }

                scale: tileMouse.pressed ? 0.97 : 1.0
                Behavior on scale {
                    NumberAnimation {
                        duration: Palette.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Process {
                    id: statusProc
                    command: ["sh", "-c", "(" + tile.modelData.checkCmd + ") >/dev/null 2>&1 && echo 1 || echo 0"]
                    stdout: SplitParser {
                        onRead: data => {
                            tile.polledActive = (data.trim() === "1")
                        }
                    }
                }

                Timer {
                    id: pollTimer
                    interval: 2500
                    repeat: true
                    running: tile.isPanelVisible && tile.hasCheck
                    triggeredOnStart: true
                    onTriggered: {
                        if (!statusProc.running) statusProc.running = true
                    }
                }

                Timer {
                    id: postClickRefresh
                    interval: 400
                    repeat: false
                    onTriggered: {
                        if (tile.hasCheck && !statusProc.running) statusProc.running = true
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 14
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 17
                        color: tile.isActive
                            ? Palette.surfaceActiveIcon
                            : (tileMouse.containsMouse ? Palette.surfaceActive : Palette.surfaceSubtle)

                        Behavior on color { ColorAnimation { duration: Palette.motionFast } }

                        Text {
                            anchors.centerIn: parent
                            text: tile.isActive
                                ? (tile.modelData.iconOn ?? tile.modelData.iconOff ?? "")
                                : (tile.modelData.iconOff ?? tile.modelData.iconOn ?? "")
                            color: Palette.textPrimary
                            font.family: "feather"
                            font.pixelSize: 16
                        }
                    }

                    ColumnLayout {
                        visible: tile.modelData.isCompact !== true
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: tile.modelData.label
                            color: tile.isActive ? Palette.textPrimary : Palette.textSecondary
                            font.family: "Google Sans"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            maximumLineCount: 1
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        Text {
                            id: subText
                            Layout.fillWidth: true
                            text: tile.isActive && tile.modelData.sublabelOn
                                ? tile.modelData.sublabelOn
                                : (tile.modelData.sublabelOff || "")
                            visible: text !== ""
                            color: tile.isActive ? Palette.textActive : Palette.textMuted
                            font.family: "Google Sans"
                            font.pixelSize: 11
                            maximumLineCount: 1
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }
                    }
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (typeof tile.modelData.onClick === "function") {
                            tile.modelData.onClick()
                        } else if (tile.modelData.cmd && tile.modelData.cmd !== "") {
                            Quickshell.execDetached(["sh", "-c", tile.modelData.cmd])
                        }
                        if (tile.hasCheck) postClickRefresh.start()
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 18
        spacing: 10

        Text {
            text: "Система"
            color: Palette.textSecondary
            font.family: "Google Sans"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Palette.borderDivider
        }
    }

    // Часы и нагрузка CPU/RAM объявлены в InfoPanel.qml
    InfoPanel {
        id: infoPanel
        Layout.fillWidth: true
        active: root.visible
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        visible: SystemTray.items.values.length > 0
        color: Palette.border
    }

    Rectangle {
        id: trayCard
        Layout.fillWidth: true
        Layout.preferredHeight: 42
        radius: 14
        color: Palette.surface
        border.color: Palette.borderSubtle
        border.width: 1

        visible: SystemTray.items.values.length > 0

        Row {
            anchors.centerIn: parent
            spacing: 8

            Repeater {
                model: SystemTray.items

                Rectangle {
                    id: trayDelegate
                    required property SystemTrayItem modelData

                    width: 30
                    height: 30
                    radius: 15
                    color: trayMouse.containsMouse ? Palette.surfaceActive : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Palette.motionFast }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: trayDelegate.modelData.icon
                        smooth: true
                        antialiasing: true
                        fillMode: Image.PreserveAspectFit

                        property real dpr: Screen.devicePixelRatio || 1.0
                        sourceSize.width: Math.round(18 * dpr)
                        sourceSize.height: Math.round(18 * dpr)
                    }

                    MouseArea {
                        id: trayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton && !trayDelegate.modelData.onlyMenu) {
                                trayPopup.visible = false
                                trayDelegate.modelData.activate()
                            } else if (mouse.button === Qt.MiddleButton) {
                                trayDelegate.modelData.secondaryActivate()
                            } else if (mouse.button === Qt.RightButton || trayDelegate.modelData.onlyMenu) {
                                if (trayPopup.visible && root.activeTrayItem === trayDelegate.modelData) {
                                    trayPopup.visible = false
                                    return
                                }
                                root.activeTrayItem = trayDelegate.modelData
                                let pos = trayDelegate.mapToItem(null, 0, trayDelegate.height + 8)
                                trayPopup.anchor.rect.x = pos.x
                                trayPopup.anchor.rect.y = pos.y
                                trayPopup.visible = true
                                root.activeSubMenuEntry = null
                                subMenuPopup.visible = false
                            }
                        }
                    }
                }
            }
        }
    }

    PanelWindow {
            id: clickCatcher
            screen: root.parentWindow ? root.parentWindow.screen : null
            visible: trayPopup.visible
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Top
            exclusionMode: ExclusionMode.Ignore

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: {
                    subMenuPopup.visible = false
                    trayPopup.visible = false
                }
            }
        }

    PopupWindow {
        id: trayPopup
        anchor.window: root.parentWindow
        anchor.rect.x: 0
        anchor.rect.y: 0

        visible: false
        color: "transparent"
        implicitWidth: 215
        implicitHeight: menuColumn.implicitHeight + 12

        onVisibleChanged: {
            if (!visible) {
                subMenuPopup.visible = false
                root.activeSubMenuEntry = null
            }
        }

        QsMenuOpener {
            id: menuOpener
            menu: root.activeTrayItem ? root.activeTrayItem.menu : null
        }

        Rectangle {
            id: trayMenuBg
            anchors.fill: parent
            radius: 16
            color: Palette.surfaceMenu
            border.color: Palette.surfaceActive
            border.width: 1

            ColumnLayout {
                id: menuColumn
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 6
                }
                spacing: 2

                Repeater {
                    model: menuOpener.children

                    Item {
                        id: entryWrapper
                        required property QsMenuEntry modelData

                        Layout.fillWidth: true
                        Layout.preferredHeight: modelData.isSeparator ? 9 : 30

                        Rectangle {
                            visible: entryWrapper.modelData.isSeparator
                            anchors.centerIn: parent
                            width: parent.width - 12
                            height: 1
                            color: Palette.border
                        }

                        Rectangle {
                            visible: !entryWrapper.modelData.isSeparator
                            anchors.fill: parent
                            radius: height / 2
                            color: (entryMouse.containsMouse || (subMenuPopup.visible && root.activeSubMenuEntry === entryWrapper.modelData)) && entryWrapper.modelData.enabled
                                ? Palette.surfaceActive
                                : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Palette.motionFast }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Image {
                                    visible: entryWrapper.modelData.icon !== ""
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    source: entryWrapper.modelData.icon
                                    fillMode: Image.PreserveAspectFit
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: entryWrapper.modelData.text
                                    color: entryWrapper.modelData.enabled ? Palette.textSecondary : Palette.textDisabled
                                    font.family: "Google Sans"
                                    font.pixelSize: 12
                                    maximumLineCount: 1
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: entryWrapper.modelData.hasChildren
                                    text: "›"
                                    color: Palette.textMuted
                                    font.pixelSize: 14
                                }
                            }

                            MouseArea {
                                id: entryMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: entryWrapper.modelData.enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                onEntered: {
                                    if (entryWrapper.modelData.hasChildren) {
                                        root.activeSubMenuEntry = entryWrapper.modelData
                                        let pos = entryWrapper.mapToItem(trayMenuBg, 0, 0)
                                        subMenuPopup.anchor.rect.x = trayPopup.width + 4
                                        subMenuPopup.anchor.rect.y = pos.y - 6
                                        subMenuPopup.visible = true
                                    } else {
                                        subMenuPopup.visible = false
                                        root.activeSubMenuEntry = null
                                    }
                                }

                                onClicked: {
                                    if (!entryWrapper.modelData.hasChildren) {
                                        entryWrapper.modelData.triggered()
                                        trayPopup.visible = false
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- ОКНО ВЛОЖЕННОГО ПОДМЕНЮ ---
    PopupWindow {
        id: subMenuPopup
        anchor.window: trayPopup
        anchor.rect.x: 0
        anchor.rect.y: 0

        visible: false
        color: "transparent"
        implicitWidth: 205
        implicitHeight: subMenuColumn.implicitHeight + 12

        QsMenuOpener {
            id: subMenuOpener
            menu: root.activeSubMenuEntry
        }

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Palette.surfaceMenu
            border.color: Palette.surfaceActive
            border.width: 1

            ColumnLayout {
                id: subMenuColumn
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 6
                }
                spacing: 2

                Repeater {
                    model: subMenuOpener.children

                    Item {
                        id: subEntryWrapper
                        required property QsMenuEntry modelData

                        Layout.fillWidth: true
                        Layout.preferredHeight: modelData.isSeparator ? 9 : 30

                        Rectangle {
                            visible: subEntryWrapper.modelData.isSeparator
                            anchors.centerIn: parent
                            width: parent.width - 12
                            height: 1
                            color: Palette.border
                        }

                        Rectangle {
                            visible: !subEntryWrapper.modelData.isSeparator
                            anchors.fill: parent
                            radius: height / 2
                            color: subEntryMouse.containsMouse && subEntryWrapper.modelData.enabled
                                ? Palette.surfaceActive
                                : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Palette.motionFast }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Image {
                                    visible: subEntryWrapper.modelData.icon !== ""
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    source: subEntryWrapper.modelData.icon
                                    fillMode: Image.PreserveAspectFit
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: subEntryWrapper.modelData.text
                                    color: subEntryWrapper.modelData.enabled ? Palette.textSecondary : Palette.textDisabled
                                    font.family: "Google Sans"
                                    font.pixelSize: 12
                                    maximumLineCount: 1
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: subEntryMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: subEntryWrapper.modelData.enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    subEntryWrapper.modelData.triggered()
                                    subMenuPopup.visible = false
                                    trayPopup.visible = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
