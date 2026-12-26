import TogetherCore

struct WorkspaceNavigation: Encodable {
    let current, title, label, state: String
    let sections: [[String:String]]
    let gift = Copy.text("copy.action.fb24523a7f34")
    let gifts = Copy.text("copy.action.1555373b2da2")
    let changes = Copy.text("sync.changes.title")
    let devices = Copy.text("device.title")
    let advisor = Copy.text("copy.action.58383b09e244")
    let whatsNew = Copy.text("copy.action.561b17edc33d")
    let online: Bool
    var language, languageLabel: String?
    var languages: [[String:String]]?

    @MainActor init(_ model: ApplicationModel) {
        let section = model.section
        current = section.rawValue
        title = section == .home ? Copy.text("copy.status.330e6de0a0e3") : section.title
        label = Copy.text("navigation.more")
        state = model.connectionState.displayName
        online = model.isOnline
        sections = AppSection.allCases.map { ["value": $0.rawValue, "label": $0.title] }
        if section == .settings {
            language = LanguageSettings.shared.language.rawValue
            languageLabel = Copy.text("language.title")
            languages = AppLanguage.allCases.map { ["tag": $0.rawValue, "label": Copy.text("language.option." + $0.rawValue)] }
        }
    }

    @MainActor func receive(_ command: TogetherWebView.Command, model: ApplicationModel) -> Bool {
        let value = command["value"] ?? ""
        switch command["action"] {
        case "navigate": if let next = AppSection(rawValue: value) { model.section = next }
        case "language": if model.section == .settings, let choice = AppLanguage(rawValue: value) {
            LanguageSettings.shared.language = choice
        }
        case "menu":
            switch value {
            case "gift": model.show(.giftEditor(nil))
            case "gifts": model.show(.giftHistory)
            case "changes": model.show(.changes)
            case "devices": model.show(.devices)
            case "advisor": model.show(.advisor)
            case "whatsNew": model.show(.whatsNew)
            default: break
            }
        default: return false
        }
        return true
    }
}
