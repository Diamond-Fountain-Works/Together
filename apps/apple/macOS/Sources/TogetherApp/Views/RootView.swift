import SwiftUI
import TogetherCore
#if os(iOS)
import UIKit
#endif

struct RootView: View {
    @ObservedObject var model: ApplicationModel
    var body: some View {
        VStack(spacing: 0) {
            if !model.changeBannerEvents.isEmpty { SharedChangeBanner(model: model) }
            else if !model.financialBannerChanges.isEmpty { FinanceChangeBanner(model: model) }
            WorkspaceHost(model: model)
        }
            .togetherTint(TogetherTheme.rose)
            .sheet(item: $model.sheet, onDismiss: model.sheetDismissed) { sheet in
                sheetContent(sheet).togetherTint(TogetherTheme.rose)
                    .environment(\.locale, LanguageSettings.shared.language.locale)
            }
            .alert(isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
                Alert(title: Text(Copy.text("copy.guidance.1f0a01abb190")), message: Text(model.errorMessage ?? ""),
                      dismissButton: .default(Text(Copy.text("copy.action.f867f3417859"))) { model.errorMessage = nil })
            }
            .togetherTask { model.start() }
            .onChange(of: model.completedSyncCount) { _ in model.checkStartupGifts() }
            .onChange(of: model.engine.changeNumber) { _ in model.checkStartupGifts(); model.refreshFinancialState(); model.refreshSharedChanges() }
            .onChange(of: model.section) { _ in model.noteUserInteraction() }
            .onReceive(NotificationCenter.default.publisher(for: TogetherPlatform.becameActive)) { _ in model.currentDate = model.engine.dateProvider.now() }
    }

    @ViewBuilder private func sheetContent(_ sheet: AppSheet) -> some View {
        switch sheet {
        case .task(let id): TaskEditorView(model: model, task: id.flatMap { model.engine.snapshot.tasks[$0] })
        case .nextTime(let id): NextTimeView(model: model, taskId: id)
        case .grant: GrantEditorView(model: model)
        case .grantDetail(let id): GrantDetailView(model: model, grantId: id)
        case .wish(let id): WishEditorView(model: model, grantId: id)
        case .adjustment(let id): GrantAdjustmentView(model: model, grantId: id)
        case .crop: AvatarCropView(model: model)
        case .advisor: AdvisorView(model: model)
        case .whatsNew: WhatsNewView(model: model)
        case .initialSetup: InitialSetupView(model: model).togetherInteractiveDismissDisabled()
        case .giftEditor(let reply): GiftEditorView(model: model, replyTo: reply)
        case .giftHistory: GiftHistoryView(model: model)
        case .giftReveal(let ids, let automatic): GiftRevealView(model: model, giftIds: ids, automatic: automatic)
        case .finance(let sheet): FinanceSheetView(model: model, sheet: sheet)
        case .changes: SharedChangeHistoryView(model: model)
        case .devices: DeviceManagementView(model: model)
        }
    }
}

/// A scene may own an optional model in State. Observe the concrete session here
/// so an enrollment replacement is received on old systems as well as modern UI.
struct TogetherSessionView: View {
    @ObservedObject var model: ApplicationModel
    let replace: (ApplicationModel) -> Void
    var body: some View {
        RootView(model: model)
            .onChange(of: model.requestedReplica?.identity.descriptor.deviceId) { _ in
                if let engine = model.requestedReplica { replace(model.replacement(with: engine)) }
            }
    }
}
