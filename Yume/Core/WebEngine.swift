import AppKit
import WebKit

enum MusicError: LocalizedError {
    case notReady, server(String), badResponse
    var errorDescription: String? {
        switch self {
        case .notReady: String(localized: "O YouTube Music não respondeu. Verifique sua conexão e tente de novo.")
        case .server(let m): String(localized: "O YouTube Music recusou o pedido (\(m)).")
        case .badResponse: String(localized: "O YouTube Music respondeu em um formato inesperado.")
        }
    }
}

/// Mantém a página oficial viva em uma janela oculta. Ela toca o áudio,
/// guarda a sessão do Google e responde às consultas da biblioteca.
@MainActor
final class WebEngine: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, NSWindowDelegate {
    static let home = URL(string: "https://music.youtube.com/")!
    private static let signIn = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2Fsignin%3Faction_handle_signin%3Dtrue%26next%3Dhttps%253A%252F%252Fmusic.youtube.com%252F")!

    /// O conteúdo do site vem no mesmo idioma das telas do app.
    static let language = Bundle.main.preferredLocalizations.first?.hasPrefix("pt") == true ? "pt" : "en"

    let webView: WKWebView
    private let window: NSWindow
    private var signingIn = false
    var onMessage: (([String: Any]) -> Void)?
    var onSession: ((Bool) -> Void)?

    init(store: WKWebsiteDataStore? = nil) {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = store ?? .default()
        c.mediaTypesRequiringUserActionForPlayback = []
        // Sem isto o site trata o WebKit do app como navegador sem suporte.
        c.applicationNameForUserAgent = "Version/27.0 Safari/605.1.15"
        c.preferences.inactiveSchedulingPolicy = .none
        c.userContentController.addUserScript(WKUserScript(source: Bridge.source(language: Self.language), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 720), configuration: c)
        window = NSWindow(contentRect: webView.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        c.userContentController.add(self, name: Bridge.handler)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
    }

    func start() { webView.load(URLRequest(url: Self.home)) }

    // MARK: Sessão

    func showSignIn() {
        signingIn = true
        window.title = String(localized: "Entrar com o Google")
        webView.load(URLRequest(url: Self.signIn))
        present()
    }

    func showOfficialPlayer() {
        window.title = String(localized: "Player oficial do YouTube Music")
        present()
    }

    private func present() {
        reclaim()
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
    }

    func signOut() async {
        let store = webView.configuration.websiteDataStore
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        start()
    }

    /// Fechar só esconde: destruir a página pararia a música.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        window.orderOut(nil)
        if signingIn {
            signingIn = false
            if webView.url?.host != Self.home.host { start() }
        }
        return false
    }

    // MARK: Vídeo

    /// Empresta a página para uma tela do app, mostrando só o vídeo.
    func attach(to view: NSView) {
        guard !window.isVisible, webView.superview !== view else { return }
        if window.contentView === webView { window.contentView = NSView() }
        webView.removeFromSuperview()
        webView.frame = view.bounds
        webView.autoresizingMask = [.width, .height]
        view.addSubview(webView)
        isolate(true)
    }

    func release(from view: NSView) {
        if webView.superview === view { reclaim() }
    }

    private func reclaim() {
        guard window.contentView !== webView else { return }
        webView.removeFromSuperview()
        window.contentView = webView
        isolate(false)
    }

    private func isolate(_ on: Bool) {
        Task { _ = try? await webView.callAsyncJavaScript("window.__yume?.isolate(on)", arguments: ["on": on], contentWorld: .page) }
    }

    // MARK: Chamadas

    func waitUntilReady() async throws {
        for _ in 0..<100 {
            if (try? await webView.callAsyncJavaScript("return !!window.__yume?.ready()", contentWorld: .page)) as? Bool == true { return }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw MusicError.notReady
    }

    func api(_ endpoint: String, _ body: [String: Any], query: String = "") async throws -> JSON {
        try await waitUntilReady()
        let result: Any?
        do {
            result = try await webView.callAsyncJavaScript(
                "return await window.__yume.api(endpoint, body, query)",
                arguments: ["endpoint": endpoint, "body": body, "query": query], contentWorld: .page)
        } catch {
            throw MusicError.server((error as NSError).userInfo["WKJavaScriptExceptionMessage"] as? String ?? error.localizedDescription)
        }
        guard let text = result as? String, let json = try? JSON(text: text) else { throw MusicError.badResponse }
        return json
    }

    func play(videoID: String, playlistID: String?, shuffle: Bool) async throws {
        try await waitUntilReady()
        _ = try await webView.callAsyncJavaScript(
            "window.__yume.play(v, p, s)",
            arguments: ["v": videoID, "p": playlistID ?? "", "s": shuffle], contentWorld: .page)
    }

    func command(_ name: String, _ value: Double = 0) {
        Task {
            _ = try? await webView.callAsyncJavaScript(
                "window.__yume?.command(n, v)", arguments: ["n": name, "v": value], contentWorld: .page)
        }
    }

    // MARK: Delegates

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.securityOrigin.host == Self.home.host, let body = message.body as? [String: Any] else { return }
        onMessage?(body)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.host == Self.home.host else { return }
        Task {
            let value = try? await webView.callAsyncJavaScript("return !!window.ytcfg?.get('LOGGED_IN')", contentWorld: .page)
            let loggedIn = value as? Bool ?? false
            if signingIn && loggedIn { signingIn = false; window.orderOut(nil) }
            onSession?(loggedIn)
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { start() }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, url.scheme == "https" {
            if url.host == "accounts.google.com" { webView.load(action.request) } else { NSWorkspace.shared.open(url) }
        }
        return nil
    }
}
