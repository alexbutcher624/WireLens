import Foundation
import JavaScriptCore

/// Evaluates user-defined JavaScript interceptors using Apple's native JavaScriptCore engine.
final class ScriptingEngine {
    static let shared = ScriptingEngine()

    struct ScriptResult {
        var flow: CapturedFlow
        var didModify: Bool
        var error: String?
    }

    func applyRequestScripts(rules: [ScriptRule], to flow: CapturedFlow) -> ScriptResult {
        var current = flow
        var modified = false
        for rule in rules where rule.isEnabled && rule.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) {
            guard let context = JSContext() else { continue }
            var capturedError: String?
            context.exceptionHandler = { _, exc in
                capturedError = exc?.toString()
            }
            context.evaluateScript(rule.sourceCode)
            if let fn = context.objectForKeyedSubscript("onRequest"), !fn.isUndefined {
                let reqDict = makeRequestDict(current)
                let ctxDict: [String: Any] = ["host": current.host, "url": current.urlString, "scheme": current.scheme]
                if let out = fn.call(withArguments: [ctxDict, reqDict])?.toDictionary() {
                    current = mergeRequestDict(out, into: current)
                    current.isScripted = true
                    modified = true
                }
            }
            if let err = capturedError {
                return ScriptResult(flow: current, didModify: modified, error: err)
            }
        }
        return ScriptResult(flow: current, didModify: modified, error: nil)
    }

    func applyResponseScripts(rules: [ScriptRule], to flow: CapturedFlow) -> ScriptResult {
        var current = flow
        var modified = false
        for rule in rules where rule.isEnabled && rule.matcher.matches(url: flow.urlString, host: flow.host, method: flow.method) {
            guard let context = JSContext() else { continue }
            var capturedError: String?
            context.exceptionHandler = { _, exc in
                capturedError = exc?.toString()
            }
            context.evaluateScript(rule.sourceCode)
            if let fn = context.objectForKeyedSubscript("onResponse"), !fn.isUndefined {
                let reqDict = makeRequestDict(current)
                let resDict = makeResponseDict(current)
                let ctxDict: [String: Any] = ["host": current.host, "url": current.urlString, "scheme": current.scheme]
                if let out = fn.call(withArguments: [ctxDict, reqDict, resDict])?.toDictionary() {
                    current = mergeResponseDict(out, into: current)
                    current.isScripted = true
                    modified = true
                }
            }
            if let err = capturedError {
                return ScriptResult(flow: current, didModify: modified, error: err)
            }
        }
        return ScriptResult(flow: current, didModify: modified, error: nil)
    }

    func testScript(_ sourceCode: String, against sample: CapturedFlow) -> (output: String, error: String?) {
        let rule = ScriptRule(name: "Test", sourceCode: sourceCode)
        let reqRes = applyRequestScripts(rules: [rule], to: sample)
        if let err = reqRes.error {
            return ("", err)
        }
        let resRes = applyResponseScripts(rules: [rule], to: reqRes.flow)
        if let err = resRes.error {
            return ("", err)
        }
        let f = resRes.flow
        let summary = """
        Status: \(f.statusCode ?? 0)
        Method: \(f.method) \(f.urlString)
        Req Headers: \(f.requestHeaders.map { "\($0.name): \($0.value)" }.joined(separator: ", "))
        Res Body:
        \(f.responseBodyString.prefix(2000))
        """
        return (summary, nil)
    }

    private func makeRequestDict(_ flow: CapturedFlow) -> [String: Any] {
        var hdrs: [String: String] = [:]
        for h in flow.requestHeaders where h.isEnabled { hdrs[h.name] = h.value }
        return [
            "method": flow.method,
            "url": flow.urlString,
            "host": flow.host,
            "path": flow.path,
            "query": flow.query,
            "headers": hdrs,
            "body": flow.requestBodyString
        ]
    }

    private func makeResponseDict(_ flow: CapturedFlow) -> [String: Any] {
        var hdrs: [String: String] = [:]
        for h in flow.responseHeaders where h.isEnabled { hdrs[h.name] = h.value }
        return [
            "statusCode": flow.statusCode ?? 200,
            "headers": hdrs,
            "body": flow.responseBodyString
        ]
    }

    private func mergeRequestDict(_ dict: [AnyHashable: Any], into flow: CapturedFlow) -> CapturedFlow {
        var copy = flow
        if let method = dict["method"] as? String { copy.method = method }
        if let hdrs = dict["headers"] as? [String: Any] {
            copy.requestHeaders = hdrs.map { HTTPHeader(name: $0.key, value: "\($0.value)") }
        }
        if let body = dict["body"] as? String {
            copy.requestBody = Data(body.utf8)
        }
        return copy
    }

    private func mergeResponseDict(_ dict: [AnyHashable: Any], into flow: CapturedFlow) -> CapturedFlow {
        var copy = flow
        if let code = dict["statusCode"] as? Int { copy.statusCode = code }
        if let hdrs = dict["headers"] as? [String: Any] {
            copy.responseHeaders = hdrs.map { HTTPHeader(name: $0.key, value: "\($0.value)") }
        }
        if let body = dict["body"] as? String {
            copy.responseBody = Data(body.utf8)
        }
        return copy
    }
}
