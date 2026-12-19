import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "Palette.js" as Palette

PopupWindow {
    id: root

    // Просьба закрыть панель: приходит по Esc, по кнопке × и когда popup
    // завершил композитор. shell.qml в ответ сбрасывает chatVisible.
    signal closeRequested()

    // --- Настройки запроса ---
    property string systemPrompt: "You are a personal assistant in a compact desktop panel. Respond in Russian unless the user asks otherwise. Be concise and to the point, and use markdown for lists and code. Take the user’s environment into account — Arch Linux, Hyprland + Quickshell."
    property string imagePrompt: "You see one image. Answer with text from image; text quoted from the image keeps its original language. Transcribe the readable text of the image verbatim, preserving line breaks, punctuation and code; put code and error messages in fenced blocks. Return the transcription alone, without commentary, unless the user asks what it means. Never invent text or details that are not in the image; if something is unreadable, say so in one short phrase. No preambles. Be concise, use markdown for structure. Keep the original word order."

    // Модели и адрес API вынесены в UserSettings.qml.
    readonly property string modelText: UserSettings.modelText
    readonly property string modelImage: UserSettings.modelImage
    property string apiUrl: UserSettings.apiUrl
    property bool reasoningEnabled: Quickshell.env("CHAT_REASONING") !== "0"
    property int maxTokens: 2048
    property int historyLimit: 30

    // Ключ читается из окружения. Если его там нет, скрипт запроса попробует
    // взять его из ~/.config/API/env — так же, как scripts/token-stats.sh.
    property string apiKey: {
        const names = ["QUICKSHELL_CHAT_API_KEY"]
        for (let i = 0; i < names.length; i++) {
            const value = Quickshell.env(names[i])
            if (value && value.trim() !== "") return value.trim()
        }
        return ""
    }

    // --- Состояние диалога ---
    readonly property string draft: inputField.text

    // Состояние «панель открыта». Декларативный binding на visible здесь не
    // годится: popup может закрыть сам композитор (при потере фокуса), такая
    // запись ломает binding, и после этого панель перестаёт открываться.
    // Поэтому владелец состояния — chatVisible в shell.qml, а окно получает
    // show()/hide() императивно.
    property bool opened: false

    function show() {
        root.opened = true
        if (!root.visible) root.visible = true
    }

    function hide() {
        root.opened = false
        if (root.visible) root.visible = false
    }

    // Окон панели может быть несколько (по одному на экран), и у каждого
    // свой экземпляр чата. Имя файла строится от экрана, чтобы два запроса
    // на разных мониторах не перетирали тело друг друга.
    readonly property string instanceKey: {
        const host = root.anchor.window
        return host && host.screen ? String(host.screen.name) : "main"
    }

    // Тело запроса и служебные файлы диалога лежат в runtime-каталоге.
    // Каталог заводится при старте панели (см. storageDirProc ниже).
    readonly property string storageDir:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/chat_overlay"
    readonly property string payloadPath: root.storageDir
        + "/quickshell-chat-" + Quickshell.shellId + "-" + root.instanceKey + ".json"

    property bool streaming: false
    property int streamIndex: -1
    property int pendingUserIndex: -1
    property string streamContent: ""
    property string streamReasoning: ""
    property string rawOutput: ""
    property string stderrText: ""
    property string errorText: ""
    property bool followTail: true

    // Тело запроса записывается в файл, а сам запрос стартует по сигналу
    // FileView.onSaved — иначе curl может открыть файл раньше записи.
    property bool pendingRequest: false

    // Запрос изображения из буфера обмена: пока читается буфер, кнопка «+»
    // показывает многоточие, а повторные нажатия игнорируются.
    property bool imagePending: false
    property string imageError: ""
    property string imagePrefix: ""
    // Отдельный признак текущего запроса: в заголовке видно, какая модель отвечает.
    property bool imageStream: false

    // Общее начало имён файлов-картинок этого экземпляра панели. По нему же
    // чистятся временные файлы при очистке диалога.
    readonly property string clipBase: root.storageDir + "/clip-"
        + Quickshell.shellId + "-" + root.instanceKey + "-"

    implicitWidth: 440
    implicitHeight: 540
    color: "transparent"
    grabFocus: true

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(() => {
                inputField.forceActiveFocus()
                chatList.positionViewAtEnd()
            })
            return
        }

        // Скрытие не прерывает ответ: панель открывается по хоткею, и
        // случайное повторное нажатие не должно терять уже заданный вопрос.
        // Прервать запрос можно кнопкой «Стоп», а зависшее соединение
        // отсекает stallTimer.

        // Если окно закрыл не наш hide(), а композитор, opened остался true.
        // Возвращаем состояние наверх, чтобы chatVisible не разошёлся с окном.
        if (!root.opened) return
        root.opened = false
        root.closeRequested()
    }

    // Скрипт запроса: ключ из окружения или из ~/.config/API/env, тело — из
    // временного файла (в переменную окружения длинная история не влезет).
    readonly property string curlScript: [
        "key=\"${QS_KEY:-}\"",
        "if [ -z \"$key\" ]; then",
        "    env_file=\"${XDG_CONFIG_HOME:-$HOME/.config}/API/env\"",
        "    if [ -r \"$env_file\" ]; then",
        "        set -a; . \"$env_file\" >/dev/null 2>&1; set +a",
        "    fi",
        "    key=\"${QUICKSHELL_CHAT_API_KEY}\"",
        "fi",
        "if [ -z \"$key\" ]; then",
        "    rm -f \"$QS_PAYLOAD_FILE\"",
        "    echo 'Не задан API_KEY (переменная окружения или ~/.config/API/env)' >&2",
        "    exit 3",
        "fi",
        "curl -sS -N --fail-with-body \\",
        "    --connect-timeout 10 --max-time 180 \\",
        "    -H 'Content-Type: application/json' \\",
        "    -H \"Authorization: Bearer $key\" \\",
        "    --data-binary @\"$QS_PAYLOAD_FILE\" \"$QS_URL\"",
        "code=$?",
        "rm -f \"$QS_PAYLOAD_FILE\"",
        "printf '\\n'",
        "exit $code"
    ].join("\n")

    // Изображение из буфера обмена: wl-paste определяет MIME-тип картинки,
    // складывает её в файл (нужен для превью в пузыре) и печатает три строки —
    // mime, путь, base64. Base64 уходит в тело запроса как data URL.
    // Большие скриншоты пережимаются в JPEG: в base64 они иначе весят
    // несколько мегабайт, а API ограничивает размер запроса.
    readonly property string clipboardScript: [
        "mime=$(wl-paste --list-types 2>/dev/null | grep -m1 '^image/' || true)",
        "if [ -z \"$mime\" ]; then",
        "    printf 'ERR|%s\\n' 'В буфере обмена нет изображения'",
        "    exit 3",
        "fi",
        "case \"${mime#image/}\" in",
        "    jpeg|jpg) ext=jpg ;;",
        "    png|gif|webp|bmp) ext=\"${mime#image/}\" ;;",
        "    *) ext=img ;;",
        "esac",
        "file=\"$QS_IMAGE_PREFIX.$ext\"",
        "if ! wl-paste --type \"$mime\" > \"$file\" 2>/dev/null || [ ! -s \"$file\" ]; then",
        "    rm -f \"$file\"",
        "    printf 'ERR|%s\\n' 'Не удалось прочитать изображение из буфера обмена'",
        "    exit 4",
        "fi",
        "# Сжатие: только если файл большой и есть ImageMagick.",
        "if [ \"$(wc -c < \"$file\")\" -gt 1200000 ] && command -v magick >/dev/null 2>&1; then",
        "    small=\"$QS_IMAGE_PREFIX-small.jpg\"",
        "    if magick \"$file\" -auto-orient -resize '1568x1568>' -strip -quality 82 \"$small\" 2>/dev/null; then",
        "        rm -f \"$file\"",
        "        file=\"$small\"",
        "        mime=image/jpeg",
        "    else",
        "        rm -f \"$small\"",
        "    fi",
        "fi",
        "printf '%s\\n' \"$mime\"",
        "printf '%s\\n' \"$file\"",
        "base64 -w0 \"$file\"",
        "printf '\\n'"
    ].join("\n")

    // Тело запроса удобнее собирать на стороне QML и писать файлом:
    // так история диалога не ограничена длиной переменной окружения.
    FileView {
        id: payloadFile
        path: root.payloadPath
        blockWrites: true
        preload: false
        onSaved: {
            if (root.pendingRequest) root.startRequest()
        }
        onSaveFailed: {
            if (!root.pendingRequest) return
            root.pendingRequest = false
            root.failRequest("Не удалось сохранить тело запроса в " + root.payloadPath)
        }
    }

    ListModel {
        id: chatModel
    }

    // --- Запрос к API ---

    function submit(value) {
        const text = String(value === undefined ? root.draft : value).trim()
        if (text === "" || root.streaming) return

        root.imageStream = false
        root.followTail = true
        chatModel.append({ kind: "user", text: text, thought: "", streaming: false, active: true, image: "" })
        chatModel.append({ kind: "assistant", text: "", thought: "", streaming: true, active: true, image: "" })

        root.streamIndex = chatModel.count - 1
        root.pendingUserIndex = root.streamIndex - 1
        root.streamContent = ""
        root.streamReasoning = ""
        root.rawOutput = ""
        root.stderrText = ""
        root.errorText = ""
        root.streaming = true

        inputField.text = ""
        root.pendingRequest = true
        payloadFile.setText(root.buildPayload())

        Qt.callLater(() => {
            chatList.positionViewAtEnd()
            inputField.forceActiveFocus()
        })
    }

    function startRequest() {
        root.pendingRequest = false
        chatProc.environment = {
            QS_KEY: root.apiKey,
            QS_URL: root.apiUrl,
            QS_PAYLOAD_FILE: root.payloadPath
        }
        chatProc.running = true
    }

    // Общий путь для ошибок, возникших до отправки запроса.
    function failRequest(reason) {
        root.streaming = false
        if (root.streamIndex >= 0 && root.streamIndex < chatModel.count) chatModel.remove(root.streamIndex)
        if (root.pendingUserIndex >= 0 && root.pendingUserIndex < chatModel.count) {
            chatModel.setProperty(root.pendingUserIndex, "active", false)
        }
        chatModel.append({ kind: "error", text: reason, thought: "", streaming: false, active: false, image: "" })
        root.streamIndex = -1
        root.pendingUserIndex = -1
        Qt.callLater(() => chatList.positionViewAtEnd())
    }

    function send() {
        root.submit(root.draft)
    }

    function buildPayload() {
        const messages = [{ role: "system", content: root.systemPrompt }]
        const start = Math.max(0, chatModel.count - root.historyLimit)

        for (let i = start; i < chatModel.count; i++) {
            const entry = chatModel.get(i)
            if (!entry.active) continue
            if (entry.kind !== "user" && entry.kind !== "assistant") continue
            if (entry.text.trim() === "" && (!entry.image || entry.image === "")) continue
            // Вопрос с картинкой уходил в vision-модель; в текстовой истории
            // от него остаётся только подпись, иначе ответ модели повисает без вопроса.
            const content = entry.image && entry.image !== ""
                ? "[изображение] " + entry.text
                : entry.text
            messages.push({ role: entry.kind, content: content })
        }

        const payload = {
            model: root.modelText,
            messages: messages,
            max_tokens: root.maxTokens,
            stream: true
        }
        if (root.reasoningEnabled) payload.reasoning = { enabled: true }
        return JSON.stringify(payload)
    }

    // --- Изображение из буфера обмена ---

    function submitImage() {
        if (root.streaming || root.imagePending) return
        root.imagePending = true
        root.imageError = ""
        // Уникальный префикс: старые пузыри должны показывать свои файлы,
        // поэтому путь нельзя переиспользовать между запросами.
        root.imagePrefix = root.clipBase + Date.now()
        clipboardProc.environment = { QS_IMAGE_PREFIX: root.imagePrefix }
        clipboardProc.running = true
        clipboardGuard.restart()
    }

    function clipboardFailed(reason) {
        root.imagePending = false
        clipboardGuard.stop()
        const message = String(reason).trim() !== ""
            ? String(reason).trim()
            : "Не удалось прочитать изображение из буфера обмена"
        chatModel.append({ kind: "error", text: message, thought: "", streaming: false, active: false, image: "" })
        root.followTail = true
        Qt.callLater(() => chatList.positionViewAtEnd())
    }

    function handleClipboard(output) {
        if (!root.imagePending) return
        root.imagePending = false
        clipboardGuard.stop()

        // Ошибка приходит на stdout с меткой ERR|, а успех — три строки:
        // mime, путь, base64 (см. clipboardScript).
        const text = String(output)
        if (text.indexOf("ERR|") === 0) {
            root.clipboardFailed(text.slice(4))
            return
        }

        const mimeEnd = text.indexOf("\n")
        const pathEnd = mimeEnd < 0 ? -1 : text.indexOf("\n", mimeEnd + 1)
        if (mimeEnd < 0 || pathEnd < 0) {
            root.clipboardFailed(root.imageError)
            return
        }

        const mime = text.slice(0, mimeEnd).trim()
        const imagePath = text.slice(mimeEnd + 1, pathEnd).trim()
        const base64 = text.slice(pathEnd + 1).replace(/\s+/g, "")
        if (mime === "" || imagePath === "" || base64 === "") {
            root.clipboardFailed(root.imageError)
            return
        }

        if (root.streaming) {
            root.clipboardFailed("Дождитесь ответа, чтобы отправить изображение")
            return
        }

        root.sendImageRequest(mime, imagePath, base64)
    }

    // Системная инструкция берётся из imagePrompt, а история диалога сюда не
    // входит: модель изображений отвечает на конкретный кадр и вопрос к нему.
    // reasoning намеренно не отправляется — vision-модель может его не понимать.
    function buildImagePayload(mime, base64, prompt) {
        return JSON.stringify({
            model: root.modelImage,
            messages: [
                { role: "system", content: root.imagePrompt },
                {
                    role: "user",
                    content: [
                        { type: "text", text: prompt },
                        {
                            type: "image_url",
                            image_url: { url: "data:" + mime + ";base64," + base64 }
                        }
                    ]
                }
            ],
            max_tokens: root.maxTokens,
            stream: true
        })
    }

    function sendImageRequest(mime, imagePath, base64) {
        const typed = root.draft.trim()
        const prompt = typed !== "" ? typed : ""

        root.followTail = true
        chatModel.append({ kind: "user", text: prompt, thought: "", streaming: false, active: true, image: imagePath })
        chatModel.append({ kind: "assistant", text: "", thought: "", streaming: true, active: true, image: "" })

        root.streamIndex = chatModel.count - 1
        root.pendingUserIndex = root.streamIndex - 1
        root.streamContent = ""
        root.streamReasoning = ""
        root.rawOutput = ""
        root.stderrText = ""
        root.errorText = ""
        root.streaming = true
        root.imageStream = true

        inputField.text = ""
        root.pendingRequest = true
        payloadFile.setText(root.buildImagePayload(mime, base64, prompt))

        Qt.callLater(() => {
            chatList.positionViewAtEnd()
            inputField.forceActiveFocus()
        })
    }

    function handleLine(line) {
        const text = String(line).trim()
        if (text === "") return

        if (text.indexOf("data:") === 0) {
            const body = text.slice(5).trim()
            if (body === "" || body === "[DONE]") return

            let event = null
            try {
                event = JSON.parse(body)
            } catch (error) {
                return
            }

            if (event.error) {
                root.errorText = event.error.message || "Ошибка API"
                return
            }

            const choice = event.choices ? event.choices[0] : null
            const delta = choice ? choice.delta : null
            if (!delta) return

            if (typeof delta.content === "string") root.streamContent += delta.content
            if (typeof delta.reasoning === "string") root.streamReasoning += delta.reasoning
            else if (typeof delta.reasoning_content === "string") root.streamReasoning += delta.reasoning_content
            stallTimer.restart()
            return
        }

        // Строки не в формате SSE — это тело ошибки или ответ без стриминга.
        if (text.charAt(0) !== ":") root.rawOutput += text + "\n"
    }

    function flushStream() {
        if (root.streamIndex < 0 || root.streamIndex >= chatModel.count) return

        const entry = chatModel.get(root.streamIndex)
        if (entry.text !== root.streamContent) {
            chatModel.setProperty(root.streamIndex, "text", root.streamContent)
        }
        if (entry.thought !== root.streamReasoning) {
            chatModel.setProperty(root.streamIndex, "thought", root.streamReasoning)
        }
        if (root.followTail) chatList.positionViewAtEnd()
    }

    function finalize(exitCode) {
        if (!root.streaming) return
        root.streaming = false
        root.flushStream()

        let failure = root.errorText

        if (root.streamContent.trim() === "" && failure === "") {
            const raw = root.rawOutput.trim()
            let parsed = null
            if (raw !== "") {
                try {
                    parsed = JSON.parse(raw)
                } catch (error) {
                    parsed = null
                }
            }

            if (parsed && parsed.choices && parsed.choices[0] && parsed.choices[0].message) {
                // Сервер проигнорировал stream и вернул обычный JSON.
                const message = parsed.choices[0].message
                root.streamContent = message.content || ""
                root.streamReasoning = message.reasoning || message.reasoning_content || ""
                root.flushStream()
            } else if (parsed && parsed.error) {
                failure = parsed.error.message || JSON.stringify(parsed.error)
            } else if (root.stderrText.trim() !== "") {
                failure = root.stderrText.trim()
            } else if (raw !== "") {
                failure = raw
            } else if (exitCode !== 0) {
                failure = "Запрос завершился с кодом " + exitCode
            } else {
                failure = "Пустой ответ модели"
            }
        }

        if (root.streamContent.trim() === "" && failure !== "") {
            // Пустой пузырь убираем, а неудачный вопрос исключаем из истории.
            if (root.streamIndex >= 0 && root.streamIndex < chatModel.count) chatModel.remove(root.streamIndex)
            if (root.pendingUserIndex >= 0 && root.pendingUserIndex < chatModel.count) {
                chatModel.setProperty(root.pendingUserIndex, "active", false)
            }
            chatModel.append({ kind: "error", text: failure, thought: "", streaming: false, active: false, image: "" })
        } else if (root.streamIndex >= 0 && root.streamIndex < chatModel.count) {
            chatModel.setProperty(root.streamIndex, "streaming", false)
        }

        root.streamIndex = -1
        root.pendingUserIndex = -1
        root.rawOutput = ""
        root.stderrText = ""
        if (root.followTail) Qt.callLater(() => chatList.positionViewAtEnd())
    }

    function stopStream() {
        if (!root.streaming) return
        root.streaming = false
        chatProc.running = false

        if (root.streamContent.trim() !== "") {
            root.flushStream()
            if (root.streamIndex >= 0 && root.streamIndex < chatModel.count) {
                chatModel.setProperty(root.streamIndex, "streaming", false)
            }
        } else if (root.streamIndex >= 0 && root.streamIndex < chatModel.count) {
            // Ответа нет — пустой пузырь убираем, а вопрос исключаем из истории.
            chatModel.remove(root.streamIndex)
            if (root.pendingUserIndex >= 0 && root.pendingUserIndex < chatModel.count) {
                chatModel.setProperty(root.pendingUserIndex, "active", false)
            }
        }

        root.streamIndex = -1
        root.pendingUserIndex = -1
        root.rawOutput = ""
        root.stderrText = ""
    }

    function clear() {
        if (root.streaming) root.stopStream()
        root.imagePending = false
        clipboardGuard.stop()
        chatModel.clear()
        // Превью в ленте — в runtime каталоге.
        // Шаблон ограничен именем экземпляра, чужие файлы не трогаем.
        clipCleanup.environment = { QS_CLIP_BASE: root.clipBase }
        clipCleanup.command = ["sh", "-c", "rm -f -- \"$QS_CLIP_BASE\"*"]
        clipCleanup.running = true
        root.imageStream = false
        root.errorText = ""
        root.streamContent = ""
        root.streamReasoning = ""
        inputField.text = ""
    }

    function isNearBottom() {
        return chatList.contentY + chatList.height >= chatList.contentHeight - 48
    }

    // TextEdit с MarkdownText в Qt6 ведёт себя не так, как нужно в узкой панели:
    //   * картинки ![](..) рисуются в натуральную величину и выходят за край
    //     (до внутренних элементов QTextDocument из QML не дотянуться —
    //     TextEdit.children пуст, поэтому clip просто отрезал кадр);
    //   * код-блоки (```) не переносятся вообще: Qt помечает их строки
    //     некразрывными, и никакой wrapMode этого не меняет.
    // Поэтому разбираем ответ на блоки в исходном порядке: обычный текст,
    // картинки и код. Картинки рисуем отдельными Image, код — обычным
    // PlainText-TextEdit, который переносится нормально.
    // Возвращает массив { type: "text", text }
    //               | { type: "image", alt, url }
    //               | { type: "code", text, lang }.
    function splitMarkdownBlocks(source) {
        const src = String(source === undefined ? "" : source)
        const blocks = []
        let buffer = ""
        let i = 0

        function flush() {
            if (buffer.trim() === "") { buffer = ""; return }
            blocks.push({ type: "text", text: buffer })
            buffer = ""
        }

        while (i < src.length) {
            // Код-фенс забираем отдельным блоком без самих ```: внутри него
            // ![](...) — пример синтаксиса, а не картинка, а PlainText-TextEdit
            // переносит длинные строки кода, в отличие от MarkdownText.
            if (src.startsWith("```", i) || src.startsWith("~~~", i)) {
                const marker = src.slice(i, i + 3)
                const bodyStart = i + 3
                const end = src.indexOf(marker, bodyStart)
                // Незакрытый фенс — обычное дело посреди стрима: показываем всё
                // до конца как код, чтобы текст не прыгал при появлении ```.
                if (end === -1) {
                    flush()
                    blocks.push({ type: "code", text: src.slice(bodyStart), lang: "" })
                    i = src.length
                } else {
                    flush()
                    const body = src.slice(bodyStart, end)
                    const newline = body.indexOf("\n")
                    // Первая строка после ``` — язык (bash, python); в текст не идёт.
                    const lang = newline === -1 ? body.trim() : body.slice(0, newline).trim()
                    const code = newline === -1 ? "" : body.slice(newline + 1)
                    blocks.push({ type: "code", text: code.replace(/\n$/, ""), lang: lang })
                    i = end + 3
                }
                continue
            }

            // ![alt](url) — только с непустым url без пробелов и с закрытой
            // скобкой; иначе оставляем как есть и получаем обычный текст.
            if (src[i] === "!" && src[i + 1] === "[") {
                const closeAlt = src.indexOf("]", i + 2)
                if (closeAlt !== -1 && src[closeAlt + 1] === "(") {
                    const closeUrl = src.indexOf(")", closeAlt + 2)
                    if (closeUrl !== -1) {
                        const url = src.slice(closeAlt + 2, closeUrl)
                        if (url !== "" && !/\s/.test(url)) {
                            flush()
                            blocks.push({ type: "image", alt: src.slice(i + 2, closeAlt), url: url })
                            i = closeUrl + 1
                            continue
                        }
                    }
                }
            }

            buffer += src[i]
            i += 1
        }

        flush()
        return blocks
    }

    // FileView не создаёт промежуточные каталоги, поэтому каталог для файлов
    // готовится отдельным процессом. Права 700: в теле запроса лежит история
    // диалога.
    Process {
        id: storageDirProc
        running: true
        command: ["mkdir", "-p", "-m", "700", root.storageDir]
    }

    Process {
        id: chatProc
        command: ["sh", "-c", root.curlScript]
        stdout: SplitParser {
            onRead: data => root.handleLine(data)
        }
        stderr: SplitParser {
            onRead: data => root.stderrText += data + "\n"
        }
        onExited: (exitCode, exitStatus) => root.finalize(exitCode)
    }

    // StdioCollector копит вывод целиком: SplitParser порезал бы base64 по
    // строкам, а onExited мог бы сработать раньше, чем буфер отдаст текст.
    // Поэтому зависание чтения отсекает отдельный таймер, а ошибки скрипт
    // печатает сам (метка ERR|) и дополнительно в stderr.
    Process {
        id: clipboardProc
        command: ["sh", "-c", root.clipboardScript]
        stdout: StdioCollector {
            id: clipboardOut
            onStreamFinished: root.handleClipboard(clipboardOut.text)
        }
        stderr: SplitParser {
            onRead: data => root.imageError += data + "\n"
        }
    }

    // Если процесс упал, не дойдя до вывода, кнопка не должна залипнуть на «…».
    Timer {
        id: clipboardGuard
        interval: 15000
        onTriggered: {
            if (root.imagePending) root.clipboardFailed(root.imageError)
        }
    }

    Process {
        id: clipCleanup
    }

    // Поток токенов приходит очень часто: обновляем модель не на каждый
    // чанк, а пачкой раз в 80 мс, чтобы не перестраивать разметку зря.
    Timer {
        interval: 80
        repeat: true
        running: root.streaming
        onTriggered: root.flushStream()
    }

    // Подстраховка от зависшего соединения: если сервер перестал присылать
    // данные, запрос прекращается, а уже полученный текст остаётся в истории.
    Timer {
        id: stallTimer
        interval: 45000
        running: root.streaming
        onTriggered: root.stopStream()
    }

    Rectangle {
        id: background
        anchors.fill: parent
        radius: 20
        color: Palette.surfaceMenu
        border.color: Palette.borderPreview
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            // --- Заголовок ---
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: root.streaming ? Palette.surfaceActiveIcon : Palette.surfaceSubtle

                    Behavior on color { ColorAnimation { duration: 150 } }

                    Text {
                        anchors.centerIn: parent
                        text: "󰚩"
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
                        text: "Ассистент"
                        color: Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.streaming
                            ? "печатает…"
                            : (root.imageStream ? root.modelImage : root.modelText)
                        color: Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 10
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        wrapMode: Text.NoWrap
                    }
                }

                Rectangle {
                    id: clearButton
                    Layout.preferredWidth: clearLabel.implicitWidth + 20
                    Layout.preferredHeight: 26
                    radius: 13
                    visible: chatModel.count > 0
                    color: clearMouse.containsMouse ? Palette.surfaceActive : Palette.surface
                    border.color: clearMouse.containsMouse ? Palette.borderHover : Palette.borderSubtle
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 150 } }

                    Text {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: "Очистить"
                        color: clearMouse.containsMouse ? Palette.textPrimary : Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clear()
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
                        font.family: "Google Sans"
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

            // --- Лента сообщений ---
            Item {
                id: listArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ListView {
                    id: chatList
                    anchors.fill: parent
                    anchors.rightMargin: 6
                    model: chatModel
                    spacing: 10
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    bottomMargin: 4

                    onContentYChanged: root.followTail = root.isNearBottom()
                    onMovementStarted: root.followTail = false
                    onMovementEnded: root.followTail = root.isNearBottom()

                    delegate: Item {
                        id: row
                        required property int index
                        required property string kind
                        required property string text
                        required property string thought
                        required property bool streaming
                        required property bool active
                        required property string image

                        property bool thoughtOpen: false

                        // Ответ модели может содержать markdown-картинки и код-блоки:
                        // их вынимаем из текста и рисуем отдельно — иначе Qt рисует
                        // картинки шире пузыря, а код не переносит вообще.
                        // Порядок блоков сохраняется, как в ответе.
                        // Свой вопрос показывается как plain text — его не трогаем.
                        //
                        // Разбор запускается только при "![" или "```": обычный текст
                        // рисуется одним TextEdit, без Repeater, который иначе
                        // пересобирался бы на каждом токене стрима.
                        readonly property bool needsBlocks: row.kind === "assistant"
                            && (text.indexOf("![") !== -1 || text.indexOf("```") !== -1
                                || text.indexOf("~~~") !== -1)
                        readonly property var blocks: row.needsBlocks
                            ? root.splitMarkdownBlocks(text)
                            : []

                        // Есть ли что рисовать отдельным блоком (картинка или код).
                        readonly property bool hasRichBlock: {
                            for (let i = 0; i < row.blocks.length; ++i)
                                if (row.blocks[i].type !== "text") return true
                            return false
                        }

                        // Код — плашка во всю ширину пузыря: строки кода по своей
                        // природе длинные, иначе он встанет в несколько узких строк.
                        // Заодно это не даёт пузырю схлопнуться, когда в ответе
                        // только код и мерить по тексту нечего.
                        readonly property bool hasCodeBlock: {
                            for (let i = 0; i < row.blocks.length; ++i)
                                if (row.blocks[i].type === "code") return true
                            return false
                        }

                        // Текст для замера ширины: блоки, если есть вставки,
                        // иначе исходный текст. Абзацы переносятся независимо,
                        // поэтому implicitWidth при Wrap даёт нужную строку.
                        readonly property string measureText: {
                            if (!row.hasRichBlock)
                                return text
                            const parts = []
                            for (let i = 0; i < row.blocks.length; ++i)
                                if (row.blocks[i].type === "text") parts.push(row.blocks[i].text)
                            return parts.join("\n\n")
                        }

                        // Ширина пузыря: превью своего изображения тоже занимает место,
                        // иначе пузырь сжался бы по короткому тексту и обрезал кадр.
                        readonly property bool hasImageBlock: {
                            if (row.image !== "") return true
                            for (let i = 0; i < row.blocks.length; ++i)
                                if (row.blocks[i].type === "image") return true
                            return false
                        }

                        width: ListView.view ? ListView.view.width : 0
                        height: layout.implicitHeight

                        Column {
                            id: layout
                            width: parent.width
                            spacing: 6

                            // Мысли модели: свёрнуты в чип, разворачиваются по клику.
                            Item {
                                width: parent.width
                                height: thoughtColumn.implicitHeight
                                visible: row.thought !== ""

                                Column {
                                    id: thoughtColumn
                                    width: parent.width
                                    spacing: 6

                                    Rectangle {
                                        width: thoughtLabel.implicitWidth + 18
                                        height: 20
                                        radius: 10
                                        color: Palette.surfaceSubtle
                                        border.color: Palette.borderSubtle
                                        border.width: 1

                                        Text {
                                            id: thoughtLabel
                                            anchors.centerIn: parent
                                            text: row.thoughtOpen ? "Мысли " : "Мысли · " + row.thought.length + " зн."
                                            color: Palette.textTertiary
                                            font.family: "Google Sans"
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: row.thoughtOpen = !row.thoughtOpen
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        visible: row.thoughtOpen
                                        text: row.thought
                                        color: Palette.textTertiary
                                        font.family: "Google Sans"
                                        font.pixelSize: 11
                                        font.italic: true
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            // Индикатор ожидания первого токена.
                            Rectangle {
                                width: dotsLabel.implicitWidth + 26
                                height: 30
                                radius: 15
                                visible: row.kind === "assistant" && row.streaming && row.text === ""
                                color: Palette.surface
                                border.color: Palette.borderSubtle
                                border.width: 1

                                Text {
                                    id: dotsLabel
                                    anchors.centerIn: parent
                                    text: "● ● ●"
                                    color: Palette.textMuted
                                    font.pixelSize: 7

                                    SequentialAnimation on opacity {
                                        loops: Animation.Infinite
                                        running: row.kind === "assistant" && row.streaming && row.text === ""
                                        NumberAnimation { from: 0.2; to: 0.85; duration: 700; easing.type: Easing.InOutQuad }
                                        NumberAnimation { from: 0.85; to: 0.2; duration: 700; easing.type: Easing.InOutQuad }
                                    }
                                }
                            }

                            // Ошибка запроса — служебная строка без пузыря.
                            Text {
                                width: parent.width
                                visible: row.kind === "error"
                                text: "⚠  " + row.text
                                color: Palette.textMuted
                                font.family: "Google Sans"
                                font.pixelSize: 11
                                wrapMode: Text.Wrap
                            }

                            // Пузырь сообщения. Свой вопрос — справа и в акценте,
                            // ответ помощника — слева во всю ширину ленты.
                            Item {
                                id: bubbleHost
                                width: parent.width
                                height: row.kind === "error"
                                    || (row.measureText === "" && row.image === ""
                                        && !row.hasRichBlock) ? 0 : bubble.height

                                readonly property bool mine: row.kind === "user"
                                readonly property real maxWidth: Math.max(120, width * (mine ? 0.82 : 0.96))
                                readonly property real innerMaxWidth: Math.max(40, maxWidth - 24)

                                // Ширина текста меряется отдельным невидимым Text:
                                // так ширина пузыря не зависит от ширины TextEdit внутри,
                                // иначе получился бы цикл биндингов. Меряем так же, как
                                // рисуем — тот же формат текста и перенос: при MarkdownText
                                // синтаксис в ширину не входит, а contentWidth у TextEdit
                                // всегда равен его собственной ширине и для замера не годится.
                                Text {
                                    id: bubbleMeasure
                                    visible: false
                                    width: bubbleHost.innerMaxWidth
                                    text: row.measureText
                                    textFormat: row.kind === "assistant" ? Text.MarkdownText : Text.PlainText
                                    font.family: "Google Sans"
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                Rectangle {
                                    id: bubble
                                    // Ширину задаём по месту под картинку или текст.
                                    readonly property real imageWidth: Math.min(200, bubbleHost.innerMaxWidth)
                                    readonly property real contentWidth: Math.max(
                                        row.hasImageBlock ? imageWidth : 0,
                                        row.hasCodeBlock ? bubbleHost.innerMaxWidth : 0,
                                        Math.min(bubbleMeasure.implicitWidth, bubbleHost.innerMaxWidth))

                                    anchors.right: bubbleHost.mine ? parent.right : undefined
                                    anchors.left: bubbleHost.mine ? undefined : parent.left
                                    width: Math.min(contentWidth + 24, bubbleHost.maxWidth)
                                    height: bubbleColumn.height + 24
                                    radius: 15
                                    // Страховка от того, что Qt нарисует шире вёрстки:
                                    // картинки в markdown рендерятся в натуральную величину
                                    // и таблицы могут не поместиться в ширину пузыря.
                                    clip: true
                                    color: bubbleHost.mine ? Palette.surfaceActive : Palette.surface
                                    border.color: bubbleHost.mine ? Palette.borderActive : Palette.borderSubtle
                                    border.width: 1

                                    Column {
                                        id: bubbleColumn
                                        x: 12
                                        y: 12
                                        width: bubble.width - 24
                                        spacing: 8

                                        // Превью читается из файла, а не из base64,
                                        // который уже ушёл в тело запроса. Высота
                                        // считается после загрузки, чтобы пузырь не прыгал,
                                        // и ограничена сверху — высокий кадр его не раздует.
                                        Image {
                                            id: bubbleImage
                                            readonly property bool ready: status === Image.Ready
                                                && implicitWidth > 0 && implicitHeight > 0

                                            visible: row.image !== ""
                                            width: bubble.imageWidth
                                            height: visible && ready
                                                ? Math.min(240, width * implicitHeight / implicitWidth)
                                                : 0
                                            source: row.image !== "" ? "file://" + row.image : ""
                                            sourceSize.width: 400
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            smooth: true
                                        }

                                        // Обычный ответ — один TextEdit: дешевле, чем
                                        // Repeater, и на стриме не пересобирается зря.
                                        TextEdit {
                                            id: bubblePlainText
                                            visible: !row.hasRichBlock
                                            width: parent.width
                                            text: row.hasRichBlock ? "" : row.text
                                            readOnly: true
                                            selectByMouse: true
                                            persistentSelection: true
                                            wrapMode: TextEdit.Wrap
                                            textFormat: row.kind === "assistant"
                                                ? TextEdit.MarkdownText : TextEdit.PlainText
                                            color: row.kind === "assistant"
                                                ? Palette.textSecondary : Palette.textPrimary
                                            selectionColor: Palette.surfaceActiveHover
                                            selectedTextColor: Palette.textPrimary
                                            font.family: "Google Sans"
                                            font.pixelSize: 13
                                        }

                                        // Ответ с картинками или кодом разбит на блоки:
                                        // идут в исходном порядке. Картинки — отдельные
                                        // Image (в TextEdit Qt рисовала их в натуральную
                                        // величину), код — PlainText-TextEdit (в
                                        // MarkdownText он не переносится вообще).
                                        Repeater {
                                            model: row.hasRichBlock ? row.blocks : []

                                            delegate: Item {
                                                id: blockBox
                                                required property var modelData

                                                readonly property bool isImage: modelData.type === "image"
                                                readonly property bool isCode: modelData.type === "code"
                                                readonly property bool loaded: blockImage.status === Image.Ready
                                                    && blockImage.implicitWidth > 0 && blockImage.implicitHeight > 0
                                                // Пока кадр не загружен, резервируем квадрат:
                                                // пузырь не прыгает, а после загрузки
                                                // высота встаёт по пропорции и не выше 240.
                                                readonly property real imageHeight: loaded
                                                    ? Math.min(240, bubble.imageWidth
                                                        * blockImage.implicitHeight / blockImage.implicitWidth)
                                                    : bubble.imageWidth

                                                width: bubbleColumn.width
                                                height: isImage
                                                    ? imageHeight
                                                    : (isCode ? codePanel.implicitHeight : blockText.implicitHeight)

                                                // Код в отдельной плашке и обычным PlainText: в
                                                // MarkdownText Qt не переносит строки кода
                                                // вообще, и длинная команда уходила за край.
                                                Rectangle {
                                                    id: codePanel
                                                    visible: blockBox.isCode
                                                    width: parent.width
                                                    height: codeText.contentHeight + 16
                                                    radius: 8
                                                    color: Palette.surfaceSubtle
                                                    border.color: Palette.borderSubtle
                                                    border.width: 1

                                                    TextEdit {
                                                        id: codeText
                                                        x: 8
                                                        y: 8
                                                        width: parent.width - 16
                                                        text: blockBox.isCode ? blockBox.modelData.text : ""
                                                        readOnly: true
                                                        selectByMouse: true
                                                        persistentSelection: true
                                                        wrapMode: TextEdit.Wrap
                                                        textFormat: TextEdit.PlainText
                                                        color: Palette.textSecondary
                                                        selectionColor: Palette.surfaceActiveHover
                                                        selectedTextColor: Palette.textPrimary
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                TextEdit {
                                                    id: blockText
                                                    visible: !blockBox.isImage && !blockBox.isCode
                                                    width: parent.width
                                                    text: blockBox.isImage || blockBox.isCode ? "" : blockBox.modelData.text
                                                    readOnly: true
                                                    selectByMouse: true
                                                    persistentSelection: true
                                                    wrapMode: TextEdit.Wrap
                                                    textFormat: row.kind === "assistant"
                                                        ? TextEdit.MarkdownText : TextEdit.PlainText
                                                    color: row.kind === "assistant"
                                                        ? Palette.textSecondary : Palette.textPrimary
                                                    selectionColor: Palette.surfaceActiveHover
                                                    selectedTextColor: Palette.textPrimary
                                                    font.family: "Google Sans"
                                                    font.pixelSize: 13
                                                }

                                                Image {
                                                    id: blockImage
                                                    visible: blockBox.isImage
                                                    width: parent.width
                                                    height: parent.height
                                                    source: blockBox.isImage ? blockBox.modelData.url : ""
                                                    sourceSize.width: 800
                                                    fillMode: Image.PreserveAspectFit
                                                    asynchronous: true
                                                    smooth: true
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Тонкий индикатор прокрутки.
                Rectangle {
                    readonly property real ratio: chatList.visibleArea.heightRatio
                    readonly property real span: 1 - ratio

                    visible: ratio > 0 && ratio < 0.999
                    x: listArea.width - 4
                    width: 3
                    radius: 1.5
                    height: Math.max(20, listArea.height * ratio)
                    y: span > 0
                        ? (listArea.height - height) * (chatList.visibleArea.yPosition / span)
                        : 0
                    color: Palette.borderHover
                }

                // Кнопка возврата к последнему сообщению.
                Rectangle {
                    id: jumpButton
                    visible: !root.followTail && chatModel.count > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    width: 30
                    height: 30
                    radius: 15
                    color: jumpMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive
                    border.color: Palette.borderStrong
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "↓"
                        color: Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: jumpMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.followTail = true
                            chatList.positionViewAtEnd()
                        }
                    }
                }

                // Пустой диалог: подсказка вместо ленты.
                Column {
                    anchors.centerIn: parent
                    visible: chatModel.count === 0
                    spacing: 6

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "󰁤"
                        color: Palette.textTertiary
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 26
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Спросите модель о чём угодно"
                        color: Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 12
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "󰋶  — картинка из буфера обмена"
                        color: Palette.textTertiary
                        font.family: "Google Sans"
                        font.pixelSize: 10
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Enter — отправить ·  — закрыть"
                        color: Palette.textTertiary
                        font.family: "Google Sans"
                        font.pixelSize: 10
                    }
                }
            }

            // --- Поле ввода ---
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // «+»: изображение из буфера уходит в modelImage с системным
                // промптом imagePrompt, адрес API — тот же apiUrl.
                Rectangle {
                    id: imageButton
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: 21
                    color: root.imagePending
                        ? (imageMouse.containsMouse ? Palette.surfaceHover : Palette.surface)
                        : (imageMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive)
                    border.color: root.streaming ? Palette.borderMuted : Palette.borderStrong
                    border.width: 1
                    opacity: root.streaming ? 0.5 : 1
                    scale: imageMouse.pressed ? 0.94 : 1.0

                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 90 } }

                    Text {
                        anchors.centerIn: parent
                        text: root.imagePending ? "…" : "󰋶"
                        color: root.imagePending ? Palette.textMuted : Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 14
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: imageMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !root.streaming && !root.imagePending
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.submitImage()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 14
                    color: Palette.surface
                    border.color: inputField.activeFocus ? Palette.borderActive : Palette.borderSubtle
                    border.width: 1

                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    HoverHandler {
                        cursorShape: Qt.IBeamCursor
                    }

                    TextInput {
                        id: inputField
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Palette.textPrimary
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        selectionColor: Palette.surfaceActiveHover
                        selectedTextColor: Palette.textPrimary

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                event.accepted = true
                                root.send()
                            } else if (event.key === Qt.Key_Escape) {
                                event.accepted = true
                                root.closeRequested()
                            }
                        }
                    }

                    // В этой версии Qt у TextInput нет placeholderText,
                    // поэтому подсказка рисуется отдельным слоем.
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        visible: inputField.text === ""
                        verticalAlignment: Text.AlignVCenter
                        text: root.streaming ? "Дождитесь ответа…" : "Спросите что-нибудь…"
                        color: Palette.textMuted
                        font.family: "Google Sans"
                        font.pixelSize: 13
                    }
                }

                Rectangle {
                    id: actionButton
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: 21
                    color: root.streaming
                        ? (actionMouse.containsMouse ? Palette.surfaceHover : Palette.surface)
                        : (actionMouse.containsMouse ? Palette.surfaceActiveHover : Palette.surfaceActive)
                    border.color: root.streaming ? Palette.borderMuted : Palette.borderStrong
                    border.width: 1
                    scale: actionMouse.pressed ? 0.94 : 1.0

                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 90 } }

                    Text {
                        anchors.centerIn: parent
                        text: root.streaming ? "󰓛" : "󰒊"
                        color: root.streaming ? Palette.textMuted : Palette.textPrimary
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 18
                    }

                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.streaming ? root.stopStream() : root.send()
                    }
                }
            }
        }
    }
}
