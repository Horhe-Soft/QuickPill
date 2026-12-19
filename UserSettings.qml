pragma Singleton
import QtQuick

QtObject {
    property string modelText: "google/gemma-4-26b-a4b-it"
    property string modelImage: "google/gemma-3-4b-it"

    // Ссылка как пример, подходит любая совместимая с OpenAI API
    property string apiUrl: "https://routerai.ru/api/v1/chat/completions"
}
