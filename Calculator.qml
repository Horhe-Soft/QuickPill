import QtQuick
import QtQuick.Layouts
import "Palette.js" as Palette

Item {
    id: root

    signal closeRequested()

    property string expression: ""
    property bool justEvaluated: false
    property bool hasError: false

    implicitWidth: 520
    implicitHeight: 480

    function parseExpression(source) {
        let position = 0
        function skipSpaces() {
            while (source[position] === " ") position++
        }
        function number() {
            skipSpaces()
            let start = position
            let digits = false
            while (source[position] >= "0" && source[position] <= "9") {
                position++
                digits = true
            }
            if (source[position] === ".") {
                position++
                while (source[position] >= "0" && source[position] <= "9") {
                    position++
                    digits = true
                }
            }
            if (!digits) throw new Error("number expected")
            return Number(source.slice(start, position))
        }
        function factor() {
            skipSpaces()
            if (source[position] === "+") { position++; return factor() }
            if (source[position] === "-") { position++; return -factor() }
            return number()
        }
        function term() {
            let result = factor()
            while (true) {
                skipSpaces()
                let op = source[position]
                if (op !== "*" && op !== "/") break
                position++
                let right = factor()
                if (op === "/" && right === 0) throw new Error("division by zero")
                result = op === "*" ? result * right : result / right
            }
            return result
        }
        function sum() {
            let result = term()
            while (true) {
                skipSpaces()
                let op = source[position]
                if (op !== "+" && op !== "-") break
                position++
                let right = term()
                result = op === "+" ? result + right : result - right
            }
            return result
        }
        let result = sum()
        skipSpaces()
        if (position !== source.length || !isFinite(result)) throw new Error("invalid expression")
        return String(Number(result.toPrecision(12)))
    }

    function press(key) {
        if (key === "C") {
            expression = ""
            hasError = false
            justEvaluated = false
            return
        }
        if (key === "⌫") {
            if (hasError || justEvaluated) expression = ""
            else expression = expression.slice(0, -1)
            hasError = false
            justEvaluated = false
            return
        }
        if (key === "=") {
            if (expression === "") return
            try {
                expression = parseExpression(expression)
                hasError = false
                justEvaluated = true
            } catch (error) {
                expression = "Ошибка"
                hasError = true
                justEvaluated = true
            }
            return
        }
        let value = key === "×" ? "*" : (key === "÷" ? "/" : (key === "−" ? "-" : key))
        if (hasError || (justEvaluated && !"+-*/".includes(value))) {
            expression = ""
            hasError = false
            justEvaluated = false
        } else if (justEvaluated) {
            justEvaluated = false
        }
        let last = expression.slice(-1)
        if (value === ".") {
            let currentNumber = expression.split(/[+\-*/]/).pop()
            if (currentNumber.includes(".")) return
            if (currentNumber === "") value = "0."
        } else if ("+-*/".includes(value)) {
            if (expression === "" && value !== "-") return
            if ("+-*/".includes(last)) expression = expression.slice(0, -1)
        }
        expression += value
    }

    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Palette.surfaceMenu
        border.color: Palette.borderPreview
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: Palette.surfaceSubtle

                    Text {
                        anchors.centerIn: parent
                        text: "󰃬"
                        color: Palette.textSecondary
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: "Калькулятор"
                        color: Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.hasError ? "Проверьте выражение"
                            : (root.justEvaluated ? "Результат" : "Быстрые вычисления")
                        color: Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 10
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    id: closeButton
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeMouse.containsMouse ? Palette.surfaceActive : "transparent"
                    z: 2
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: Palette.textMuted
                        font.pixelSize: 18
                    }
                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Palette.border
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                radius: 14
                color: Palette.surface
                border.color: Palette.borderSubtle
                border.width: 1
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                    text: root.expression === "" ? "0" : root.expression.replace(/\*/g, "×").replace(/\//g, "÷").replace(/-/g, "−")
                    color: root.hasError ? Palette.textMuted : Palette.textPrimary
                    font.family: "Google Sans"
                    font.pixelSize: 30
                    font.weight: Font.Medium
                    maximumLineCount: 1
                    elide: Text.ElideLeft
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: 420
                Layout.fillHeight: true
                Layout.alignment: Qt.AlignHCenter
                columns: 4
                rowSpacing: 8
                columnSpacing: 8
                Repeater {
                    model: ["C", "⌫", "÷", "×", "7", "8", "9", "−", "4", "5", "6", "+", "1", "2", "3", ".", "0", "="]
                    Rectangle {
                        id: key
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 48
                        Layout.columnSpan: modelData === "0" || modelData === "=" ? 2 : 1
                        radius: 15
                        property bool isAccent: modelData === "="
                        property bool isOperator: ["÷", "×", "−", "+"].includes(modelData)
                        color: isAccent
                            ? (keyMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive)
                            : (keyMouse.containsMouse ? Palette.surfaceHover : Palette.surface)
                        border.color: isAccent ? Palette.borderStrong : (keyMouse.containsMouse ? Palette.borderHover : Palette.borderSubtle)
                        border.width: 1
                        Text {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: key.modelData
                            color: key.isAccent || key.isOperator ? Palette.textPrimary : Palette.textSecondary
                            font.family: "Google Sans"
                            font.pixelSize: key.modelData.length > 1 ? 15 : 17
                            font.weight: key.isAccent ? Font.DemiBold : Font.Medium
                        }
                        MouseArea {
                            id: keyMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.press(key.modelData)
                        }
                    }
                }
            }
        }
    }
}
