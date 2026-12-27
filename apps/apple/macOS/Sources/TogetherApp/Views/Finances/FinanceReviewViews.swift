import SwiftUI
import TogetherCore

struct FinanceChangeBanner: View {
    @ObservedObject var model: ApplicationModel
    private var changes: [FinanceChange] { model.financialBannerChanges }
    var body: some View {
        bannerContent.padding(16).togetherMaterialSurface().accessibilityIdentifier("finance.banner")
            .onAppear { model.markFinancialBannerPresented() }.onChange(of: changes.map(\.id)) { _ in model.markFinancialBannerPresented() }
    }
    @ViewBuilder private var bannerContent: some View {
        #if os(iOS)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: TogetherSymbols.name("arrow.triangle.2.circlepath")).foregroundColor(TogetherTheme.rose)
                summary.frame(maxWidth: .infinity, alignment: .leading)
                dismissButton
            }
            detailButton.frame(maxWidth: .infinity, alignment: .trailing)
        }
        #else
        HStack(spacing: 14) {
            Image(systemName: TogetherSymbols.name("arrow.triangle.2.circlepath")).foregroundColor(TogetherTheme.rose)
            summary
            Spacer()
            detailButton
            dismissButton
        }
        #endif
    }
    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            let deposits = changes.filter { $0.type == .reserveEntry && $0.action == .create && model.engine.snapshot.finance.reserves[$0.entityId]?.kind == .deposit }
            let depositors = Set(deposits.compactMap { model.engine.snapshot.finance.reserves[$0.entityId]?.depositedBy })
            if deposits.count == changes.count, depositors.count == 1, let total = try? FinanceMoney.sum(deposits.compactMap(\.newCNYMinor)), let user = depositors.first {
                Text(Copy.format("finance.banner.deposits", model.name(user), FinanceMoney.display(total)))
            } else { Text(Copy.format("finance.banner.changes", String(changes.count))) }
        }
    }
    private var detailButton: some View {
        Button(Copy.text("copy.action.db8db0530432")) { model.section = .finances; model.financeTab = .reserves; model.showFinance(.changes); model.dismissFinancialBanner() }
            .togetherTouchTarget()
    }
    private var dismissButton: some View {
        Button { model.dismissFinancialBanner() } label: { Image(systemName: TogetherSymbols.name("xmark")) }
            .togetherTouchTarget().buttonStyle(.plain).accessibilityLabel(Copy.text("copy.action.3fd47edce45b"))
    }
}
extension FinanceEditorSession {
    func loadHistory() {
        configure("history", "finance.action.changes")
        page.rows = engine.financialChanges().map { change in
            var lines = [Copy.text("finance.change." + change.type.rawValue + "." + change.action.rawValue)]
            if !change.title.isEmpty { lines.append(change.title) }
            if let new = change.newCNYMinor {
                if let old = change.oldCNYMinor, old != new {
                    lines.append(Copy.format("finance.change.amount", FinanceMoney.display(old), FinanceMoney.display(new)))
                } else { lines.append(FinanceMoney.display(new)) }
            }
            if change.resolution != .effective { lines.append(Copy.text("sync.resolution." + change.resolution.rawValue)) }
            if let month = change.effectiveMonth { lines.append(Copy.format("finance.change.effective", month.iso)) }
            if let payment = change.newPayment, payment != change.oldPayment { lines.append(model.financialPaymentName(payment)) }
            if let status = change.reviewStatus { lines.append(Copy.text("finance.status." + status.rawValue)) }
            if let active = change.active { lines.append(Copy.text(active ? "finance.status.active" : "finance.status.paused")) }
            return ["id": change.id.uuidString, "title": model.name(change.actorId), "date": Copy.date(change.createdAt),
                    "detail": lines.joined(separator: " · ")]
        }
    }
}
