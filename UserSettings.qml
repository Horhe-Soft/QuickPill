pragma Singleton
import QtQuick

// Настройки моделей и адреса API для ChatPanel.qml.
QtObject {
    property string modelText: "google/gemma-4-26b-a4b-it"
    property string modelImage: "google/gemma-3-4b-it"

    property string apiUrl: "https://routerai.ru/api/v1/chat/completions"
}
