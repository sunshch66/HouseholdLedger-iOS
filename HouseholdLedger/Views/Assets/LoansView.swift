import SwiftUI

struct LoansView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var showAddLoan = false
    @State private var editingLoan: MortgageLoan? = nil
    @State private var scheduleLoan: MortgageLoan? = nil

    private var loanSummaries: [(MortgageLoan, LoanSummaryMetrics)] {
        store.loans.map { ($0, FinancialCalculators.calculateLoanMetrics(loan: $0)) }
    }

    private var totalMonthlyDue: Double {
        loanSummaries.reduce(0) { $0 + $1.1.currentMonthlyPayment }
    }

    private var totalRemainingPrincipal: Double {
        loanSummaries.reduce(0) { $0 + $1.1.currentRemainingBalance }
    }

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    KPITile(
                        title: "本期房貸總月付",
                        value: Formatters.twd(totalMonthlyDue),
                        subtitle: "共 \(store.loans.count) 筆貸款合計",
                        tint: Color(hex: "#6366F1")
                    )
                    KPITile(
                        title: "剩餘本金總額",
                        value: Formatters.compactTWD(totalRemainingPrincipal),
                        subtitle: Formatters.twd(totalRemainingPrincipal),
                        tint: .primary
                    )
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if store.loans.isEmpty {
                ContentUnavailableView("尚無貸款資料", systemImage: "house", description: Text("點擊下方按鈕新增房貸或增貸明細。"))
            } else {
                ForEach(loanSummaries, id: \.0.id) { loan, metrics in
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(loan.name)
                                        .font(.headline)
                                    Text("\(loan.bankName) · 第 \(metrics.currentPeriod)/\(loan.totalMonths) 期 · 利率 \(Formatters.percent(metrics.currentRate, digits: 2))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("編輯") {
                                    editingLoan = loan
                                }
                                .font(.caption.weight(.semibold))
                            }

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("本期應繳").font(.caption2).foregroundStyle(.secondary)
                                    Text(Formatters.twd(metrics.currentMonthlyPayment)).font(.subheadline.weight(.bold)).monospacedDigit()
                                }
                                Spacer()
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("本金 / 利息").font(.caption2).foregroundStyle(.secondary)
                                    Text("\(Formatters.compactTWD(metrics.currentPrincipalPaid)) / \(Formatters.compactTWD(metrics.currentInterestPaid))").font(.caption.weight(.semibold)).monospacedDigit()
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("本金餘額").font(.caption2).foregroundStyle(.secondary)
                                    Text(Formatters.compactTWD(metrics.currentRemainingBalance)).font(.subheadline.weight(.bold)).monospacedDigit()
                                }
                            }

                            // Passbook status bar (存摺餘額 vs 本期應繳)
                            HStack {
                                Label(
                                    metrics.passbookNetAfterDue >= 0
                                        ? "存摺餘額充足（扣款後剩 \(Formatters.twd(metrics.passbookNetAfterDue))）"
                                        : "存摺不足（尚需匯入 \(Formatters.twd(abs(metrics.passbookNetAfterDue)))）",
                                    systemImage: metrics.passbookNetAfterDue >= 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(metrics.passbookNetAfterDue >= 0 ? Color(hex: "#059669") : Color(hex: "#E11D48"))
                                Spacer()
                            }
                            .padding(8)
                            .background((metrics.passbookNetAfterDue >= 0 ? Color(hex: "#059669") : Color(hex: "#E11D48")).opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            HStack {
                                Button {
                                    scheduleLoan = loan
                                } label: {
                                    Label("檢視完整攤還表與提前還本", systemImage: "calendar.badge.clock")
                                        .font(.caption.weight(.semibold))
                                }
                                Spacer()
                                Text("年度利息 \(Formatters.compactTWD(metrics.annualInterestForTax))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.deleteLoan(id: loan.id)
                        } label: {
                            Label("刪除", systemImage: "trash")
                        }
                    }
                }
            }

            Section {
                if totalMonthlyDue > 0 {
                    Button {
                        var param = store.assumptions(for: store.selectedROCYear)
                        param.monthlyMortgageTotal = totalMonthlyDue
                        store.updateAssumptions(param)
                    } label: {
                        Label("同步房貸月付總額（\(Formatters.twd(totalMonthlyDue))）至民國 \(store.selectedROCYear) 年固定參數", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                Button {
                    showAddLoan = true
                } label: {
                    Label("新增房貸／增貸項目", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .listStyle(.insetGrouped)
        .sheet(isPresented: $showAddLoan) {
            LoanEditorSheet(existing: nil) { store.upsertLoan($0) }
        }
        .sheet(item: $editingLoan) { loan in
            LoanEditorSheet(existing: loan) { store.upsertLoan($0) }
        }
        .sheet(item: $scheduleLoan) { loan in
            LoanScheduleSheet(loan: loan) { updated in
                store.upsertLoan(updated)
            }
        }
    }
}

private struct LoanEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let existing: MortgageLoan?
    let onSave: (MortgageLoan) -> Void

    @State private var name: String
    @State private var bankName: String
    @State private var principal: Double
    @State private var rate1Pct: Double
    @State private var rate2Pct: Double
    @State private var rate3Pct: Double
    @State private var totalMonths: Int
    @State private var graceMonths: Int
    @State private var startDate: Date
    @State private var passbookBalance: Double
    @State private var pendingTransfer: Double
    @State private var note: String

    init(existing: MortgageLoan?, onSave: @escaping (MortgageLoan) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "自住房屋貸款")
        _bankName = State(initialValue: existing?.bankName ?? "")
        _principal = State(initialValue: existing?.principal ?? 10_000_000)
        _rate1Pct = State(initialValue: (existing?.year1Rate ?? 0.0218) * 100)
        _rate2Pct = State(initialValue: (existing?.year2Rate ?? 0.0218) * 100)
        _rate3Pct = State(initialValue: (existing?.year3PlusRate ?? 0.0235) * 100)
        _totalMonths = State(initialValue: existing?.totalMonths ?? 360)
        _graceMonths = State(initialValue: existing?.graceMonths ?? 0)
        _startDate = State(initialValue: existing?.startDate ?? Date())
        _passbookBalance = State(initialValue: existing?.passbookBalance ?? 0)
        _pendingTransfer = State(initialValue: existing?.pendingTransfer ?? 0)
        _note = State(initialValue: existing?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("貸款基本資料") {
                    TextField("貸款名稱（例如：三信增貸）", text: $name)
                    TextField("銀行名稱", text: $bankName)
                    numRow("貸款總額 (NT$)", value: $principal)
                    Stepper("總期數：\(totalMonths) 期（\(totalMonths / 12) 年）", value: $totalMonths, in: 12...480, step: 12)
                    Stepper("寬限期：\(graceMonths) 個月", value: $graceMonths, in: 0...60, step: 6)
                    DatePicker("起始還款日", selection: $startDate, displayedComponents: .date)
                }

                Section("分段年利率 (%)") {
                    numRow("第一年利率 (%)", value: $rate1Pct)
                    numRow("第二年利率 (%)", value: $rate2Pct)
                    numRow("第三年起利率 (%)", value: $rate3Pct)
                }

                Section("扣款存摺監控") {
                    numRow("目前存摺餘額", value: $passbookBalance)
                    numRow("待匯入／週轉金", value: $pendingTransfer)
                    TextField("備註", text: $note)
                }
            }
            .navigationTitle(existing == nil ? "新增貸款" : "編輯貸款")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let loan = MortgageLoan(
                            id: existing?.id ?? UUID(),
                            name: name.isEmpty ? "房屋貸款" : name,
                            bankName: bankName,
                            principal: principal,
                            year1Rate: rate1Pct / 100.0,
                            year2Rate: rate2Pct / 100.0,
                            year3PlusRate: rate3Pct / 100.0,
                            totalMonths: totalMonths,
                            graceMonths: graceMonths,
                            startDate: startDate,
                            passbookBalance: passbookBalance,
                            pendingTransfer: pendingTransfer,
                            extraPrepayments: existing?.extraPrepayments ?? [],
                            rateHistory: existing?.rateHistory ?? [],
                            note: note
                        )
                        onSave(loan)
                        dismiss()
                    }
                    .disabled(principal <= 0)
                }
            }
        }
    }

    private func numRow(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 120)
        }
    }
}

private struct LoanScheduleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var loan: MortgageLoan
    let onUpdate: (MortgageLoan) -> Void

    @State private var prepayPeriod: Int = 12
    @State private var prepayAmount: Double = 200_000
    @State private var prepayNote: String = "提前還本"

    private var metrics: LoanSummaryMetrics {
        FinancialCalculators.calculateLoanMetrics(loan: loan)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("貸款總覽試算") {
                    metricRow("總還款金額", Formatters.twd(metrics.totalRepayment))
                    metricRow("總支付利息", Formatters.twd(metrics.totalInterest))
                    metricRow("每期平均利息", Formatters.twd(metrics.averageMonthlyInterest))
                    metricRow("最後還款日", Formatters.shortDate(metrics.lastPaymentDate))
                }

                if !loan.rateHistory.isEmpty {
                    Section("歷史分段利率歷程") {
                        ForEach(loan.rateHistory.sorted { $0.fromPeriod < $1.fromPeriod }) { step in
                            HStack {
                                Text("第 \(step.fromPeriod) 期起")
                                Spacer()
                                Text(Formatters.percent(step.annualRate, digits: 2))
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                            }
                            .font(.caption)
                        }
                    }
                }

                Section("新增提前多還本金（即時重算省息）") {
                    Stepper("第 \(prepayPeriod) 期多還", value: $prepayPeriod, in: 1...max(1, loan.totalMonths))
                    HStack {
                        Text("多還本金 (NT$)")
                        Spacer()
                        TextField("金額", value: $prepayAmount, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 120)
                    }
                    TextField("備註", text: $prepayNote)
                    Button("加入此筆提前還本") {
                        guard prepayAmount > 0 else { return }
                        loan.extraPrepayments.append(LoanExtraPrepayment(periodNumber: prepayPeriod, amount: prepayAmount, note: prepayNote))
                        onUpdate(loan)
                    }

                    ForEach(loan.extraPrepayments) { item in
                        HStack {
                            Text("第 \(item.periodNumber) 期 · \(item.note)")
                            Spacer()
                            Text(Formatters.twd(item.amount)).monospacedDigit()
                        }
                        .font(.caption)
                    }
                    .onDelete { idxSet in
                        loan.extraPrepayments.remove(atOffsets: idxSet)
                        onUpdate(loan)
                    }
                }

                Section("分期攤還明細（顯示前 60 期）") {
                    ForEach(metrics.schedule.prefix(60)) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("第 \(row.period) 期 (\(Formatters.shortDate(row.paymentDate)))")
                                    .font(.caption.weight(.bold))
                                Spacer()
                                Text("月付 \(Formatters.twd(row.totalPayment))")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                            }
                            HStack {
                                Text("本金 \(Formatters.compactTWD(row.principalPaid)) · 利息 \(Formatters.compactTWD(row.interestPaid))")
                                if row.extraPrincipal > 0 {
                                    Text("· 多還 \(Formatters.compactTWD(row.extraPrincipal))")
                                        .foregroundStyle(Color(hex: "#059669"))
                                }
                                Spacer()
                                Text("餘 \(Formatters.compactTWD(row.remainingBalance))")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle(loan.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func metricRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
    }
}
