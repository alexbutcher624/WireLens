import AppIntents
import Foundation

@available(iOS 16.0, *)
struct QuickRequestIntent: AppIntent {
    static var title: LocalizedStringResource = "Send HTTP Request"
    static var description = IntentDescription("Sends an HTTP request using WireLens and returns the status code and response body.")

    @Parameter(title: "URL", default: "https://httpbin.org/get")
    var urlString: String

    @Parameter(title: "Method", default: "GET")
    var method: String

    @Parameter(title: "Body", default: "")
    var bodyText: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let url = URL(string: urlString) else {
            return .result(value: "Invalid URL: \(urlString)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method.uppercased()
        if !bodyText.isEmpty && !["GET", "HEAD"].contains(request.httpMethod ?? "GET") {
            request.httpBody = Data(bodyText.utf8)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = String(data: data.prefix(4000), encoding: .utf8) ?? "(binary \(data.count) bytes)"
        return .result(value: "HTTP \(code)\n\(body)")
    }
}

@available(iOS 16.0, *)
struct WireLensShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: QuickRequestIntent(),
            phrases: ["Send HTTP request with \(.applicationName)"],
            shortTitle: "Send Request",
            systemImageName: "paperplane.fill"
        )
    }
}
