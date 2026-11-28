import SwiftUI

struct LedgerHubView: View {
    let onOpenSettings: () -> Void
    @State private var segment = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("帳本模式", selection: $segment) {
                    Text("年度帳本").tag(0)
                    Text("每月零花").tag(1)
                    Text("子女請款").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                switch segment {
                case 0:
                    CashflowLedgerView()
                case 1:
                    AllowanceView()
                default:
                    ParentFamilyReimbursementView()
                }
            }
            .navigationTitle(titleForSegment)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
    }

    private var titleForSegment: String {
        switch segment {
        case 0: return "年度收支帳本"
        case 1: return "每月零花一覽"
        default: return "子女即時請款"
        }
    }
}
