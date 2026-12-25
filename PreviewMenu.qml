import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import "Palette.js" as Palette

ColumnLayout {
    id: root
    spacing: 10

    required property var workspaces
    required property string activeClass
    required property var parentWindow
    property var mediaPlayer

    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink ]
    }

    property var sink: Pipewire.defaultAudioSink
    property int volumePercent: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    property bool isMuted: (sink && sink.audio) ? sink.audio.muted : false

    // --- ВЕРХНЯЯ ПОЛОСКА: Воркспейсы + название окна ---
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 24
        spacing: 10

        Item {
            id: workspaceBlock
            Layout.preferredWidth: workspaceRow.implicitWidth
            Layout.minimumWidth: workspaceRow.implicitWidth
            Layout.preferredHeight: 24

            Row {
                id: workspaceRow
                anchors.left: parent.left
                anchors.leftMargin: -6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: root.workspaces

                    Rectangle {
                        id: prevWsBadge
                        required property var modelData
                        property bool isFocused: Hyprland.focusedWorkspace
                            && Hyprland.focusedWorkspace.id === modelData.id

                        width: 24
                        height: 24
                        radius: isFocused ? 9 : 12

                        Behavior on radius {
                            NumberAnimation { duration: 90 }
                        }

                        color: isFocused
                            ? (prevWsMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive)
                            : (prevWsMouse.containsMouse ? Palette.surfaceHover : Palette.surface)
                        border.color: isFocused ? Palette.borderActive : Palette.border
                        border.width: 1
                        Behavior on color {
                            ColorAnimation { duration: 150 }
                        }

                        scale: prevWsMouse.pressed ? 0.92 : 1.0
                        Behavior on scale {
                            NumberAnimation { duration: 90 }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: prevWsBadge.modelData.id
                            color: prevWsBadge.isFocused || prevWsMouse.containsMouse
                                ? Palette.textPrimary
                                : Palette.textMuted
                            font.family: "Google Sans"
                            font.pixelSize: 12
                            font.bold: prevWsBadge.isFocused
                        }

                        MouseArea {
                            id: prevWsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: prevWsBadge.modelData.activate()
                        }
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

        Text {
            Layout.fillWidth: true
            text: root.activeClass
            color: Palette.textSecondary
            font.family: "Google Sans"
            font.pixelSize: 13
            font.weight: Font.Medium
            maximumLineCount: 1
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Palette.border
    }

    Text {
        id: mediaTitleText
        visible: mediaControlsRow.visible

        text: {
            if (!mediaControlsRow.player) return ""
            let artist = mediaControlsRow.player.trackArtist || ""
            let title = mediaControlsRow.player.trackTitle || "Unknown Title"
            return artist !== "" ? artist + " – " + title : title
        }

        Layout.fillWidth: true
        Layout.maximumWidth: 220
        Layout.alignment: Qt.AlignHCenter
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        maximumLineCount: 1

        color: mediaControlsRow.isPlaying ? Palette.textPrimary : Palette.textMuted
        Behavior on color { ColorAnimation { duration: 150 } }
        font.family: "Google Sans"
        font.pixelSize: 12
        font.weight: Font.Medium
    }

    // --- СТРОКА УПРАВЛЕНИЯ МЕДИА ---
    Row {
        id: mediaControlsRow
        visible: root.mediaPlayer !== null && root.mediaPlayer !== undefined
            && (root.mediaPlayer.isPlaying || root.mediaPlayer.playbackState === MprisPlaybackState.Paused)
        Layout.alignment: Qt.AlignHCenter
        spacing: 10

        readonly property var player: visible ? root.mediaPlayer : null
        readonly property bool canPrev: player ? player.canGoPrevious : false
        readonly property bool canToggle: player ? player.canTogglePlaying : false
        readonly property bool canNext: player ? player.canGoNext : false
        readonly property bool isPlaying: player ? player.isPlaying : false

        Rectangle {
            id: mediaPrevBtn
            width: 30; height: 28; radius: height / 2
            opacity: mediaControlsRow.canPrev ? 1.0 : 0.3
            color: mediaPrevMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surface
            border.color: mediaPrevMouse.containsMouse ? Palette.borderHover : Palette.border
            border.width: 1
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: 90 } }
            scale: mediaPrevMouse.pressed ? 0.92 : 1.0
            Behavior on scale { NumberAnimation { duration: 90 } }

            Text {
                anchors.centerIn: parent
                text: ""
                color: mediaPrevMouse.containsMouse ? Palette.textPrimary : Palette.textMuted
                font.family: "Google Sans"
                font.pixelSize: 10
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: mediaPrevMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (mediaControlsRow.player) mediaControlsRow.player.previous()
            }
        }

        Rectangle {
            id: mediaPlayBtn

            width: 40; height: 32
            radius: mediaControlsRow.isPlaying ? 10 : height / 2
            Behavior on radius {
                NumberAnimation { duration: 150 }
            }

            visible: mediaControlsRow.canToggle
            color: mediaPlayMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive
            border.color: mediaPlayMouse.containsMouse ? Palette.borderStrong : Palette.borderActive
            border.width: 1
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: 150 } }
            scale: mediaPlayMouse.pressed ? 0.92 : 1.0
            Behavior on scale { NumberAnimation { duration: 90 } }

            Text {
                anchors.centerIn: parent
                text: mediaControlsRow.isPlaying ? "" : ""
                color: mediaPlayMouse.containsMouse ? Palette.textPrimary : Palette.textSecondary
                font.family: "Google Sans"
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: mediaPlayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (mediaControlsRow.player) mediaControlsRow.player.togglePlaying()
            }
        }

        Rectangle {
            id: mediaNextBtn
            width: 30; height: 28; radius: height / 2
            opacity: mediaControlsRow.canNext ? 1.0 : 0.3
            color: mediaNextMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surface
            border.color: mediaNextMouse.containsMouse ? Palette.borderHover : Palette.border
            border.width: 1
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: 90 } }
            scale: mediaNextMouse.pressed ? 0.92 : 1.0
            Behavior on scale { NumberAnimation { duration: 90 } }

            Text {
                anchors.centerIn: parent
                text: ""
                color: mediaNextMouse.containsMouse ? Palette.textPrimary : Palette.textMuted
                font.family: "Google Sans"
                font.pixelSize: 10
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: mediaNextMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (mediaControlsRow.player) mediaControlsRow.player.next()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        visible: mediaControlsRow.visible
        color: Palette.border
    }

    // --- НИЖНЯЯ СТРОКА: Часы, дата и кнопка регулировки громкости ---
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        spacing: 10

        RowLayout {
            Layout.fillWidth: false
            spacing: 8

            Text {
                id: prevTimeText
                text: Qt.formatTime(new Date(), "HH:mm")
                color: Palette.textPrimary
                font.family: "Google Sans"
                font.pixelSize: 17
                font.bold: true
            }

            Text {
                id: prevDateText
                Layout.fillWidth: true
                text: Qt.formatDate(new Date(), "d MMM")
                color: Palette.textMuted
                font.family: "Google Sans"
                font.pixelSize: 12
                maximumLineCount: 1
                elide: Text.ElideRight
                visible: mediaControlsRow.isPlaying
            }

            Timer {
                interval: 1000
                repeat: true
                running: root.visible
                triggeredOnStart: true
                onTriggered: {
                    let now = new Date()
                    prevTimeText.text = Qt.formatTime(now, "HH:mm")
                    prevDateText.text = Qt.formatDate(now, "d MMM")
                }
            }
        }

        Item {
            Layout.fillWidth: true
        }

        Rectangle {
            id: volumeBtn
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Layout.preferredWidth: volRow.implicitWidth + 20
            Layout.preferredHeight: 32
            radius: root.isMuted ? 10 : height / 2
            Behavior on radius {
                NumberAnimation { duration: 150 }
            }

            color: root.isMuted
                ? Palette.surface
                : (volMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive)
            border.color: root.isMuted ? Palette.borderMuted : Palette.borderStrong
            border.width: 1

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            scale: volMouse.pressed ? 0.95 : 1.0
            Behavior on scale { NumberAnimation { duration: 150 } }

            Row {
                id: volRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.isMuted
                        ? "󰖁"
                        : (root.volumePercent > 66 ? "󰕾" : (root.volumePercent > 33 ? "󰖀" : (root.volumePercent > 0 ? "󰕿" : "󰖁")))
                    color: root.isMuted ? Palette.textMuted : Palette.textPrimary
                    font.family: "feather"
                    font.pixelSize: 14
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.isMuted ? "Muted" : root.volumePercent + "%"
                    color: root.isMuted ? Palette.textMuted : Palette.textPrimary
                    font.family: "Google Sans"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: volMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onClicked: {
                    if (root.sink && root.sink.audio) {
                        root.sink.audio.muted = !root.sink.audio.muted
                    }
                }

                onWheel: wheel => {
                    if (!root.isMuted) {
                        if (root.sink && root.sink.audio) {
                            let step = wheel.angleDelta.y > 0 ? 0.01 : -0.01
                            let nextVol = root.sink.audio.volume + step
                            root.sink.audio.volume = Math.max(0.0, Math.min(1.0, nextVol))
                        }
                    }
                }
            }
        }
    }
}
