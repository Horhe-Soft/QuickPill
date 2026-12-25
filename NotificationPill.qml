import Quickshell
import QtQuick
import "Palette.js" as Palette

Item {
    id: root
    property var notification: null
    required property var parentWindow
    signal clicked()

    readonly property string rawImage: root.notification
        ? (root.notification.image || root.notification.appIcon || "")
        : ""

    readonly property string previewSource: {
        if (rawImage === "") return ""

        // Локальный файл (например, /tmp/preview.png)
        if (rawImage.startsWith("/")) return "file://" + rawImage
        if (rawImage.startsWith("file://")) return rawImage

        // Картинка, переданная через D-Bus
        if (rawImage.startsWith("image://qsimage/")) return rawImage

        // Если это системная иконка приложения (image://icon/... или имя вроде "satty")
        if (rawImage.startsWith("image://icon/")) {
            let iconName = rawImage.replace("image://icon/", "")
            return Quickshell.iconPath(iconName, true)
        }

        return Quickshell.iconPath(rawImage, true)
    }

    readonly property bool hasValidImage: previewSource !== "" && previewImg.status !== Image.Error

    readonly property string actionLabel: (root.notification && root.notification.actions && root.notification.actions.length > 0)
        ? root.notification.actions[0].text
        : ""

    implicitWidth: Math.min(380, Math.max(240, Math.max(titleText.implicitWidth, bodyText.implicitWidth) + 110))
    implicitHeight: 64

    Row {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 12

        // --- ИКОНКА ИЛИ ПРЕВЬЮ СКРИНШОТА ---
        Item {
            id: mediaBox
            anchors.verticalCenter: parent.verticalCenter
            width: root.hasValidImage ? 44 : 20
            height: 44

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: Palette.border
                border.color: Palette.borderPreview
                border.width: 1
                visible: root.hasValidImage
                clip: true

                Image {
                    id: previewImg
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.previewSource
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    smooth: true
                }
            }

            // Обычный колокольчик
            Text {
                anchors.centerIn: parent
                visible: !root.hasValidImage
                text: "󰂚"
                color: Palette.textSecondary
                font.family: "feather"
                font.pixelSize: 18
            }
        }

        // --- ТЕКСТ УВЕДОМЛЕНИЯ ---
        Column {
            id: contentColumn
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - mediaBox.width - (actionBadge.visible ? actionBadge.width + parent.spacing : 0) - parent.spacing
            spacing: 2

            Text {
                id: titleText
                width: parent.width
                text: root.notification
                    ? (root.notification.summary || root.notification.appName || "Уведомление")
                    : ""
                color: Palette.textPrimary
                font.family: "Google Sans"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                id: bodyText
                width: parent.width
                visible: text !== ""
                text: root.notification ? (root.notification.body || "") : ""
                textFormat: Text.PlainText
                color: Palette.textMuted
                font.family: "Google Sans"
                font.pixelSize: 11
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        // --- БЕЙДЖ ДЕЙСТВИЯ (показывает "Edit", если передан -A "default=Edit") ---
        Rectangle {
            id: actionBadge
            visible: root.actionLabel !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: actionText.implicitWidth + 14
            height: 24
            radius: height / 2
            color: pillMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive
            border.color: Palette.borderStrong
            border.width: 1

            Text {
                id: actionText
                anchors.centerIn: parent
                text: root.actionLabel
                color: Palette.textPrimary
                font.family: "Google Sans"
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }

    MouseArea {
        id: pillMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
