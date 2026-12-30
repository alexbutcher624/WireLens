import SwiftUI

/// Live WebSocket client & debugger (HTTPBot-style) using URLSessionWebSocketTask.
struct WebSocketTesterView: View {
    @State private var urlString = "wss://echo.websocket.events"
    @State private var messageInput = "{\"event\":\"ping\",\"from\":\"WireLens\"}"
    @State private var isConnected = false
    @State private var messages: [WebSocketFrame] = []
    @State private var socketTask: URLSessionWebSocketTask?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(spacing: 10) {
                    TextField("wss://echo.websocket.events", text: $urlString)
                        .font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))

                    HStack(spacing: 10) {
                        Button {
                            isConnected ? disconnect() : connect()
                        } label: {
                            HStack {
                                Circle()
                                    .fill(isConnected ? WLTheme.emerald : WLTheme.textTertiary)
                                    .frame(width: 8, height: 8)
                                Text(isConnected ? "Disconnect" : "Connect")
                                    .fontWeight(.bold)
                            }
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                isConnected ? AnyShapeStyle(WLTheme.rose) : AnyShapeStyle(WLTheme.brandGradient),
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                        }
                    }

                    if let err = errorMessage {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(WLTheme.rose)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal)

            ScrollView {
                WebSocketInspectorView(frames: messages)
                    .padding(.horizontal)
            }

            WLCard(padding: 10) {
                HStack(spacing: 8) {
                    TextField("Message payload…", text: $messageInput)
                        .font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                    Button {
                        sendMessage()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(!isConnected)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.top, 8)
        .background(WLTheme.canvas)
        .navigationTitle("WebSocket Lab")
        .onDisappear { disconnect() }
    }

    private func connect() {
        guard let url = URL(string: urlString) else {
            errorMessage = "Invalid WebSocket URL"
            return
        }
        errorMessage = nil
        let task = URLSession.shared.webSocketTask(with: url)
        socketTask = task
        task.resume()
        isConnected = true
        listen(task)
    }

    private func disconnect() {
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        isConnected = false
    }

    private func sendMessage() {
        guard let task = socketTask, !messageInput.isEmpty else { return }
        let payload = messageInput
        task.send(.string(payload)) { err in
            DispatchQueue.main.async {
                if let err = err {
                    self.errorMessage = err.localizedDescription
                } else {
                    self.messages.insert(WebSocketFrame(direction: .outgoing, opcode: .text, payloadText: payload, payloadSize: payload.utf8.count), at: 0)
                }
            }
        }
    }

    private func listen(_ task: URLSessionWebSocketTask) {
        task.receive { result in
            switch result {
            case .success(let message):
                let frame: WebSocketFrame
                switch message {
                case .string(let text):
                    frame = WebSocketFrame(direction: .incoming, opcode: .text, payloadText: text, payloadSize: text.utf8.count)
                case .data(let data):
                    frame = WebSocketFrame(direction: .incoming, opcode: .binary, payloadText: data.map { String(format: "%02x", $0) }.joined(separator: " "), payloadSize: data.count)
                @unknown default:
                    return
                }
                DispatchQueue.main.async {
                    self.messages.insert(frame, at: 0)
                }
                self.listen(task)
            case .failure(let error):
                DispatchQueue.main.async {
                    self.errorMessage = error.localizedDescription
                    self.isConnected = false
                }
            }
        }
    }
}
