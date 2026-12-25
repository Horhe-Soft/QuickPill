import QtQuick

Item {
    id: root

    width: 0
    height: 0
    visible: false

    property bool highlighted: false

    function pulse() {
        pulseAnimation.stop()
        highlighted = false
        pulseAnimation.start()
    }

    SequentialAnimation {
        id: pulseAnimation
        loops: 2

        PropertyAction {
            target: root
            property: "highlighted"
            value: true
        }
        PauseAnimation { duration: 240 }
        PropertyAction {
            target: root
            property: "highlighted"
            value: false
        }
        PauseAnimation { duration: 240 }
    }
}
