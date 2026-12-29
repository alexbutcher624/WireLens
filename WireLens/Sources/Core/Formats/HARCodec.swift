import Foundation

/// Exports and imports HTTP Archive (HAR 1.2) files compatible with Chrome DevTools, Charles, Proxyman, and Burp Suite.
enum HARCodec {
    static func exportJSON(flows: [CapturedFlow]) -> Data? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let entries: [[String: Any]] = flows.map { flow in
            let reqHeaders = flow.requestHeaders.map { ["name": $0.name, "value": $0.value] }
            let resHeaders = flow.responseHeaders.map { ["name": $0.name, "value": $0.value] }
            let queryString = flow.queryItems.map { ["name": $0.name, "value": $0.value] }

            var requestObj: [String: Any] = [
                "method": flow.method,
                "url": flow.urlString,
                "httpVersion": flow.httpVersion,
                "cookies": flow.requestCookies.map { ["name": $0.name, "value": $0.value] },
                "headers": reqHeaders,
                "queryString": queryString,
                "headersSize": flow.requestHeaders.reduce(0) { $0 + $1.name.utf8.count + $1.value.utf8.count + 4 },
                "bodySize": flow.requestBody.count
            ]
            if !flow.requestBody.isEmpty {
                requestObj["postData"] = [
                    "mimeType": flow.requestHeaders.first(where: { $0.name.lowercased() == "content-type" })?.value ?? "text/plain",
                    "text": flow.requestBodyString
                ]
            }

            let responseObj: [String: Any] = [
                "status": flow.statusCode ?? 0,
                "statusText": flow.statusMessage,
                "httpVersion": flow.httpVersion,
                "cookies": flow.responseCookies.map { ["name": $0.name, "value": $0.value] },
                "headers": resHeaders,
                "content": [
                    "size": flow.responseBody.count,
                    "mimeType": flow.contentType,
                    "text": flow.responseBodyString
                ],
                "redirectURL": "",
                "headersSize": flow.responseHeaders.reduce(0) { $0 + $1.name.utf8.count + $1.value.utf8.count + 4 },
                "bodySize": flow.responseBody.count
            ]

            return [
                "startedDateTime": iso.string(from: flow.timestamp),
                "time": flow.timing.totalMs,
                "request": requestObj,
                "response": responseObj,
                "cache": [:],
                "timings": [
                    "dns": flow.timing.dnsMs,
                    "connect": flow.timing.connectMs,
                    "ssl": flow.timing.tlsMs,
                    "send": flow.timing.sendMs,
                    "wait": flow.timing.waitMs,
                    "receive": flow.timing.receiveMs
                ],
                "comment": flow.note
            ]
        }

        let har: [String: Any] = [
            "log": [
                "version": "1.2",
                "creator": [
                    "name": "WireLens",
                    "version": "1.0.0"
                ],
                "entries": entries
            ]
        ]

        return try? JSONSerialization.data(withJSONObject: har, options: [.prettyPrinted, .sortedKeys])
    }

    static func importJSON(data: Data) -> [CapturedFlow] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let log = root["log"] as? [String: Any],
              let entries = log["entries"] as? [[String: Any]] else {
            return []
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fallbackISO = ISO8601DateFormatter()

        return entries.compactMap { entry in
            guard let req = entry["request"] as? [String: Any],
                  let urlStr = req["url"] as? String,
                  let url = URL(string: urlStr),
                  let host = url.host else {
                return nil
            }
            let method = (req["method"] as? String) ?? "GET"
            let scheme = url.scheme ?? "https"
            let port = url.port ?? (scheme == "https" ? 443 : 80)
            let reqHeaders = ((req["headers"] as? [[String: Any]]) ?? []).compactMap { h -> HTTPHeader? in
                guard let name = h["name"] as? String, let val = h["value"] as? String else { return nil }
                return HTTPHeader(name: name, value: val)
            }
            var reqBody = Data()
            if let postData = req["postData"] as? [String: Any], let text = postData["text"] as? String {
                reqBody = Data(text.utf8)
            }

            let res = (entry["response"] as? [String: Any]) ?? [:]
            let status = res["status"] as? Int
            let statusText = (res["statusText"] as? String) ?? ""
            let resHeaders = ((res["headers"] as? [[String: Any]]) ?? []).compactMap { h -> HTTPHeader? in
                guard let name = h["name"] as? String, let val = h["value"] as? String else { return nil }
                return HTTPHeader(name: name, value: val)
            }
            var resBody = Data()
            if let content = res["content"] as? [String: Any], let text = content["text"] as? String {
                if let enc = content["encoding"] as? String, enc.lowercased() == "base64",
                   let decoded = Data(base64Encoded: text) {
                    resBody = decoded
                } else {
                    resBody = Data(text.utf8)
                }
            }

            let timings = (entry["timings"] as? [String: Any]) ?? [:]
            let timing = FlowTiming(
                dnsMs: max(0, (timings["dns"] as? Double) ?? 0),
                connectMs: max(0, (timings["connect"] as? Double) ?? 0),
                tlsMs: max(0, (timings["ssl"] as? Double) ?? 0),
                sendMs: max(0, (timings["send"] as? Double) ?? 0),
                waitMs: max(0, (timings["wait"] as? Double) ?? 0),
                receiveMs: max(0, (timings["receive"] as? Double) ?? 0)
            )

            let dateStr = (entry["startedDateTime"] as? String) ?? ""
            let date = iso.date(from: dateStr) ?? fallbackISO.date(from: dateStr) ?? Date()

            return CapturedFlow(
                timestamp: date,
                method: method,
                scheme: scheme,
                host: host,
                port: port,
                path: url.path.isEmpty ? "/" : url.path,
                query: url.query ?? "",
                httpVersion: (req["httpVersion"] as? String) ?? "HTTP/1.1",
                requestHeaders: reqHeaders,
                requestBody: reqBody,
                statusCode: status == 0 ? nil : status,
                statusMessage: statusText,
                responseHeaders: resHeaders,
                responseBody: resBody,
                state: .completed,
                isTLS: scheme.lowercased() == "https" || scheme.lowercased() == "wss",
                note: (entry["comment"] as? String) ?? "",
                timing: timing
            )
        }
    }
}
