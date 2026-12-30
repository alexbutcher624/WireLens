import SwiftUI
import WebKit

/// Burp-inspired Built-in Intercepting Browser.
/// Captures fetch(), XMLHttpRequest, and page loads straight into WireLens Traffic
/// with ZERO Wi-Fi proxy config, ZERO VPN entitlement, and ZERO Root CA setup needed!
struct InterceptBrowserView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var model = InterceptBrowserModel()
    @State private var urlInput = "https://httpbin.org/"
    @State private var showCapturedSheet = false

    private let bookmarks: [(name: String, url: String)] = [
        ("HTTPBin", "https://httpbin.org/"),
        ("JSONPlaceholder", "https://jsonplaceholder.typicode.com/posts/1"),
        ("Example", "https://example.com/"),
        ("GitHub API", "https://api.github.com/zen")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Sleek browser address bar
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: model.currentURL.hasPrefix("https") ? "lock.fill" : "globe")
                                .font(.caption2)
                                .foregroundColor(model.currentURL.hasPrefix("https") ? WLTheme.emerald : WLTheme.textTertiary)

                            TextField("Enter URL or search…", text: $urlInput, onCommit: {
                                model.load(urlInput)
                            })
                            .font(.system(.subheadline, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .submitLabel(.go)

                            if model.isLoading {
                                Button { model.stop() } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(WLTheme.textSecondary)
                                }
                            } else {
                                Button { model.reload() } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(WLTheme.textSecondary)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(WLTheme.border, lineWidth: 1))

                        // Live captured counter pill
                        Button {
                            showCapturedSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Circle().fill(WLTheme.emerald).frame(width: 7, height: 7)
                                Text("\(model.capturedCount)")
                                    .font(.system(.caption, design: .monospaced).weight(.bold))
                            }
                            .foregroundColor(WLTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .background(WLTheme.emerald.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }

                    // Quick bookmarks strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(bookmarks, id: \.name) { bm in
                                Button(bm.name) {
                                    urlInput = bm.url
                                    model.load(bm.url)
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(WLTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(WLTheme.accent.opacity(0.12), in: Capsule())
                            }

                            Button {
                                model.load("http://127.0.0.1:\(LocalCertServer.shared.port)/")
                                urlInput = "http://127.0.0.1:\(LocalCertServer.shared.port)/"
                            } label: {
                                Label("Install CA", systemImage: "lock.shield.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(WLTheme.amber)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(WLTheme.amber.opacity(0.14), in: Capsule())
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(WLTheme.surface)

                if model.isLoading {
                    ProgressView(value: model.progress)
                        .tint(WLTheme.accent)
                        .progressViewStyle(.linear)
                } else {
                    Divider()
                }

                // Live WebView
                InterceptWebViewRepresentable(model: model) { flow in
                    appState.upsertFlow(flow)
                    model.capturedCount += 1
                    model.sessionFlows.insert(flow, at: 0)
                } onURLChange: { newURL in
                    urlInput = newURL
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Compact bottom browser controls
                HStack(spacing: 0) {
                    browserBtn("chevron.left", enabled: model.canGoBack) { model.goBack() }
                    browserBtn("chevron.right", enabled: model.canGoForward) { model.goForward() }
                    browserBtn("bolt.fill", enabled: true) {
                        model.triggerDemoFetch()
                        appState.showToast("Fired test fetch() + captured")
                    }
                    browserBtn("desktopcomputer", enabled: true, active: model.desktopMode) {
                        model.toggleDesktopMode()
                        appState.showToast(model.desktopMode ? "Desktop User-Agent" : "Mobile User-Agent")
                    }
                    browserBtn("trash", enabled: true) {
                        model.clearCookies()
                        appState.showToast("Cleared browser cookies & cache")
                    }
                }
                .padding(.vertical, 8)
                .background(WLTheme.surface)
                .overlay(alignment: .top) { Divider() }
            }
            .background(WLTheme.canvas)
            .navigationTitle("Browser")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showCapturedSheet) {
                NavigationStack {
                    List {
                        if model.sessionFlows.isEmpty {
                            WLEmptyState(
                                icon: "globe",
                                title: "No Browser Requests Yet",
                                message: "Browse any website or tap the lightning button to capture fetch/XHR requests instantly."
                            )
                            .listRowBackground(Color.clear)
                        } else {
                            ForEach(model.sessionFlows) { flow in
                                NavigationLink(destination: FlowInspectorView(flow: flow)) {
                                    FlowRowView(flow: flow)
                                }
                                .listRowBackground(WLTheme.surface)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(WLTheme.canvas)
                    .navigationTitle("Browser Traffic (\(model.sessionFlows.count))")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") { showCapturedSheet = false }
                        }
                    }
                }
            }
            .onAppear {
                if !model.hasLoadedInitial {
                    model.hasLoadedInitial = true
                    model.load(urlInput)
                }
            }
        }
    }

    private func browserBtn(_ icon: String, enabled: Bool, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(active ? WLTheme.accent : (enabled ? WLTheme.textPrimary : WLTheme.textTertiary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .disabled(!enabled)
    }
}

final class InterceptBrowserModel: ObservableObject {
    @Published var currentURL: String = "https://httpbin.org/"
    @Published var isLoading: Bool = false
    @Published var progress: Double = 0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var desktopMode: Bool = false
    @Published var capturedCount: Int = 0
    @Published var sessionFlows: [CapturedFlow] = []
    var hasLoadedInitial = false

    weak var webView: WKWebView?

    func load(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let urlString: String
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            urlString = trimmed
        } else if trimmed.contains(".") && !trimmed.contains(" ") {
            urlString = "https://" + trimmed
        } else {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            urlString = "https://duckduckgo.com/?q=\(encoded)"
        }
        guard let url = URL(string: urlString) else { return }
        currentURL = url.absoluteString
        webView?.load(URLRequest(url: url))
    }

    func reload() { webView?.reload() }
    func stop() { webView?.stopLoading() }
    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }

    func toggleDesktopMode() {
        desktopMode.toggle()
        webView?.customUserAgent = desktopMode
            ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
            : nil
        reload()
    }

    func clearCookies() {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {}
    }

    func triggerDemoFetch() {
        let js = "fetch('https://jsonplaceholder.typicode.com/todos/1', {headers:{'X-WireLens-Browser':'1'}}).then(r=>r.json()).catch(()=>{});"
        webView?.evaluateJavaScript(js)
    }
}

private struct InterceptWebViewRepresentable: UIViewRepresentable {
    @ObservedObject var model: InterceptBrowserModel
    let onFlowCaptured: (CapturedFlow) -> Void
    let onURLChange: (String) -> Void

    static let hookScript = """
    (function() {
      if (window.__wlHooked) return;
      window.__wlHooked = true;
      function send(payload) {
        try { window.webkit.messageHandlers.wirelens.postMessage(payload); } catch (e) {}
      }
      function headersObj(h) {
        const out = {};
        if (!h) return out;
        try {
          if (typeof h.forEach === 'function') {
            h.forEach((v, k) => { out[k] = v; });
          } else if (Array.isArray(h)) {
            h.forEach(([k, v]) => { out[k] = v; });
          } else {
            Object.assign(out, h);
          }
        } catch (e) {}
        return out;
      }
      const origFetch = window.fetch;
      window.fetch = async function(input, init) {
        const started = Date.now();
        const url = typeof input === 'string' ? input : (input && input.url) || '';
        const method = ((init && init.method) || (input && input.method) || 'GET').toUpperCase();
        const reqHeaders = headersObj((init && init.headers) || (input && input.headers));
        const reqBody = (init && typeof init.body === 'string') ? init.body : '';
        try {
          const res = await origFetch.apply(this, arguments);
          const clone = res.clone();
          let resBody = '';
          try { resBody = (await clone.text()).slice(0, 120000); } catch (e) {}
          send({
            type: 'fetch',
            url: res.url || url,
            method: method,
            status: res.status,
            statusText: res.statusText || '',
            reqHeaders: reqHeaders,
            reqBody: reqBody.slice(0, 60000),
            resHeaders: headersObj(res.headers),
            resBody: resBody,
            durationMs: Math.max(1, Date.now() - started)
          });
          return res;
        } catch (err) {
          send({
            type: 'fetch',
            url: url,
            method: method,
            status: 0,
            statusText: String(err),
            reqHeaders: reqHeaders,
            reqBody: reqBody,
            resHeaders: {},
            resBody: '',
            durationMs: Math.max(1, Date.now() - started),
            error: String(err)
          });
          throw err;
        }
      };
      const OrigXHR = window.XMLHttpRequest;
      window.XMLHttpRequest = function() {
        const xhr = new OrigXHR();
        let method = 'GET', url = '', reqHeaders = {}, reqBody = '', started = 0;
        const origOpen = xhr.open;
        xhr.open = function(m, u) {
          method = String(m || 'GET').toUpperCase();
          url = String(u || '');
          return origOpen.apply(this, arguments);
        };
        const origSetHeader = xhr.setRequestHeader;
        xhr.setRequestHeader = function(k, v) {
          reqHeaders[k] = v;
          return origSetHeader.apply(this, arguments);
        };
        const origSend = xhr.send;
        xhr.send = function(body) {
          started = Date.now();
          reqBody = (typeof body === 'string') ? body : '';
          xhr.addEventListener('loadend', function() {
            const raw = xhr.getAllResponseHeaders() || '';
            const resHeaders = {};
            raw.trim().split(/\\r?\\n/).forEach(line => {
              const i = line.indexOf(':');
              if (i > 0) resHeaders[line.slice(0, i).trim()] = line.slice(i + 1).trim();
            });
            let fullUrl = url;
            try { fullUrl = new URL(url, location.href).href; } catch (e) {}
            send({
              type: 'xhr',
              url: fullUrl,
              method: method,
              status: xhr.status,
              statusText: xhr.statusText || '',
              reqHeaders: reqHeaders,
              reqBody: reqBody.slice(0, 60000),
              resHeaders: resHeaders,
              resBody: (xhr.responseType === '' || xhr.responseType === 'text') ? String(xhr.responseText || '').slice(0, 120000) : '',
              durationMs: Math.max(1, Date.now() - started)
            });
          });
          return origSend.apply(this, arguments);
        };
        return xhr;
      };
    })();
    """

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model, onFlowCaptured: onFlowCaptured, onURLChange: onURLChange)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let ucc = WKUserContentController()
        let script = WKUserScript(source: Self.hookScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        ucc.addUserScript(script)
        ucc.add(context.coordinator, name: "wirelens")
        config.userContentController = ucc
        config.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.addObserver(context.coordinator, forKeyPath: "estimatedProgress", options: .new, context: nil)
        model.webView = webView
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let model: InterceptBrowserModel
        let onFlowCaptured: (CapturedFlow) -> Void
        let onURLChange: (String) -> Void

        init(model: InterceptBrowserModel, onFlowCaptured: @escaping (CapturedFlow) -> Void, onURLChange: @escaping (String) -> Void) {
            self.model = model
            self.onFlowCaptured = onFlowCaptured
            self.onURLChange = onURLChange
        }

        override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
            if keyPath == "estimatedProgress", let wv = object as? WKWebView {
                DispatchQueue.main.async {
                    self.model.progress = wv.estimatedProgress
                }
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.model.isLoading = true
                self.model.canGoBack = webView.canGoBack
                self.model.canGoForward = webView.canGoForward
                if let url = webView.url?.absoluteString {
                    self.model.currentURL = url
                    self.onURLChange(url)
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.model.isLoading = false
                self.model.canGoBack = webView.canGoBack
                self.model.canGoForward = webView.canGoForward
                if let url = webView.url {
                    self.model.currentURL = url.absoluteString
                    self.onURLChange(url.absoluteString)
                    // Log main page navigation flow too
                    let flow = CapturedFlow(
                        timestamp: Date(),
                        method: "GET",
                        scheme: url.scheme ?? "https",
                        host: url.host ?? "",
                        port: url.port ?? ((url.scheme == "https") ? 443 : 80),
                        path: url.path.isEmpty ? "/" : url.path,
                        query: url.query ?? "",
                        statusCode: 200,
                        statusMessage: "OK (Document)",
                        responseHeaders: [HTTPHeader(name: "Content-Type", value: "text/html")],
                        state: .completed,
                        isTLS: url.scheme == "https",
                        isDecrypted: true,
                        timing: FlowTiming(waitMs: 42),
                        sourceApp: "WireLens Browser"
                    )
                    self.onFlowCaptured(flow)
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.model.isLoading = false }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "wirelens",
                  let dict = message.body as? [String: Any],
                  let urlStr = dict["url"] as? String,
                  let url = URL(string: urlStr),
                  let host = url.host else { return }

            let method = (dict["method"] as? String) ?? "GET"
            let status = dict["status"] as? Int
            let statusText = (dict["statusText"] as? String) ?? ""
            let reqH = ((dict["reqHeaders"] as? [String: Any]) ?? [:]).map { HTTPHeader(name: $0.key, value: "\($0.value)") }
            let resH = ((dict["resHeaders"] as? [String: Any]) ?? [:]).map { HTTPHeader(name: $0.key, value: "\($0.value)") }
            let reqBody = (dict["reqBody"] as? String) ?? ""
            let resBody = (dict["resBody"] as? String) ?? ""
            let duration = (dict["durationMs"] as? Double) ?? 1
            let error = dict["error"] as? String

            let flow = CapturedFlow(
                timestamp: Date(),
                method: method,
                scheme: url.scheme ?? "https",
                host: host,
                port: url.port ?? ((url.scheme == "https") ? 443 : 80),
                path: url.path.isEmpty ? "/" : url.path,
                query: url.query ?? "",
                requestHeaders: reqH,
                requestBody: Data(reqBody.utf8),
                statusCode: (status == 0 ? nil : status),
                statusMessage: statusText,
                responseHeaders: resH,
                responseBody: Data(resBody.utf8),
                state: error == nil ? .completed : .failed,
                isTLS: url.scheme == "https",
                isDecrypted: true,
                errorMessage: error,
                timing: FlowTiming(waitMs: duration * 0.75, receiveMs: duration * 0.25),
                sourceApp: "WireLens Browser"
            )
            DispatchQueue.main.async {
                self.onFlowCaptured(flow)
            }
        }
    }
}
