import SwiftUI
import Charts

struct OverviewView: View {
    @Environment(HouseholdStore.self) private var store
    let onOpenSettings: () -> Void
    let onJumpToLedger: () -> Void
    let onJumpToLoans: () -> Void

    @State private var showQuickAdd = false

    private var currentAssumptions: AnnualAssumptions {
        store.assumptions(for: store.selectedROCYear)
    }

    private var monthlySummaries: [MonthlyCashflowSummary] {
        FinancialCalculators.monthlySummaries(
            entries: store.entries,
            rocYear: store.selectedROCYear,
            openingCashBalance: currentAssumptions.openingCashBalance
        )
    }

    private var categoryBreakdown: [CategoryExpenseBreakdown] {
        FinancialCalculators.expenseBreakdown(entries: store.entries, rocYear: store.selectedROCYear)
    }

    private var totalIncome: Double { monthlySummaries.reduce(0) { $0 + $1.income } }
    private var totalExpense: Double { monthlySummaries.reduce(0) { $0 + $1.expense } }
    private var totalNet: Double { totalIncome - totalExpense }
    private var totalDividend: Double { monthlySummaries.reduce(0) { $0 + $1.dividend } }
    private var totalInvestment: Double { monthlySummaries.reduce(0) { $0 + $1.investment } }
    private var endingCash: Double { monthlySummaries.last?.cumulativeCashAfterInvestment ?? currentAssumptions.openingCashBalance }

    private var estimateCount: Int {
        store.entries.filter { $0.rocYear == store.selectedROCYear && $0.isEstimate }.count
    }

    private var shortfallLoans: [(MortgageLoan, LoanSummaryMetrics)] {
        store.loans.compactMap { loan in
            let metrics = FinancialCalculators.calculateLoanMetrics(loan: loan)
            return metrics.passbookNetAfterDue < 0 ? (loan, metrics) : nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Hero Annual Financial Summary Card
                    heroSummaryCard

                    // Bank passbook shortfall alert if any mortgage needs funding
                    if !shortfallLoans.isEmpty {
                        shortfallBanner
                    }

                    // 4 Secondary Financial Flow Tiles
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        KPITile(
                            title: "年度總收入",
                            value: Formatters.twd(totalIncome),
                            subtitle: "薪資、房租與獎金",
                            tint: Color(hex: "#059669")
                        )
                        KPITile(
                            title: "年度總支出",
                            value: Formatters.twd(totalExpense),
                            subtitle: "9 大分類合計",
                            tint: Color(hex: "#E11D48")
                        )
                        KPITile(
                            title: "年度現金股利",
                            value: Formatters.twd(totalDividend),
                            subtitle: "獨立追蹤配息入帳",
                            tint: Color(hex: "#0284C7")
                        )
                        KPITile(
                            title: "年度投資投入",
                            value: Formatters.twd(totalInvestment),
                            subtitle: "再投入 ETF／資產",
                            tint: Color(hex: "#7C3AED")
                        )
                    }

                    // 12-Month Cumulative Cashflow Chart
                    DashboardCard(title: "1–12 月累計現金流趨勢（扣投入）", trailingText: "單位：元") {
                        Chart(monthlySummaries) { item in
                            AreaMark(
                                x: .value("月份", "\(item.month)月"),
                                y: .value("累計現金", item.cumulativeCashAfterInvestment)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.accentColor.opacity(0.30), Color.accentColor.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .interpolationMethod(.catmullRom)

                            LineMark(
                                x: .value("月份", "\(item.month)月"),
                                y: .value("累計現金", item.cumulativeCashAfterInvestment)
                            )
                            .foregroundStyle(Color.accentColor)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                            .interpolationMethod(.catmullRom)
                        }
                        .chartYAxis {
                            AxisMarks(position: .leading) { val in
                                AxisGridLine()
                                if let num = val.as(Double.self) {
                                    AxisValueLabel(Formatters.compactTWD(num))
                                }
                            }
                        }
                        .frame(height: 190)
                    }

                    // 9-Category Expense Breakdown Donut Chart
                    DashboardCard(title: "年度支出分類佔比", trailingText: Formatters.twd(totalExpense)) {
                        if categoryBreakdown.isEmpty {
                            ContentUnavailableView("尚無支出紀錄", systemImage: "chart.pie", description: Text("點擊右上角「＋」立即新增第一筆收支"))
                                .frame(height: 150)
                        } else {
                            HStack(spacing: 16) {
                                Chart(categoryBreakdown) { item in
                                    SectorMark(
                                        angle: .value("金額", item.amount),
                                        innerRadius: .ratio(0.60),
                                        angularInset: 1.5
                                    )
                                    .foregroundStyle(Color(hex: item.category.hexColor))
                                    .cornerRadius(4)
                                }
                                .frame(width: 136, height: 136)

                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(categoryBreakdown.prefix(6)) { item in
                                        HStack(spacing: 6) {
                                            Circle()
                                                .fill(Color(hex: item.category.hexColor))
                                                .frame(width: 8, height: 8)
                                            Text(item.category.displayName)
                                                .font(.caption.weight(.medium))
                                                .lineLimit(1)
                                            Spacer()
                                            Text(Formatters.percent(item.percentage))
                                                .font(.caption.weight(.semibold))
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }

                            Divider()

                            VStack(spacing: 8) {
                                ForEach(categoryBreakdown) { item in
                                    HStack {
                                        Label(item.category.displayName, systemImage: item.category.systemImage)
                                            .font(.subheadline)
                                            .foregroundStyle(Color(hex: item.category.hexColor))
                                        Spacer()
                                        Text("\(Formatters.twd(item.amount))  (\(Formatters.percent(item.percentage)))")
                                            .font(.subheadline.weight(.medium))
                                            .monospacedDigit()
                                    }
                                }
                            }
                        }
                    }

                    // Monthly Compact Table
                    DashboardCard(title: "月度摘要一覽", trailingText: "民國 \(store.selectedROCYear) 年") {
                        VStack(spacing: 8) {
                            HStack {
                                Text("月").frame(width: 30, alignment: .leading)
                                Text("收入").frame(maxWidth: .infinity, alignment: .trailing)
                                Text("支出").frame(maxWidth: .infinity, alignment: .trailing)
                                Text("結餘").frame(maxWidth: .infinity, alignment: .trailing)
                                Text("累計現金").frame(maxWidth: .infinity, alignment: .trailing)
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)

                            Divider()

                            ForEach(monthlySummaries) { m in
                                HStack {
                                    Text("\(m.month)月")
                                        .font(.caption.weight(.semibold))
                                        .frame(width: 30, alignment: .leading)
                                    Text(Formatters.compactTWD(m.income))
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(Formatters.compactTWD(m.expense))
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(Formatters.compactTWD(m.netBalance))
                                        .foregroundStyle(m.netBalance >= 0 ? Color(hex: "#059669") : Color(hex: "#E11D48"))
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(Formatters.compactTWD(m.cumulativeCashAfterInvestment))
                                        .fontWeight(.semibold)
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                }
                                .font(.caption)
                                .monospacedDigit()
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("家庭財務總覽")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(store.availableROCYears, id: \.self) { yr in
                            Button {
                                store.selectedROCYear = yr
                                store.save()
                            } label: {
                                if yr == store.selectedROCYear {
                                    Label("民國 \(yr) 年", systemImage: "checkmark")
                                } else {
                                    Text("民國 \(yr) 年")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("民國 \(store.selectedROCYear) 年")
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(Capsule())
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            showQuickAdd = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .accessibilityLabel("快速記一筆")

                        Button(action: onOpenSettings) {
                            Image(systemName: "gearshape.fill")
                        }
                        .accessibilityLabel("設定與資料備份")
                    }
                }
            }
            .sheet(isPresented: $showQuickAdd) {
                CashflowEntryEditorSheet(
                    rocYear: store.selectedROCYear,
                    defaultMonth: Calendar.current.component(.month, from: Date()),
                    existing: nil
                ) { entry, autoTax in
                    store.addEntry(entry, autoAddBonusDeductions: autoTax)
                }
            }
        }
    }

    private var heroSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("民國 \(store.selectedROCYear) 年度收支淨結餘")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        if estimateCount > 0 {
                            Text("含 \(estimateCount) 筆預估")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(.white.opacity(0.22))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }
                    Text(Formatters.signedTWD(totalNet))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    showQuickAdd = true
                } label: {
                    Label("記一筆", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: "#312E81"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.white)
                        .clipShape(Capsule())
                }
            }

            Divider().overlay(.white.opacity(0.24))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("期末累計現金（扣投入）")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.78))
                    Text(Formatters.twd(endingCash))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                Spacer()
                Button(action: onJumpToLedger) {
                    HStack(spacing: 4) {
                        Text("前往明細帳本")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
                }
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color(hex: "#4338CA"), Color(hex: "#6366F1")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Color(hex: "#4338CA").opacity(0.25), radius: 12, x: 0, y: 6)
    }

    private var shortfallBanner: some View {
        Button(action: onJumpToLoans) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color(hex: "#D97706"))
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text("房貸扣款存摺餘額提醒")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(hex: "#B45309"))
                    ForEach(shortfallLoans, id: \.0.id) { loan, metrics in
                        Text("• \(loan.name)：本期應繳 \(Formatters.twd(metrics.currentMonthlyPayment))，存摺尚缺 \(Formatters.twd(abs(metrics.passbookNetAfterDue)))")
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color(hex: "#F59E0B").opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
