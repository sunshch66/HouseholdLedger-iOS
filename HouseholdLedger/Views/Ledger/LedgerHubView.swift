import SwiftUI

struct LedgerHubView: View {
    let onOpenSettings: () -> Void
    @State private var segment = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("帳本模式", selection: $segment) {
                    Text("年度收支帳本").tag(0)
                    Text("每月零花 (現金/刷卡)").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                if segment == 0 {
                    CashflowLedgerView()
                } else {
                    AllowanceView()
                }
            }
            .navigationTitle(segment == 0 ? "年度收支帳本" : "每月零花一覽")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
    }
}
