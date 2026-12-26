import AppKit
import WebKit
import Testing
import TogetherCore
@testable import TogetherApp

@MainActor struct SetupWebViewTests {
    @Test func reactRoleSelectionUsesTheOfflineWebKitBridge() async throws {
        _ = NSApplication.shared
        var received: [RelationshipLabel] = []
        let host = TogetherWebView(selected: .girlfriend) { received.append($0) }
        let web = host.makeView(host.makeCoordinator())
        web.frame = NSRect(x: 0, y: 0, width: 620, height: 468)
        defer { web.configuration.userContentController.removeScriptMessageHandler(forName: "togetherSetup") }
        func run(_ js: String) async throws -> Bool {
            try await withCheckedThrowingContinuation { continuation in
                web.evaluateJavaScript(js) { value, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: value as? Bool == true) }
                }
            }
        }
        for _ in 0..<100 {
            if try await run("!!document.querySelector('.choices button')") { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        try #require(try await run("document.querySelectorAll('.choices button').length === 2"))
        #expect(received.isEmpty)
        _ = try await run("window.webkit.messageHandlers.togetherSetup.postMessage('unknown');document.querySelector('.choices button').click();true")
        _ = try await run("document.querySelector('footer button:last-child').click();true")
        for _ in 0..<40 where received.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
        #expect(received == [.boyfriend])
    }
}
