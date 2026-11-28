import SwiftUI

struct CashflowLedgerView: View {
    @Environment(HouseholdStore.self) private var store

    @State private var selectedMonth: Int = 0 // 0 = 全年
    @State private var selectedKindFilter: CashflowKind? = nil
    @State private var statusFilter: Int = 0 // 0 = 全部, 1 = 僅實際, 2 = 僅預估
    @State private var searchText: String = ""

    @State private var editingEntry: CashflowEntry? = nil
    @State private var showAddSheet = false
    @State private var showAssumptionsSheet = false
    @State private var bannerNote: String? = nil

    private var filteredEntries: [CashflowEntry] {
        store.entries
            .filter { entry in
                guard entry.rocYear == store.selectedROCYear else { return false }
                if selectedMonth != 0 && entry.month != selectedMonth { return false }
                if let kind = selectedKindFilter, entry.kind != kind { return false }
                if statusFilter == 1 && entry.isEstimate { return false }
                if statusFilter == 2 && !entry.isEstimate { return false }
                if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    let q = searchText.lowercased()
                    let matchTitle = entry.title.lowercased().contains(q)
                    let matchNote = entry.note.lowercased().contains(q)
                    let matchCat = entry.category.displayName.lowercased().contains(q)
                    if !matchTitle && !matchNote && !matchCat { return false }
                }
                return true
            }
            .sorted { ($0.month, $0.date) > ($1.month, $1.date) }
    }

    private var groupedMonths: [Int] {
        Array(Set(filteredEntries.map(\.month))).sorted(by: >)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Month horizontal selector
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    monthChip(label: "全年", value: 0)
                    ForEach(1...12, id: \.self) { m in
                        monthChip(label: "\(m)月", value: m)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(Color(.systemGroupedBackground))

            // Kind filter + Quick action bar
            HStack(spacing: 8) {
                Menu {
                    Button("全部類型") { selectedKindFilter = nil }
                    ForEach(CashflowKind.allCases) { kind in
                        Button(kind.label) { selectedKindFilter = kind }
                    }
                } label: {
                    Label(selectedKindFilter?.label ?? "全部類型", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(Capsule())
                }

                Menu {
                    Button("全部狀態") { statusFilter = 0 }
                    Button("僅看實際入帳") { statusFilter = 1 }
                    Button("僅看預估項目") { statusFilter = 2 }
                } label: {
                    Label(statusFilter == 0 ? "全部狀態" : (statusFilter == 1 ? "僅實際" : "僅預估"), systemImage: "checkmark.seal")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(statusFilter == 0 ? Color(.secondarySystemGroupedBackground) : Color(hex: "#F59E0B").opacity(0.18))
                        .clipShape(Capsule())
                }

                Button {
                    showAssumptionsSheet = true
                } label: {
                    Label("固定參數", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(Capsule())
                }

                Spacer()

                Button {
                    showAddSheet = true
                } label: {
                    Label("記一筆", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .background(Color(.systemGroupedBackground))

            if let bannerNote {
                Text(bannerNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.systemGroupedBackground))
            }

            List {
                if filteredEntries.isEmpty {
                    ContentUnavailableView(
                        "尚無符合條件的紀錄",
                        systemImage: "tray",
                        description: Text("點擊右上角「記一筆」或透過「固定參數」一鍵產生年度固定收支。")
                    )
                } else {
                    ForEach(groupedMonths, id: \.self) { month in
                        let items = filteredEntries.filter { $0.month == month }
                        let inc = items.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
                        let exp = items.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }

                        Section {
                            ForEach(items) { entry in
                                Button {
                                    editingEntry = entry
                                } label: {
                                    entryRow(entry)
                                }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        store.deleteEntry(id: entry.id)
                                    } label: {
                                        Label("刪除", systemImage: "trash")
                                    }
                                    if entry.isEstimate {
                                        Button {
                                            var confirmed = entry
                                            confirmed.isEstimate = false
                                            store.updateEntry(confirmed)
                                            bannerNote = "已將「\(entry.title)」轉為實際入帳。"
                                        } label: {
                                            Label("轉為實際", systemImage: "checkmark.circle.fill")
                                        }
                                        .tint(Color(hex: "#059669"))
                                    }
                                }
                            }
                        } header: {
                            HStack {
                                Text("民國 \(store.selectedROCYear) 年 \(month) 月")
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Text("收 \(Formatters.compactTWD(inc)) · 支 \(Formatters.compactTWD(exp))")
                                    .font(.caption)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "搜尋項目名稱、分類或備註")
        }
        .sheet(isPresented: $showAddSheet) {
            CashflowEntryEditorSheet(
                rocYear: store.selectedROCYear,
                defaultMonth: selectedMonth == 0 ? Calendar.current.component(.month, from: Date()) : selectedMonth,
                existing: nil
            ) { entry, autoTax in
                store.addEntry(entry, autoAddBonusDeductions: autoTax)
            }
        }
        .sheet(item: $editingEntry) { item in
            CashflowEntryEditorSheet(
                rocYear: item.rocYear,
                defaultMonth: item.month,
                existing: item
            ) { updated, _ in
                store.updateEntry(updated)
            }
        }
        .sheet(isPresented: $showAssumptionsSheet) {
            AnnualAssumptionsSheet(rocYear: store.selectedROCYear) { generatedCount in
                bannerNote = generatedCount > 0
                    ? "已依固定參數自動補齊 \(generatedCount) 筆月度收支項目。"
                    : "固定參數已儲存（本月度固定項目皆已存在）。"
            }
        }
    }

    private func monthChip(label: String, value: Int) -> some View {
        let isSelected = selectedMonth == value
        return Button {
            selectedMonth = value
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .clipShape(Capsule())
        }
    }

    private func entryRow(_ entry: CashflowEntry) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconColor(for: entry).opacity(0.15))
                    .frame(width: 38, height: 38)
                Image(systemName: entry.kind == .expense ? entry.category.systemImage : entry.kind.systemImage)
                    .foregroundStyle(iconColor(for: entry))
                    .font(.system(size: 16, weight: .semibold))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if entry.isEstimate {
                        Text("預估")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: "#B45309"))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color(hex: "#F59E0B").opacity(0.18))
                            .clipShape(Capsule())
                    }
                }
                HStack(spacing: 6) {
                    Text(entry.kind == .expense ? entry.category.displayName : entry.kind.label)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(.tertiarySystemGroupedBackground))
                        .clipShape(Capsule())
                    Text(Formatters.shortDate(entry.date))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !entry.note.isEmpty {
                        Text("· \(entry.note)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

            Text(amountDisplay(for: entry))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(iconColor(for: entry))
        }
        .padding(.vertical, 2)
    }

    private func iconColor(for entry: CashflowEntry) -> Color {
        switch entry.kind {
        case .income: return Color(hex: "#059669")
        case .expense: return Color(hex: entry.category.hexColor)
        case .dividend: return Color(hex: "#0284C7")
        case .investment: return Color(hex: "#7C3AED")
        }
    }

    private func amountDisplay(for entry: CashflowEntry) -> String {
        switch entry.kind {
        case .income, .dividend:
            return "+\(Formatters.twd(entry.amount))"
        case .expense, .investment:
            return "-\(Formatters.twd(entry.amount))"
        }
    }
}

// MARK: - Add / Edit Cashflow Entry Sheet

struct CashflowEntryEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let rocYear: Int
    let existing: CashflowEntry?
    let onSave: (CashflowEntry, Bool) -> Void

    @State private var kind: CashflowKind
    @State private var title: String
    @State private var amountText: String
    @State private var category: ExpenseCategory
    @State private var month: Int
    @State private var date: Date
    @State private var note: String
    @State private var isEstimate: Bool
    @State private var autoBonusDeductions: Bool = false

    init(rocYear: Int, defaultMonth: Int, existing: CashflowEntry?, onSave: @escaping (CashflowEntry, Bool) -> Void) {
        self.rocYear = rocYear
        self.existing = existing
        self.onSave = onSave
        _kind = State(initialValue: existing?.kind ?? .expense)
        _title = State(initialValue: existing?.title ?? "")
        _amountText = State(initialValue: existing.map { String(Int($0.amount.rounded())) } ?? "")
        _category = State(initialValue: existing?.category ?? .living)
        _month = State(initialValue: existing?.month ?? defaultMonth)
        _date = State(initialValue: existing?.date ?? ROCCalendar.date(rocYear: rocYear, month: defaultMonth, day: 15))
        _note = State(initialValue: existing?.note ?? "")
        _isEstimate = State(initialValue: existing?.isEstimate ?? false)
    }

    private var parsedAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)) ?? 0
    }

    private var quickPresets: [(title: String, category: ExpenseCategory, autoBonus: Bool)] {
        switch kind {
        case .expense:
            return [
                ("房貸支出", .mortgage, false),
                ("生活費", .living, false),
                ("學雜費", .education, false),
                ("保險費", .insurance, false),
                ("房屋稅", .tax, false),
                ("地價稅", .tax, false),
                ("過年紅包", .festival, false),
                ("家族旅遊", .travel, false),
                ("機車分期", .other, false)
            ]
        case .income:
            return [
                ("Salary", .other, false),
                ("房租收入", .other, false),
                ("年終獎金", .other, true),
                ("不休假獎金", .other, false)
            ]
        case .dividend:
            return [
                ("00981A現金股利", .other, false),
                ("00830現金股利", .other, false),
                ("00795B配息", .other, false),
                ("台積電現金股利", .other, false)
            ]
        case .investment:
            return [
                ("投資金額", .other, false),
                ("ETF加碼投入", .other, false)
            ]
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("資金類型") {
                    Picker("類型", selection: $kind) {
                        ForEach(CashflowKind.allCases) { k in
                            Text(k.label).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: kind) { _, _ in Haptics.tap() }
                }

                Section("金額") {
                    HStack(spacing: 8) {
                        Text("NT$")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                    }
                    .padding(.vertical, 4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([500.0, 1_000.0, 5_000.0, 10_000.0], id: \.self) { delta in
                                Button("+\(Int(delta).formatted())") {
                                    Haptics.tap()
                                    amountText = String(Int((parsedAmount + delta).rounded()))
                                }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(.tertiarySystemGroupedBackground))
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                Section("常用項目（一鍵帶入）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickPresets, id: \.title) { preset in
                                let active = (title == preset.title)
                                Button {
                                    Haptics.tap()
                                    title = preset.title
                                    if kind == .expense { category = preset.category }
                                    if existing == nil && preset.autoBonus { autoBonusDeductions = true }
                                } label: {
                                    Text(preset.title)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(active ? Color.accentColor : Color(.tertiarySystemGroupedBackground))
                                        .foregroundStyle(active ? .white : .primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    TextField("或自訂名稱（如：房貸、生活費、學雜費）", text: $title)
                }

                if kind == .expense {
                    Section("點選支出分類") {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(ExpenseCategory.allCases) { cat in
                                let selected = (cat == category)
                                Button {
                                    Haptics.tap()
                                    category = cat
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: cat.systemImage)
                                            .font(.system(size: 17, weight: .semibold))
                                        Text(cat.displayName)
                                            .font(.caption.weight(.semibold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(selected ? Color(hex: cat.hexColor).opacity(0.18) : Color(.tertiarySystemGroupedBackground))
                                    .foregroundStyle(selected ? Color(hex: cat.hexColor) : .primary)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(selected ? Color(hex: cat.hexColor) : .clear, lineWidth: 1.8)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("日期與備註") {
                    Picker("歸屬月份", selection: $month) {
                        ForEach(1...12, id: \.self) { m in
                            Text("民國 \(rocYear) 年 \(m) 月").tag(m)
                        }
                    }

                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("備註（例如：上學期金額、去年實繳）", text: $note)
                    Toggle("標記為「預估項目」（尚未實際入帳）", isOn: $isEstimate)
                }

                if existing == nil && kind == .income {
                    Section {
                        Toggle("自動連帶估算預扣稅 5% 與補充保費 2.11%", isOn: $autoBonusDeductions)
                    } footer: {
                        Text("點上方「年終獎金」會自動勾選，系統會一併新增 5% 預扣稅與 2.11% 補充保費兩筆稅費。")
                    }
                }
            }
            .navigationTitle(existing == nil ? "快速記一筆" : "編輯收支紀錄")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        Haptics.success()
                        let entry = CashflowEntry(
                            id: existing?.id ?? UUID(),
                            rocYear: rocYear,
                            month: month,
                            date: date,
                            title: title.trimmingCharacters(in: .whitespaces).isEmpty ? kind.label : title.trimmingCharacters(in: .whitespaces),
                            kind: kind,
                            amount: parsedAmount,
                            category: kind == .expense ? category : .other,
                            note: note.trimmingCharacters(in: .whitespaces),
                            isEstimate: isEstimate
                        )
                        onSave(entry, autoBonusDeductions)
                        dismiss()
                    }
                    .disabled(parsedAmount <= 0)
                }
            }
        }
    }
}

// MARK: - Annual Fixed Assumptions Sheet (對應 116 右側假設參數)

private struct AnnualAssumptionsSheet: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let rocYear: Int
    let onGenerated: (Int) -> Void

    @State private var param: AnnualAssumptions = AnnualAssumptions.defaultFor(rocYear: 115)

    var body: some View {
        NavigationStack {
            Form {
                Section("期初現金與固定收入") {
                    labeledNumber("期初現金餘額", value: $param.openingCashBalance)
                    labeledNumber("每月固定薪資", value: $param.monthlySalary)
                    labeledNumber("2 月起每月調薪", value: $param.salaryRaiseFromFeb)
                    labeledNumber("每月房租收入", value: $param.monthlyRentalIncome)
                }

                Section("每月固定支出") {
                    labeledNumber("房貸月付總額", value: $param.monthlyMortgageTotal)
                    labeledNumber("家庭每月生活費", value: $param.monthlyLivingBudget)
                    TextField("成員 A 名稱", text: $param.memberALabel)
                    labeledNumber("成員 A 生活費", value: $param.memberAllowanceA)
                    TextField("成員 B 名稱", text: $param.memberBLabel)
                    labeledNumber("成員 B 生活費", value: $param.memberAllowanceB)
                }

                Section {
                    Button {
                        store.updateAssumptions(param)
                        let count = store.generateRecurringEntries(for: rocYear)
                        onGenerated(count)
                        dismiss()
                    } label: {
                        Label("儲存參數並一鍵補齊 1–12 月固定收支", systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                } footer: {
                    Text("僅補齊尚未建立的月度固定項目，不會覆蓋或重複建立既有紀錄。")
                }
            }
            .navigationTitle("民國 \(rocYear) 年固定參數")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("僅儲存") {
                        store.updateAssumptions(param)
                        onGenerated(0)
                        dismiss()
                    }
                }
            }
            .onAppear {
                param = store.assumptions(for: rocYear)
            }
        }
    }

    private func labeledNumber(_ label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 120)
        }
    }
}
