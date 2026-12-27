import SwiftUI
import WebKit
import TogetherCore

/// A single local document receives a display projection and returns scoped commands.
@MainActor struct TogetherWebView {
    typealias Command = [String: String]
    private var options: [String: String]
    private var submit: (String) -> Void
    private var draftToken: String?

    init(selected: RelationshipLabel?, onContinue: @escaping (RelationshipLabel) -> Void) {
        var config = ["lang": LanguageSettings.shared.language.rawValue]
        config["role"] = selected?.rawValue
        options = config
        submit = { if let role = RelationshipLabel(rawValue: $0), role != .unknown { onContinue(role) } }
    }

    init<Page: Encodable>(page: Page, draftToken: String? = nil, perform: @escaping (Command) -> Void) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(page)) ?? Data()
        options = ["lang": LanguageSettings.shared.language.rawValue, "screen": String(decoding: data, as: UTF8.self)]
        self.draftToken = draftToken
        submit = { raw in
            if let command = try? JSONDecoder().decode(Command.self, from: Data(raw.utf8)) { perform(command) }
        }
    }

    func duringSetup(paired: Bool, move: @escaping (Bool) -> Void) -> TogetherWebView {
        var view = self
        if let screen = options["screen"] {
            view.options["screen"] = #"{"kind":"setupConnection","paired":\#(paired),"connection":\#(screen)}"#
        }
        view.submit = { raw in
            guard let command = try? JSONDecoder().decode(Command.self, from: Data(raw.utf8)) else { return }
            switch command["action"] {
            case "back": move(false)
            case "continue": move(true)
            default: submit(raw)
            }
        }
        return view
    }

    func navigation(_ model: ApplicationModel) -> TogetherWebView {
        let section = model.section
        let shell = WorkspaceNavigation(model)
        var view = self
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let encoded = try? encoder.encode(shell), let screen = options["screen"] {
            view.options["screen"] = #"{"shell":\#(String(decoding: encoded, as: UTF8.self)),"content":\#(screen)}"#
        }
        view.submit = { raw in
            guard model.section == section, model.sheet == nil,
                  let command = try? JSONDecoder().decode(Command.self, from: Data(raw.utf8)),
                  command["token"] == section.rawValue else { return }
            if !shell.receive(command, model: model) { submit(raw) }
        }
        return view
    }

    @Environment(\.colorScheme) private var scheme

    @MainActor final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var submit: (String) -> Void
        private var latest: [String: String]
        private var ready = false
        private var draftToken: String?
        private var checkpoint: String?
        init(_ parent: TogetherWebView) {
            latest = parent.options
            submit = parent.submit
            draftToken = parent.draftToken
        }

        func installInitialState(in scripts: WKUserContentController) {
            var initial = latest
            initial["checkpoint"] = checkpoint
            guard let data = try? JSONEncoder().encode(initial) else { return }
            scripts.removeAllUserScripts()
            scripts.addUserScript(WKUserScript(source: "window.togetherSetup = " + String(decoding: data, as: UTF8.self),
                                               injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }

        func update(_ parent: TogetherWebView, web: WKWebView) {
            submit = parent.submit
            if draftToken != parent.draftToken {
                draftToken = parent.draftToken
                checkpoint = nil
            }
            guard latest != parent.options else { return }
            latest = parent.options
            if ready { publish(to: web) }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            ready = true
            publish(to: webView)
        }

        private func publish(to web: WKWebView) {
            guard let screen = latest["screen"] else { return }
            web.callAsyncJavaScript("window.togetherUpdate(screen, lang)",
                arguments: ["screen": screen, "lang": latest["lang"] ?? "en"],
                in: nil, in: .page, completionHandler: nil)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, message.name == "togetherSetup",
                  let raw = message.body as? String else { return }
            if let draftToken, let command = try? JSONDecoder().decode(Command.self, from: Data(raw.utf8)),
               command["action"] == "draft" {
                if command["token"] == draftToken { checkpoint = command["value"] }
                return
            }
            submit(raw)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            decisionHandler(navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            ready = false
            installInitialState(in: webView.configuration.userContentController)
            if let html = TogetherWebView.document { webView.loadHTMLString(html, baseURL: nil) }
        }
    }

    @MainActor func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor func makeView(_ coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let scripts = configuration.userContentController
        scripts.add(coordinator, name: "togetherSetup")
        coordinator.installInitialState(in: scripts)
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = coordinator
        if let html = Self.document { web.loadHTMLString(html, baseURL: nil) }
        return web
    }

    // Every sheet uses identical packaged code. Each page still has its own nonpersistent state.
    private static let document: String? = {
        // Xcode and the compatibility packager put HTML in the app itself.
        // A SwiftPM test or command-line build uses a separate resource bundle.
        var url = Bundle.main.url(forResource: "TogetherWelcome", withExtension: "html")
        #if SWIFT_PACKAGE
        if url == nil { url = Bundle.module.url(forResource: "TogetherWelcome", withExtension: "html") }
        #endif
        guard let url else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }()
}

#if os(macOS)
extension TogetherWebView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeView(context.coordinator) }
    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.update(self, web: web)
        web.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
    }
}
#else
extension TogetherWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { makeView(context.coordinator) }
    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.update(self, web: web)
        web.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
    }
}
#endif
