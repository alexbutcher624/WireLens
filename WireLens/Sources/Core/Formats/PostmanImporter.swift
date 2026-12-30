import Foundation

/// Imports Postman Collection v2.1 JSON files directly into WireLens Collections.
enum PostmanImporter {
    static func importCollection(from data: Data) -> APICollection? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let info = root["info"] as? [String: Any] else {
            return nil
        }
        let name = (info["name"] as? String) ?? "Imported Postman Collection"
        let desc = (info["description"] as? String) ?? ""
        var drafts: [APIRequestDraft] = []
        if let items = root["item"] as? [[String: Any]] {
            collectRequests(from: items, into: &drafts)
        }
        guard !drafts.isEmpty else { return nil }
        return APICollection(name: name, description: desc, requests: drafts)
    }

    private static func collectRequests(from items: [[String: Any]], into drafts: inout [APIRequestDraft]) {
        for item in items {
            if let subItems = item["item"] as? [[String: Any]] {
                collectRequests(from: subItems, into: &drafts)
                continue
            }
            guard let req = item["request"] as? [String: Any] else { continue }
            let name = (item["name"] as? String) ?? "Request"
            let method = ((req["method"] as? String) ?? "GET").uppercased()
            var urlString = ""
            if let raw = req["url"] as? String {
                urlString = raw
            } else if let urlObj = req["url"] as? [String: Any], let raw = urlObj["raw"] as? String {
                urlString = raw
            }
            let headers = ((req["header"] as? [[String: Any]]) ?? []).compactMap { h -> HTTPHeader? in
                guard let k = h["key"] as? String else { return nil }
                return HTTPHeader(name: k, value: (h["value"] as? String) ?? "", isEnabled: !((h["disabled"] as? Bool) ?? false))
            }
            var bodyMode: RequestBodyMode = .none
            var bodyText = ""
            var gqlQuery = ""
            var gqlVars = "{}"
            if let body = req["body"] as? [String: Any], let mode = body["mode"] as? String {
                switch mode {
                case "raw":
                    bodyText = (body["raw"] as? String) ?? ""
                    bodyMode = bodyText.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") ? .json : .raw
                case "graphql":
                    bodyMode = .graphql
                    if let gql = body["graphql"] as? [String: Any] {
                        gqlQuery = (gql["query"] as? String) ?? ""
                        gqlVars = (gql["variables"] as? String) ?? "{}"
                    }
                case "urlencoded":
                    bodyMode = .form
                    if let pairs = body["urlencoded"] as? [[String: Any]] {
                        bodyText = pairs.compactMap { p in
                            guard let k = p["key"] as? String else { return nil }
                            return "\(k)=\((p["value"] as? String) ?? "")"
                        }.joined(separator: "&")
                    }
                default:
                    break
                }
            }
            drafts.append(APIRequestDraft(
                name: name,
                method: method,
                url: urlString,
                headers: headers,
                bodyMode: bodyMode,
                bodyText: bodyText,
                graphQLQuery: gqlQuery.isEmpty ? "query {\n  __typename\n}" : gqlQuery,
                graphQLVariables: gqlVars
            ))
        }
    }
}
