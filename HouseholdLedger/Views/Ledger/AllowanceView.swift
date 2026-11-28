import SwiftUI

struct AllowanceView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var editingMonthItem: MonthlyAllowance? = nil
    @State private var syncToast: String? = nil

    private var items: [MonthlyAllowance] {
        store.allowances(for: store.selectedROCYear)
    }

    private var totalCash: Double { items.reduce(0) { $0 + $1.cashAmount } }
    private var totalCard: Double { items.reduce(0) { $0 + $1.cardAmount } }
    private var grandTotal: Double { totalCash + totalCard }
    private var activeMonthsCount: Int { max(1, items.filter { $0.total > 0 }.count) }
    private var avgPerMonth: Double { (grandTotal / Double(activeMonthsCount)).rounded() }

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    KPITile(title: "年度零花總計", value: Formatters.twd(grandTotal), subtitle: "現金＋刷卡", tint: Color(hex: "#F97316"))
                    KPITile(title: "累計月平均", value: Formatters.twd(avgPerMonth), subtitle: "已填寫 \(activeMonthsCount) 個月", tint: .accentColor)
                    KPITile(title: "現金合計", value: Formatters.twd(totalCash))
                    KPITile(title: "刷卡合計", value: Formatters.twd(totalCard))
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if let syncToast {
                Section {
                    Label(syncToast, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "#059669"))
                }
            }

            Section("民國 \(store.selectedROCYear) 年 1–12 月零花明細（點擊編輯）") {
                ForEach(items) { item in
                    let runningAvg = cumulativeAverage(upTo: item.month)
                    Button {
                        editingMonthItem = item
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(item.month) 月")
                                    .font(.headline)
                                    .frame(width: 44, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("現金 \(Formatters.twd(item.cashAmount)) · 刷卡 \(Formatters.twd(item.cardAmount))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    if !item.note.isEmpty {
                                        Text(item.note)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(Formatters.twd(item.total))
                                        .font(.subheadline.weight(.bold))
                                        .monospacedDigit()
                                    Text("月均 \(Formatters.compactTWD(runningAvg))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        if item.total > 0 {
                            Button {
                                store.syncAllowanceToLedger(item)
                                syncToast = "已將 \(item.month) 月零花 \(Formatters.twd(item.total)) 同步寫入年度帳本。"
                            } label: {
                                Label("寫入帳本", systemImage: "arrow.right.doc.on.clipboard")
                            }
                            .tint(.accentColor)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .sheet(item: $editingMonthItem) { item in
            AllowanceEditorSheet(item: item) { updated, syncNow in
                store.updateAllowance(updated)
                if syncNow {
                    store.syncAllowanceToLedger(updated)
                    syncToast = "已更新並同步 \(updated.month) 月零花至年度帳本。"
                }
            }
        }
    }

    private func cumulativeAverage(upTo month: Int) -> Double {
        let sum = items.filter { $0.month <= month }.reduce(0) { $0 + $1.total }
        return (sum / Double(max(1, month))).rounded()
    }
}

private struct AllowanceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: MonthlyAllowance
    @State private var syncToLedger = false
    let onSave: (MonthlyAllowance, Bool) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("民國 \(item.rocYear) 年 \(item.month) 月零花") {
                    HStack {
                        Text("現金支出")
                        Spacer()
                        TextField("0", value: $item.cashAmount, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("刷卡支出")
                        Spacer()
                        TextField("0", value: $item.cardAmount, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("本月小計")
                            .fontWeight(.semibold)
                        Spacer()
                        Text(Formatters.twd(item.total))
                            .fontWeight(.bold)
                            .monospacedDigit()
                    }
                    TextField("備註（例如：含運動與教育費）", text: $item.note)
                }

                Section {
                    Toggle("儲存時同步寫入年度帳本「生活費」", isOn: $syncToLedger)
                }
            }
            .navigationTitle("編輯 \(item.month) 月零花")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        onSave(item, syncToLedger)
                        dismiss()
                    }
                }
            }
        }
    }
}
