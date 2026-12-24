import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import QtQuick
import "Palette.js" as Palette

ShellRoot {
    id: shellRoot

    // Глобальный хоткей Hyprland (appid по умолчанию — quickshell):
    //   hl.bind(mainMod .. " + G", hl.dsp.global("quickshell:toggleChat"))
    // Регистрируется один раз на процесс — окон по одному на экран.
    GlobalShortcut {
        name: "toggleChat"
        description: "Toggle chat"
        onPressed: chatRouter.toggle()
    }

    // Окон панели столько же, сколько экранов, а хоткей один, поэтому
    // открывает/закрывает чат роутер: он выбирает окно по монитору в фокусе.
    QtObject {
        id: chatRouter

        function open() {
            const panels = panelVariants.instances
            if (panels.length === 0) return

            const focused = Hyprland.focusedMonitor
            let target = null
            if (focused) {
                for (let i = 0; i < panels.length; i++) {
                    const panel = panels[i]
                    const monitor = panel && panel.screen ? Hyprland.monitorFor(panel.screen) : null
                    if (monitor && monitor.name === focused.name) {
                        target = panel
                        break
                    }
                }
            }
            if (!target) target = panels[0]
            target.showChat()
        }

        function close() {
            const panels = panelVariants.instances
            for (let i = 0; i < panels.length; i++) {
                if (panels[i]) panels[i].hideChat()
            }
        }

        // Чат открыт всегда не более чем на одном экране: повторное нажатие
        // закрывает его, а первое — открывает там, где сейчас фокус.
        function toggle() {
            const panels = panelVariants.instances
            for (let i = 0; i < panels.length; i++) {
                if (panels[i] && panels[i].chatVisible) {
                    close()
                    return
                }
            }
            open()
        }
    }

    Variants {
        id: panelVariants
        model: Quickshell.screens

        PanelWindow {
            id: panelWindow
            property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }

            implicitHeight: 1200
            color: "transparent"

            property bool reserveSpace: true
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: reserveSpace ? 46 : 0

            // Чат вводит текст с клавиатуры, пока он открыт.
            focusable: chatVisible

            function showChat() {
                chatPanel.show()
            }

            function hideChat() {
                chatPanel.hide()
            }

            mask: Region {
                item: pill
            }

            property bool fullOpen: false
            property bool calculatorVisible: false
            readonly property bool chatVisible: chatPanel.opened
            property var activeNotif: null
            property int viewState: chatVisible ? 3 : (calculatorVisible ? 4 : (activeNotif ? 0 : ((fullOpen || expandedMenu.keepOpen) ? 2 : (pillHover.hovered ? 1 : 0))))
            property string activeTitle: "Рабочий стол"
            property string activeClass: "Рабочий стол"
            property string layoutSvgPath: "/tmp/generated_lang.svg"

            // --- MPRIS / МЕДИА ---
            property var mediaPlayer: {
                let players = Mpris.players ? Mpris.players.values : []
                for (let i = 0; i < players.length; i++)
                    if (players[i].isPlaying) return players[i]
                return players.length > 0 ? players[0] : null
            }
            property bool mediaPlaying: mediaPlayer !== null && mediaPlayer.isPlaying
            property string mediaTitle: {
                if (!mediaPlayer || !mediaPlayer.isPlaying) return ""
                return mediaPlayer.trackTitle || "Unknown Title"
            }

            property var sortedWorkspaces: {
                if (!Hyprland.workspaces || !Hyprland.workspaces.values) return []
                return Hyprland.workspaces.values
                    .filter(ws => ws && ws.id > 0)
                    .slice()
                    .sort((a, b) => a.id - b.id)
            }

            Process {
                id: windowQuery
                command: ["hyprctl", "activewindow", "-j"]
                running: true
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            let win = JSON.parse(this.text)
                            panelWindow.activeTitle = (win.title || "").trim() || "Рабочий стол"
                            panelWindow.activeClass = (win.class || "").trim() || "Рабочий стол"
                        } catch (e) {
                            panelWindow.activeTitle = "Рабочий стол"
                            panelWindow.activeClass = "Рабочий стол"
                        }
                    }
                }
            }

            Process {
                id: notifSound
                command: ["pw-play", "--volume=0.7", Quickshell.shellPath("sounds/notification.mp3")]
            }

            NotificationServer {
                id: notifServer
                keepOnReload: true
                actionsSupported: true
                imageSupported: true
                bodySupported: true

                onNotification: notif => {
                    if (panelWindow.activeNotif) {
                        panelWindow.activeNotif.expire()
                    }

                    if (notif.urgency !== NotificationUrgency.Low) {
                        notifSound.running = false
                        notifSound.running = true
                    }

                    notif.tracked = true
                    panelWindow.activeNotif = notif
                    notificationLifetime.restart()
                }
            }

            Timer {
                id: notificationLifetime
                interval: 4000
                repeat: false
                onTriggered: {
                    if (panelWindow.activeNotif) {
                        panelWindow.activeNotif.expire()
                        panelWindow.activeNotif = null
                    }
                }
            }

            Timer {
                id: layoutReloadDelay
                interval: 50
                repeat: false
                onTriggered: {
                    layoutIcon.source = ""
                    Qt.callLater(() => {
                        layoutIcon.source = "file://" + panelWindow.layoutSvgPath
                    })
                }
            }

            FileView {
                id: layoutWatcher
                path: panelWindow.layoutSvgPath
                watchChanges: true
                onFileChanged: {
                    layoutReloadDelay.restart()
                    layoutWatcher.reload()
                }
            }

            Connections {
                target: Hyprland
                function onRawEvent(event) {
                    if (event.name === "activewindow" ||
                        event.name === "activewindowv2" ||
                        event.name === "windowtitle" ||
                        event.name === "windowtitlev2" ||
                        event.name === "workspace" ||
                        event.name === "workspacev2" ||
                        event.name === "focusedmon" ||
                        event.name === "closewindow") {
                        windowQuery.running = true
                    } else if (event.name === "activelayout") {
                        layoutReloadDelay.restart()
                    }
                }
            }

            Item {
                id: pill
                anchors.top: parent.top
                anchors.topMargin: 0
                anchors.horizontalCenter: parent.horizontalCenter

                // Радиус верхних изгибов и нижних скруглений
                property real earRadius: 14
                property bool showingNotification: panelWindow.activeNotif !== null
                property real bottomRadius: panelWindow.viewState >= 2 ? 22 : (panelWindow.viewState === 1 ? 20 : 18)
                property color fillColor: panelWindow.viewState > 0 || showingNotification ? Palette.panelExpanded : Palette.panelCollapsed
                property color strokeColor: (panelWindow.viewState >= 2 || showingNotification)
                    ? Palette.borderPreview
                    : (panelWindow.viewState === 1 ? Palette.surfaceActive : Palette.border)

                readonly property real compactWorkspaceWidth: {
                    let count = panelWindow.sortedWorkspaces.length
                    return count > 0 ? count * 24 + (count - 1) * compactWsRow.spacing : 0
                }
                property real innerWidth: panelWindow.viewState >= 2
                    ? 520
                    : Math.max(180, compactWorkspaceWidth * 2
                        + compactTimeText.effectiveTextWidth + 50)

                width: (showingNotification ? notificationCard.implicitWidth : innerWidth) + earRadius * 2
                height: showingNotification ? 64 : (panelWindow.viewState === 4
                    ? calculatorPanel.implicitHeight + 24
                    : (panelWindow.viewState === 3
                        ? chatPanel.implicitHeight + 24
                        : (panelWindow.viewState === 2
                            ? expandedMenu.implicitHeight + 28
                            : (panelWindow.viewState === 1
                                ? previewMenu.implicitHeight + 24
                                : 44))))
                clip: true

                Behavior on width {
                    NumberAnimation {
                        duration: Palette.motionSpatial
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: Palette.motionSpatial
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on bottomRadius {
                    NumberAnimation {
                        duration: Palette.motionStandard
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on fillColor {
                    ColorAnimation { duration: Palette.motionStandard }
                }
                Behavior on strokeColor {
                    ColorAnimation { duration: Palette.motionStandard }
                }

                // Отрисовка фигуры
                Canvas {
                    id: notchCanvas
                    anchors.fill: parent

                    property real earR: pill.earRadius
                    property real botR: pill.bottomRadius
                    property color bg: pill.fillColor
                    property color brd: pill.strokeColor

                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onEarRChanged: requestPaint()
                    onBotRChanged: requestPaint()
                    onBgChanged: requestPaint()
                    onBrdChanged: requestPaint()

                    onPaint: {
                        let ctx = getContext("2d")
                        let w = width
                        let h = height
                        let lw = 1
                        let half = lw / 2
                        let ear = Math.min(earR, h * 0.45)
                        let bot = Math.min(botR, h * 0.55, (w - ear * 2) * 0.5)

                        ctx.clearRect(0, 0, w, h)

                        function buildContour() {
                            ctx.beginPath()
                            // Левый верхний изгиб
                            ctx.moveTo(0, half)
                            ctx.arc(0, ear + half, ear, -Math.PI / 2, 0, false)
                            // Левая стенка и нижний левый угол
                            ctx.lineTo(ear, h - bot - half)
                            ctx.arc(ear + bot, h - bot - half, bot, Math.PI, Math.PI / 2, true)
                            // Нижняя грань и нижний правый угол
                            ctx.lineTo(w - ear - bot, h - half)
                            ctx.arc(w - ear - bot, h - bot - half, bot, Math.PI / 2, 0, true)
                            // Правая стенка и правый изгиб
                            ctx.lineTo(w - ear, ear + half)
                            ctx.arc(w, ear + half, ear, Math.PI, Math.PI * 1.5, false)
                        }

                        buildContour()
                        ctx.lineTo(w, 0)
                        ctx.lineTo(0, 0)
                        ctx.closePath()
                        ctx.fillStyle = bg
                        ctx.fill()

                        buildContour()
                        ctx.strokeStyle = brd
                        ctx.lineWidth = lw
                        ctx.stroke()
                    }
                }

                HoverHandler {
                    id: pillHover
                    enabled: !pill.showingNotification
                    onHoveredChanged: {
                        if (!hovered && !expandedMenu.keepOpen) {
                            panelWindow.fullOpen = false
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onClicked: {
                        if (panelWindow.viewState === 1) {
                            panelWindow.fullOpen = true
                        } else if (panelWindow.viewState === 2) {
                            panelWindow.fullOpen = false
                        }
                    }
                }

                // --- СВЕРНУТОЕ СОСТОЯНИЕ ---
                Item {
                    id: compactHeader
                    anchors {
                        top: parent.top
                        topMargin: 7
                        left: parent.left
                        leftMargin: pill.earRadius + 8
                        right: parent.right
                        rightMargin: pill.earRadius + 8
                    }
                    height: 30

                    opacity: (panelWindow.viewState === 0 && !pill.showingNotification) ? 1.0 : 0.0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Palette.motionFast
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        id: compactTimeSurface
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(parent.width - compactWsRow.width - layoutIcon.width - 26, Math.max(108, compactTimeText.effectiveTextWidth + 26))
                        height: 30
                        radius: 15
                        color: Palette.surfaceSubtle
                        border.color: Palette.borderSubtle
                        border.width: 1
                    }

                    Row {
                        id: compactWsRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Repeater {
                            model: panelWindow.sortedWorkspaces

                            Rectangle {
                                id: wsBadge
                                required property var modelData
                                property bool isFocused: Hyprland.focusedWorkspace
                                    && Hyprland.focusedWorkspace.id === modelData.id

                                width: isFocused ? 26 : 10
                                height: 10
                                radius: 5

                                Behavior on width {
                                    NumberAnimation {
                                        duration: 480
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on radius {
                                    NumberAnimation {
                                        duration: Palette.motionStandard
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                color: isFocused
                                    ? Palette.surfaceActiveIcon
                                    : (wsMouse.containsMouse ? Palette.surfaceHover : Palette.borderMuted)
                                border.color: isFocused ? Palette.borderStrong : Palette.borderMuted
                                border.width: 1

                                Behavior on color {
                                    ColorAnimation { duration: 360 }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: 360 }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: wsBadge.modelData.id
                                    visible: wsBadge.isFocused || wsMouse.containsMouse
                                    color: Palette.textPrimary
                                    font.family: "Google Sans"
                                    font.pixelSize: 9
                                    font.bold: true
                                }

                                MouseArea {
                                    id: wsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Hyprland.dispatch("workspace " + wsBadge.modelData.id)
                                }
                            }
                        }
                    }

                    Text {
                        id: compactTimeText

                        readonly property real maxTextWidth: 280
                        readonly property real effectiveTextWidth: Math.min(implicitWidth, maxTextWidth)
                        readonly property bool showMedia: panelWindow.mediaPlaying && panelWindow.mediaTitle !== ""
                        property string timeString: Qt.formatTime(new Date(), "HH:mm")

                        anchors {
                            verticalCenter: parent.verticalCenter
                            horizontalCenter: parent.horizontalCenter
                        }
                        width: effectiveTextWidth
                        horizontalAlignment: Text.AlignHCenter
                        text: showMedia ? panelWindow.mediaTitle : timeString
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        color: Palette.textSecondary
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Image {
                        id: layoutIcon
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        source: "file://" + panelWindow.layoutSvgPath
                        cache: false
                        smooth: true
                        antialiasing: true
                        fillMode: Image.PreserveAspectFit

                        property real dpr: Screen.devicePixelRatio || 1.0
                        sourceSize.width: Math.round(18 * dpr)
                        sourceSize.height: Math.round(18 * dpr)
                    }

                    Timer {
                        interval: 1000
                        repeat: true
                        running: panelWindow.viewState === 0
                        triggeredOnStart: true
                        onTriggered: compactTimeText.timeString = Qt.formatTime(new Date(), "HH:mm")
                    }
                }

                PreviewMenu {
                    id: previewMenu
                    anchors {
                        top: parent.top
                        topMargin: 12
                        left: parent.left
                        leftMargin: 14 + pill.earRadius
                        right: parent.right
                        rightMargin: 14 + pill.earRadius
                    }

                    workspaces: panelWindow.sortedWorkspaces
                    activeClass: panelWindow.activeClass
                    mediaPlayer: panelWindow.mediaPlayer

                    opacity: panelWindow.viewState === 1 ? 1.0 : 0.0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Palette.motionStandard
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                NotificationPill {
                    id: notificationCard
                    anchors {
                        top: parent.top
                        bottom: parent.bottom
                        left: parent.left
                        leftMargin: pill.earRadius
                        right: parent.right
                        rightMargin: pill.earRadius
                    }
                    notification: panelWindow.activeNotif
                    opacity: pill.showingNotification ? 1.0 : 0.0
                    visible: opacity > 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Palette.motionStandard
                            easing.type: Easing.OutCubic
                        }
                    }
                    onClicked: {
                        let notification = panelWindow.activeNotif
                        if (!notification) return

                        if (notification.actions && notification.actions.length > 0) {
                            notification.actions[0].invoke()
                        }
                        notification.dismiss()
                        panelWindow.activeNotif = null
                    }
                }

                Calculator {
                    id: calculatorPanel
                    anchors {
                        top: parent.top
                        topMargin: 12
                        left: parent.left
                        leftMargin: 14 + pill.earRadius
                        right: parent.right
                        rightMargin: 14 + pill.earRadius
                    }
                    visible: panelWindow.calculatorVisible
                    onCloseRequested: panelWindow.calculatorVisible = false
                }

                // Диалог с LLM встроен в ту же поверхность, что и меню.
                ChatPanel {
                    id: chatPanel
                    anchors {
                        top: parent.top
                        topMargin: 12
                        left: parent.left
                        leftMargin: 14 + pill.earRadius
                        right: parent.right
                        rightMargin: 14 + pill.earRadius
                    }
                    hostWindow: panelWindow
                    visible: panelWindow.chatVisible
                    onCloseRequested: chatPanel.hide()
                }

                // --- РАЗВЕРНУТОЕ СОСТОЯНИЕ ---
                ExpandedMenu {
                    id: expandedMenu
                    anchors {
                        top: parent.top
                        topMargin: 12
                        left: parent.left
                        leftMargin: 14 + pill.earRadius
                        right: parent.right
                        rightMargin: 14 + pill.earRadius
                    }

                    parentWindow: panelWindow
                    activeTitle: panelWindow.activeTitle
                    activeClass: panelWindow.activeClass
                    workspaces: panelWindow.sortedWorkspaces

                    opacity: panelWindow.viewState === 2 ? 1.0 : 0.0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Palette.motionStandard
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }
}
