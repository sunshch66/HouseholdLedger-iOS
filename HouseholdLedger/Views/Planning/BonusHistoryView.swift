import SwiftUI
import Charts

struct BonusHistoryView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var showAdd = false

    private var sortedHistory: [YearEndBonusRecord] {
        store.bonusHistory.sorted { $0.rocYear < $1.rocYear }
    }

    private var totalGross: Double { sortedHistory.reduce(0) { $0 + $1.grossAmount } }
    private var totalNet: Double { sortedHistory.reduce(0) { $0 + $1.netAmount } }

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    KPITile(title: "歷年總額（稅前）", value: Formatters.compactTWD(totalGross), subtitle: Formatters.twd(totalGross), tint: Color(hex: "#059669"))
                    KPITile(title: "歷年實領（扣5%）", value: Formatters.compactTWD(totalNet), subtitle: "共 \(sortedHistory.count) 年度", tint: .accentColor)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if !sortedHistory.isEmpty {
                Section("歷年年終走勢") {
                    Chart(sortedHistory) { item in
                        BarMark(
                            x: .value("年度", "\(item.rocYear)"),
                            y: .value("獎金", item.grossAmount)
                        )
                        .foregroundStyle(Color.accentColor.gradient)
                        .cornerRadius(5)
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { val in
                            AxisGridLine()
                            if let num = val.as(Double.self) {
                                AxisValueLabel(Formatters.compactTWD(num))
                            }
                        }
                    }
                    .frame(height: 180)
                    .padding(.vertical, 6)
                }
            }

            Section("年度明細（由新到舊）") {
                ForEach(sortedHistory.reversed()) { rec in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("民國 \(rec.rocYear) 年")
                                .font(.headline)
                            Text("預扣 5%：\(Formatters.twd(rec.withheldTax))\(rec.note.isEmpty ? "" : " · \(rec.note)")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Formatters.twd(rec.grossAmount))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Text("實領 \(Formatters.twd(rec.netAmount))")
                                .font(.caption2)
                                .foregroundStyle(Color(hex: "#059669"))
                                .monospacedDigit()
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.deleteBonus(id: rec.id)
                        } label: {
                            Label("刪除", systemImage: "trash")
                        }
                    }
                }
            }

            Section {
                Button {
                    showAdd = true
                } label: {
                    Label("新增年終獎金紀錄", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .listStyle(.insetGrouped)
        .sheet(isPresented: $showAdd) {
            AddBonusSheet(defaultROCYear: store.selectedROCYear) { store.upsertBonus($0) }
        }
    }
}

private struct AddBonusSheet: View {
    @Environment(\.dismiss) private var dismiss
    let defaultROCYear: Int
    let onSave: (YearEndBonusRecord) -> Void

    @State private var rocYear: Int
    @State private var date: Date
    @State private var grossAmount: Double = 1_000_000
    @State private var note: String = ""

    init(defaultROCYear: Int, onSave: @escaping (YearEndBonusRecord) -> Void) {
        self.defaultROCYear = defaultROCYear
        self.onSave = onSave
        _rocYear = State(initialValue: defaultROCYear)
        _date = State(initialValue: ROCCalendar.date(rocYear: defaultROCYear, month: 2, day: 10))
    }

    var body: some View {
        NavigationStack {
            Form {
                Stepper("民國 \(rocYear) 年", value: $rocYear, in: 80...150)
                DatePicker("發放日期", selection: $date, displayedComponents: .date)
                HStack {
                    Text("稅前獎金金額")
                    Spacer()
                    TextField("金額", value: $grossAmount, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 130)
                }
                TextField("備註（例如：概估／實際）", text: $note)
            }
            .navigationTitle("新增年終紀錄")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        onSave(YearEndBonusRecord(rocYear: rocYear, date: date, grossAmount: grossAmount, note: note))
                        dismiss()
                    }
                    .disabled(grossAmount <= 0)
                }
            }
        }
    }
}
