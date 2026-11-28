import SwiftUI

struct ETFPortfolioView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var showAddETF = false
    @State private var selectedETF: ETFHolding? = nil

    private var totalCost: Double { store.etfs.reduce(0) { $0 + $1.totalCost } }
    private var totalMarketValue: Double { store.etfs.reduce(0) { $0 + $1.marketValue } }
    private var totalDividends: Double { store.etfs.reduce(0) { $0 + $1.totalDividends } }
    private var totalReturn: Double { (totalMarketValue - totalCost + totalDividends).rounded() }

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    KPITile(title: "總投入成本", value: Formatters.compactTWD(totalCost), subtitle: Formatters.twd(totalCost))
                    KPITile(title: "目前總市值", value: Formatters.compactTWD(totalMarketValue), subtitle: Formatters.twd(totalMarketValue))
                    KPITile(title: "累計領取配息", value: Formatters.twd(totalDividends), tint: Color(hex: "#0284C7"))
                    KPITile(
                        title: "含息總損益",
                        value: Formatters.signedTWD(totalReturn),
                        subtitle: totalCost > 0 ? Formatters.percent(totalReturn / totalCost, digits: 2) : "0%",
                        tint: totalReturn >= 0 ? Color(hex: "#059669") : Color(hex: "#E11D48")
                    )
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if store.etfs.isEmpty {
                ContentUnavailableView("尚無 ETF 持股", systemImage: "chart.line.uptrend.xyaxis", description: Text("新增 ETF 標的以追蹤成本、淨值與歷次配息。"))
            } else {
                Section("持股與配息明細（點擊管理配息）") {
                    ForEach(store.etfs) { etf in
                        Button {
                            selectedETF = etf
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(etf.ticker) \(etf.name)")
                                            .font(.headline)
                                        Text("\(etf.ownerLabel) · \(String(format: "%.1f", etf.lots)) 張（\(Int(etf.shares)) 股）")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(Formatters.signedTWD(etf.totalReturnWithDividends))
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(etf.totalReturnWithDividends >= 0 ? Color(hex: "#059669") : Color(hex: "#E11D48"))
                                            .monospacedDigit()
                                        Text("含息 \(Formatters.percent(etf.totalReturnRate, digits: 2))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                HStack {
                                    Text("均價 \(Formatters.price(etf.averageCost)) → 現價 \(Formatters.price(etf.currentPrice))")
                                    Spacer()
                                    Text("累計配息 \(Formatters.twd(etf.totalDividends))")
                                        .foregroundStyle(Color(hex: "#0284C7"))
                                }
                                .font(.caption)
                                .monospacedDigit()
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteETF(id: etf.id)
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    showAddETF = true
                } label: {
                    Label("新增 ETF 持股", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .listStyle(.insetGrouped)
        .sheet(isPresented: $showAddETF) {
            ETFEditorSheet(holding: nil) { store.upsertETF($0) }
        }
        .sheet(item: $selectedETF) { etf in
            ETFDetailSheet(holding: etf) { updated in
                store.upsertETF(updated)
            }
        }
    }
}

private struct ETFEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let holding: ETFHolding?
    let onSave: (ETFHolding) -> Void

    @State private var ticker: String
    @State private var name: String
    @State private var ownerLabel: String
    @State private var shares: Double
    @State private var averageCost: Double
    @State private var totalCost: Double
    @State private var currentPrice: Double
    @State private var breakEvenPrice: Double
    @State private var purchaseDate: Date
    @State private var note: String

    init(holding: ETFHolding?, onSave: @escaping (ETFHolding) -> Void) {
        self.holding = holding
        self.onSave = onSave
        _ticker = State(initialValue: holding?.ticker ?? "00795B")
        _name = State(initialValue: holding?.name ?? "")
        _ownerLabel = State(initialValue: holding?.ownerLabel ?? "家庭帳戶")
        _shares = State(initialValue: holding?.shares ?? 10_000)
        _averageCost = State(initialValue: holding?.averageCost ?? 30)
        _totalCost = State(initialValue: holding?.totalCost ?? 300_000)
        _currentPrice = State(initialValue: holding?.currentPrice ?? 30)
        _breakEvenPrice = State(initialValue: holding?.breakEvenPrice ?? 30)
        _purchaseDate = State(initialValue: holding?.purchaseDate ?? Date())
        _note = State(initialValue: holding?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("ETF 基本資訊") {
                    TextField("代號（如 00795B / 00919）", text: $ticker)
                    TextField("名稱", text: $name)
                    TextField("歸屬帳戶／成員", text: $ownerLabel)
                    DatePicker("買進日期", selection: $purchaseDate, displayedComponents: .date)
                }
                Section("股數與價格") {
                    row("持有股數（1張=1000股）", value: $shares)
                    row("成交均價", value: $averageCost)
                    row("投資總成本", value: $totalCost)
                    row("目前現價", value: $currentPrice)
                    row("損益平衡價", value: $breakEvenPrice)
                    TextField("備註", text: $note)
                }
            }
            .navigationTitle(holding == nil ? "新增 ETF" : "編輯 ETF")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let model = ETFHolding(
                            id: holding?.id ?? UUID(),
                            ticker: ticker.uppercased(),
                            name: name.isEmpty ? ticker.uppercased() : name,
                            ownerLabel: ownerLabel,
                            shares: shares,
                            averageCost: averageCost,
                            totalCost: totalCost,
                            currentPrice: currentPrice,
                            breakEvenPrice: breakEvenPrice,
                            purchaseDate: purchaseDate,
                            dividends: holding?.dividends ?? [],
                            note: note
                        )
                        onSave(model)
                        dismiss()
                    }
                    .disabled(ticker.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func row(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
        }
    }
}

private struct ETFDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var holding: ETFHolding
    let onUpdate: (ETFHolding) -> Void

    @State private var divDate: Date = Date()
    @State private var divPerShare: Double = 0.35
    @State private var divNote: String = "配息入帳"
    @State private var divIsEstimate: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section("現價與績效") {
                    HStack {
                        Text("目前現價")
                        Spacer()
                        TextField("現價", value: $holding.currentPrice, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                            .onChange(of: holding.currentPrice) { _, _ in onUpdate(holding) }
                    }
                    kv("持有張數", "\(String(format: "%.1f", holding.lots)) 張（\(Int(holding.shares)) 股）")
                    kv("目前淨值", Formatters.twd(holding.marketValue))
                    kv("未實現價差", Formatters.signedTWD(holding.unrealizedPnL))
                    kv("累計配息", Formatters.twd(holding.totalDividends))
                    kv("含息總損益", "\(Formatters.signedTWD(holding.totalReturnWithDividends)) (\(Formatters.percent(holding.totalReturnRate, digits: 2)))")
                }

                Section("新增配息紀錄") {
                    DatePicker("配息日期", selection: $divDate, displayedComponents: .date)
                    HStack {
                        Text("每股配息 (元)")
                        Spacer()
                        TextField("0.35", value: $divPerShare, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    Toggle("標記為預估配息", isOn: $divIsEstimate)
                    TextField("備註", text: $divNote)
                    Button("加入配息（約 \(Formatters.twd((holding.shares * divPerShare).rounded()))）") {
                        let rec = ETFDividendRecord(
                            date: divDate,
                            shares: holding.shares,
                            dividendPerShare: divPerShare,
                            actualAmount: (holding.shares * divPerShare).rounded(),
                            isEstimate: divIsEstimate,
                            note: divNote
                        )
                        holding.dividends.insert(rec, at: 0)
                        onUpdate(holding)
                    }
                }

                Section("歷次配息明細（\(holding.dividends.count) 筆）") {
                    ForEach(holding.dividends) { rec in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Formatters.shortDate(rec.date)) · 每股 \(Formatters.price(rec.dividendPerShare))")
                                    .font(.subheadline.weight(.semibold))
                                Text("\(Int(rec.shares)) 股 · \(rec.isEstimate ? "預估" : "入帳") \(rec.note)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("+\(Formatters.twd(rec.actualAmount))")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color(hex: "#0284C7"))
                                .monospacedDigit()
                        }
                    }
                    .onDelete { offsets in
                        holding.dividends.remove(atOffsets: offsets)
                        onUpdate(holding)
                    }
                }
            }
            .navigationTitle("\(holding.ticker) \(holding.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }

    private func kv(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k)
            Spacer()
            Text(v).fontWeight(.semibold).monospacedDigit()
        }
    }
}
