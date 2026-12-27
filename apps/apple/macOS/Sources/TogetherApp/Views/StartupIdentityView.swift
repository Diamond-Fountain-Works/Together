import SwiftUI
import TogetherCore

struct StartupIdentityView: View {
    let needsMigration: Bool
    let error: String?
    let retry: () -> Void
    @State private var token = UUID().uuidString

    private struct Page: Encodable {
        let kind = "devices"
        let token, title: String
        let error: String?
        let items: [[String: String]]
    }

    var body: some View {
        let title = Copy.text(needsMigration ? "identity.migration.title" : "copy.empty_state.d1dea5d8aa17")
        let notes = needsMigration ? [["id":"identity.guidance", "type":"note", "label":Copy.text("identity.migration.guidance")]] : []
        let action = Copy.text(needsMigration ? "identity.migration.action" : "identity.action.retry")
        let page = Page(token: token, title: title, error: error, items: notes + [["id":"identity.recover", "label":action]])
        TogetherWebView(page: page) { command in
            if command["token"] == token && command["action"] == "identity.recover" { retry() }
        }.togetherSheetSize(width: 540, height: 420)
    }
}
