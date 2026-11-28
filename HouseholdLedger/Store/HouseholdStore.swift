import Foundation
import Observation
import SwiftUI

enum AppThemePreference: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟隨系統"
        case .light: return "淺色模式"
        case .dark: return "深色模式"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct HouseholdSnapshot: Codable {
    var version: Int = 1
    var exportedAt: Date = Date()
    var selectedROCYear: Int
    var entries: [CashflowEntry]
    var assumptions: [AnnualAssumptions]
    var allowances: [MonthlyAllowance]
    var loans: [MortgageLoan]
    var etfs: [ETFHolding]
    var specialLists: [SpecialList]
    var taxEstimate: TaxEstimateInput
    var bonusHistory: [YearEndBonusRecord]
    var retirementPlan: RetirementPlanInput
    var childExpenses: [ChildExpenseRecord] = []

    enum CodingKeys: String, CodingKey {
        case version, exportedAt, selectedROCYear, entries, assumptions, allowances, loans, etfs, specialLists, taxEstimate, bonusHistory, retirementPlan, childExpenses
    }

    init(
        version: Int = 1,
        exportedAt: Date = Date(),
        selectedROCYear: Int,
        entries: [CashflowEntry],
        assumptions: [AnnualAssumptions],
        allowances: [MonthlyAllowance],
        loans: [MortgageLoan],
        etfs: [ETFHolding],
        specialLists: [SpecialList],
        taxEstimate: TaxEstimateInput,
        bonusHistory: [YearEndBonusRecord],
        retirementPlan: RetirementPlanInput,
        childExpenses: [ChildExpenseRecord] = []
    ) {
        self.version = version
        self.exportedAt = exportedAt
        self.selectedROCYear = selectedROCYear
        self.entries = entries
        self.assumptions = assumptions
        self.allowances = allowances
        self.loans = loans
        self.etfs = etfs
        self.specialLists = specialLists
        self.taxEstimate = taxEstimate
        self.bonusHistory = bonusHistory
        self.retirementPlan = retirementPlan
        self.childExpenses = childExpenses
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        selectedROCYear = try c.decode(Int.self, forKey: .selectedROCYear)
        entries = try c.decodeIfPresent([CashflowEntry].self, forKey: .entries) ?? []
        assumptions = try c.decodeIfPresent([AnnualAssumptions].self, forKey: .assumptions) ?? []
        allowances = try c.decodeIfPresent([MonthlyAllowance].self, forKey: .allowances) ?? []
        loans = try c.decodeIfPresent([MortgageLoan].self, forKey: .loans) ?? []
        etfs = try c.decodeIfPresent([ETFHolding].self, forKey: .etfs) ?? []
        specialLists = try c.decodeIfPresent([SpecialList].self, forKey: .specialLists) ?? []
        taxEstimate = try c.decode(TaxEstimateInput.self, forKey: .taxEstimate)
        bonusHistory = try c.decodeIfPresent([YearEndBonusRecord].self, forKey: .bonusHistory) ?? []
        retirementPlan = try c.decode(RetirementPlanInput.self, forKey: .retirementPlan)
        childExpenses = try c.decodeIfPresent([ChildExpenseRecord].self, forKey: .childExpenses) ?? []
    }
}

@Observable
final class HouseholdStore {
    var selectedROCYear: Int
    var entries: [CashflowEntry]
    var assumptions: [AnnualAssumptions]
    var allowances: [MonthlyAllowance]
    var loans: [MortgageLoan]
    var etfs: [ETFHolding]
    var specialLists: [SpecialList]
    var taxEstimate: TaxEstimateInput
    var bonusHistory: [YearEndBonusRecord]
    var retirementPlan: RetirementPlanInput
    var childExpenses: [ChildExpenseRecord]
    let familySync = CloudKitFamilySyncService()

    var userRole: AppUserRole {
        didSet {
            UserDefaults.standard.set(userRole.rawValue, forKey: Self.roleDefaultsKey)
            Task { await familySync.registerRealtimeSubscription(actingAs: userRole) }
        }
    }

    var themePreference: AppThemePreference {
        didSet {
            UserDefaults.standard.set(themePreference.rawValue, forKey: Self.themeDefaultsKey)
        }
    }

    private static let fileName = "household_ledger_v1.json"
    private static let themeDefaultsKey = "household_ledger_theme_pref"
    private static let roleDefaultsKey = "household_ledger_user_role"
    private let saveQueue = DispatchQueue(label: "com.householdledger.saveQueue", qos: .utility)

    @ObservationIgnored private var loanMetricsCache: [UUID: LoanSummaryMetrics] = [:]
    @ObservationIgnored private var summaryCache: [Int: [MonthlyCashflowSummary]] = [:]
    @ObservationIgnored private var breakdownCache: [Int: [CategoryExpenseBreakdown]] = [:]

    private static var storageURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent(fileName)
    }

    static var jsonDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static var jsonEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    init() {
        let savedTheme = UserDefaults.standard.string(forKey: Self.themeDefaultsKey)
        self.themePreference = AppThemePreference(rawValue: savedTheme ?? "") ?? .system

        let savedRole = UserDefaults.standard.string(forKey: Self.roleDefaultsKey)
        self.userRole = AppUserRole(rawValue: savedRole ?? "") ?? .parent

        let initial: HouseholdSnapshot
        if let data = try? Data(contentsOf: Self.storageURL),
           let decoded = try? Self.jsonDecoder.decode(HouseholdSnapshot.self, from: data) {
            initial = decoded
        } else if let seed = Self.loadBundledSeedSnapshot() {
            initial = seed
        } else {
            initial = SampleDataFactory.makeSampleSnapshot()
        }

        self.selectedROCYear = initial.selectedROCYear
        self.entries = initial.entries
        self.assumptions = initial.assumptions
        self.allowances = initial.allowances
        self.loans = initial.loans
        self.etfs = initial.etfs
        self.specialLists = initial.specialLists
        self.taxEstimate = initial.taxEstimate
        self.bonusHistory = initial.bonusHistory
        self.retirementPlan = initial.retirementPlan
        self.childExpenses = initial.childExpenses
    }

    // MARK: - Persistence

    func makeSnapshot() -> HouseholdSnapshot {
        HouseholdSnapshot(
            version: 1,
            exportedAt: Date(),
            selectedROCYear: selectedROCYear,
            entries: entries,
            assumptions: assumptions,
            allowances: allowances,
            loans: loans,
            etfs: etfs,
            specialLists: specialLists,
            taxEstimate: taxEstimate,
            bonusHistory: bonusHistory,
            retirementPlan: retirementPlan,
            childExpenses: childExpenses
        )
    }

    func invalidateCaches() {
        loanMetricsCache.removeAll()
        summaryCache.removeAll()
        breakdownCache.removeAll()
    }

    func cachedMonthlySummaries(for rocYear: Int) -> [MonthlyCashflowSummary] {
        if let hit = summaryCache[rocYear] { return hit }
        let computed = FinancialCalculators.monthlySummaries(
            entries: entries,
            rocYear: rocYear,
            openingCashBalance: assumptions(for: rocYear).openingCashBalance
        )
        summaryCache[rocYear] = computed
        return computed
    }

    func cachedExpenseBreakdown(for rocYear: Int) -> [CategoryExpenseBreakdown] {
        if let hit = breakdownCache[rocYear] { return hit }
        let computed = FinancialCalculators.expenseBreakdown(entries: entries, rocYear: rocYear)
        breakdownCache[rocYear] = computed
        return computed
    }

    func cachedLoanMetrics(for loan: MortgageLoan) -> LoanSummaryMetrics {
        if let hit = loanMetricsCache[loan.id] { return hit }
        let computed = FinancialCalculators.calculateLoanMetrics(loan: loan)
        loanMetricsCache[loan.id] = computed
        return computed
    }

    func save() {
        invalidateCaches()
        let snapshot = makeSnapshot()
        let targetURL = Self.storageURL
        saveQueue.async {
            do {
                let data = try Self.jsonEncoder.encode(snapshot)
                try data.write(to: targetURL, options: [.atomic])
            } catch {
                print("Failed to save household ledger: \(error)")
            }
        }
    }

    func exportJSONData() throws -> Data {
        try Self.jsonEncoder.encode(makeSnapshot())
    }

    func importJSONData(_ data: Data, replaceExisting: Bool) throws -> Int {
        let incoming = try Self.jsonDecoder.decode(HouseholdSnapshot.self, from: data)
        if replaceExisting {
            self.selectedROCYear = incoming.selectedROCYear
            self.entries = incoming.entries
            self.assumptions = incoming.assumptions
            self.allowances = incoming.allowances
            self.loans = incoming.loans
            self.etfs = incoming.etfs
            self.specialLists = incoming.specialLists
            self.taxEstimate = incoming.taxEstimate
            self.bonusHistory = incoming.bonusHistory
            self.retirementPlan = incoming.retirementPlan
            self.childExpenses = incoming.childExpenses
            save()
            return incoming.entries.count
        } else {
            let existingIDs = Set(entries.map(\.id))
            let newEntries = incoming.entries.filter { !existingIDs.contains($0.id) }
            entries.append(contentsOf: newEntries)

            let existingAssumpYears = Set(assumptions.map(\.rocYear))
            assumptions.append(contentsOf: incoming.assumptions.filter { !existingAssumpYears.contains($0.rocYear) })

            let existingAllowIDs = Set(allowances.map(\.id))
            allowances.append(contentsOf: incoming.allowances.filter { !existingAllowIDs.contains($0.id) })

            let existingLoanIDs = Set(loans.map(\.id))
            loans.append(contentsOf: incoming.loans.filter { !existingLoanIDs.contains($0.id) })

            let existingETFIDs = Set(etfs.map(\.id))
            etfs.append(contentsOf: incoming.etfs.filter { !existingETFIDs.contains($0.id) })

            let existingListIDs = Set(specialLists.map(\.id))
            specialLists.append(contentsOf: incoming.specialLists.filter { !existingListIDs.contains($0.id) })

            let existingBonusIDs = Set(bonusHistory.map(\.id))
            bonusHistory.append(contentsOf: incoming.bonusHistory.filter { !existingBonusIDs.contains($0.id) })

            let existingChildIDs = Set(childExpenses.map(\.id))
            childExpenses.append(contentsOf: incoming.childExpenses.filter { !existingChildIDs.contains($0.id) })

            save()
            return newEntries.count
        }
    }

    static func loadBundledSeedSnapshot() -> HouseholdSnapshot? {
        guard let url = Bundle.main.url(forResource: "InitialSeedData", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? Self.jsonDecoder.decode(HouseholdSnapshot.self, from: data) else {
            return nil
        }
        return decoded
    }

    func reloadInitialSeedData() {
        if let seed = Self.loadBundledSeedSnapshot() {
            applySnapshot(seed)
        } else {
            loadSampleData()
        }
    }

    func loadSampleData() {
        let sample = SampleDataFactory.makeSampleSnapshot()
        applySnapshot(sample)
    }

    func resetToEmpty() {
        let empty = SampleDataFactory.makeEmptySnapshot()
        applySnapshot(empty)
    }

    private func applySnapshot(_ snap: HouseholdSnapshot) {
        self.selectedROCYear = snap.selectedROCYear
        self.entries = snap.entries
        self.assumptions = snap.assumptions
        self.allowances = snap.allowances
        self.loans = snap.loans
        self.etfs = snap.etfs
        self.specialLists = snap.specialLists
        self.taxEstimate = snap.taxEstimate
        self.bonusHistory = snap.bonusHistory
        self.retirementPlan = snap.retirementPlan
        self.childExpenses = snap.childExpenses
        save()
    }

    // MARK: - Family Child Allowance & Live Ledger Linkage (兒子／女兒即時連動)

    func displayName(for role: AppUserRole) -> String {
        let param = assumptions.first(where: { $0.rocYear == 116 }) ?? assumptions(for: selectedROCYear)
        switch role {
        case .parent:
            return "爸爸"
        case .son:
            let cleaned = param.memberALabel.replacingOccurrences(of: "生活費", with: "").trimmingCharacters(in: .whitespaces)
            return cleaned.isEmpty ? "兒子" : cleaned
        case .daughter:
            let cleaned = param.memberBLabel.replacingOccurrences(of: "生活費", with: "").trimmingCharacters(in: .whitespaces)
            return cleaned.isEmpty ? "女兒" : cleaned
        }
    }

    private func monthlyLivingEntryTitle(for childRole: AppUserRole, rocYear: Int) -> String {
        let param = assumptions(for: rocYear)
        switch childRole {
        case .son: return param.memberALabel.isEmpty ? "兒子生活費" : param.memberALabel
        case .daughter: return param.memberBLabel.isEmpty ? "女兒生活費" : param.memberBLabel
        case .parent: return "家庭生活費"
        }
    }

    func upsertChildExpense(_ record: ChildExpenseRecord) {
        var updated = record
        updated.updatedAt = Date()
        if let idx = childExpenses.firstIndex(where: { $0.id == updated.id }) {
            childExpenses[idx] = updated
        } else {
            childExpenses.insert(updated, at: 0)
        }
        syncChildExpensesToMonthlyLedger(childRole: updated.ownerRole, rocYear: updated.rocYear, month: updated.month)
        save()

        let role = userRole
        Task {
            await familySync.syncRecord(updated, actingAs: role)
        }
    }

    func deleteChildExpense(id: UUID) {
        guard let existing = childExpenses.first(where: { $0.id == id }) else { return }
        childExpenses.removeAll { $0.id == id }
        syncChildExpensesToMonthlyLedger(childRole: existing.ownerRole, rocYear: existing.rocYear, month: existing.month)
        save()

        let role = userRole
        Task {
            await familySync.deleteRecordFromCloud(id: existing.id, ownerRole: existing.ownerRole, actingAs: role)
        }
    }

    /// 將指定子女該月「爸爸付」的即時總額自動連動到主帳本的「XX生活費」
    func syncChildExpensesToMonthlyLedger(childRole: AppUserRole, rocYear: Int, month: Int) {
        guard childRole.isChild else { return }
        let parentPaidItems = childExpenses.filter {
            $0.ownerRole == childRole && $0.payer == .parentPaid && $0.rocYear == rocYear && $0.month == month
        }
        guard !parentPaidItems.isEmpty else { return }

        let liveTotal = parentPaidItems.reduce(0) { $0 + $1.amount }.rounded()
        let title = monthlyLivingEntryTitle(for: childRole, rocYear: rocYear)
        let allSettled = parentPaidItems.allSatisfy(\.isSettled)
        let noteText = "即時連動：共 \(parentPaidItems.count) 筆（\(allSettled ? "已匯款結清" : "待月底匯款")）"

        if let idx = entries.firstIndex(where: {
            $0.rocYear == rocYear && $0.month == month && $0.kind == .expense && $0.title == title
        }) {
            entries[idx].amount = liveTotal
            entries[idx].note = noteText
            entries[idx].isEstimate = !allSettled
        } else {
            entries.insert(CashflowEntry(
                rocYear: rocYear,
                month: month,
                date: ROCCalendar.date(rocYear: rocYear, month: month, day: 28),
                title: title,
                kind: .expense,
                amount: liveTotal,
                category: .living,
                note: noteText,
                isEstimate: !allSettled
            ), at: 0)
        }
    }

    /// 月底一鍵結算匯款：標記該子女當月所有「爸爸付」明細為已匯款並確認正式入帳
    func settleChildMonth(childRole: AppUserRole, rocYear: Int, month: Int) {
        var settledBatch: [ChildExpenseRecord] = []
        for idx in childExpenses.indices {
            if childExpenses[idx].ownerRole == childRole
                && childExpenses[idx].payer == .parentPaid
                && childExpenses[idx].rocYear == rocYear
                && childExpenses[idx].month == month
                && !childExpenses[idx].isSettled {
                childExpenses[idx].isSettled = true
                childExpenses[idx].updatedAt = Date()
                settledBatch.append(childExpenses[idx])
            }
        }
        syncChildExpensesToMonthlyLedger(childRole: childRole, rocYear: rocYear, month: month)
        save()

        let role = userRole
        Task {
            for item in settledBatch {
                await familySync.syncRecord(item, actingAs: role)
            }
        }
    }

    /// 從 Apple CloudKit 拉取最新共享明細並自動連動更新各月生活費
    @MainActor
    func refreshFamilyCloudSync() async {
        let fetched = await familySync.fetchParentPaidRecords(actingAs: userRole)
        guard !fetched.isEmpty else { return }

        var affectedBuckets = Set<String>()
        for remote in fetched {
            if let idx = childExpenses.firstIndex(where: { $0.id == remote.id }) {
                if remote.updatedAt >= childExpenses[idx].updatedAt {
                    childExpenses[idx] = remote
                }
            } else {
                childExpenses.insert(remote, at: 0)
            }
            affectedBuckets.insert("\(remote.ownerRole.rawValue)|\(remote.rocYear)|\(remote.month)")
        }

        for key in affectedBuckets {
            let parts = key.split(separator: "|")
            if parts.count == 3,
               let role = AppUserRole(rawValue: String(parts[0])),
               let yr = Int(parts[1]),
               let mo = Int(parts[2]) {
                syncChildExpensesToMonthlyLedger(childRole: role, rocYear: yr, month: mo)
            }
        }
        save()
    }

    // MARK: - Year & Assumptions Helpers

    var availableROCYears: [Int] {
        var years = Set<Int>([selectedROCYear, ROCCalendar.rocYear(), ROCCalendar.rocYear() + 1])
        entries.forEach { years.insert($0.rocYear) }
        assumptions.forEach { years.insert($0.rocYear) }
        return years.sorted()
    }

    func assumptions(for rocYear: Int) -> AnnualAssumptions {
        if let found = assumptions.first(where: { $0.rocYear == rocYear }) {
            return found
        }
        return AnnualAssumptions.defaultFor(rocYear: rocYear)
    }

    func updateAssumptions(_ updated: AnnualAssumptions) {
        if let idx = assumptions.firstIndex(where: { $0.rocYear == updated.rocYear }) {
            assumptions[idx] = updated
        } else {
            assumptions.append(updated)
        }
        save()
    }

    /// 依年度假設參數，一鍵產生 1-12 月固定收支（薪資、房租、房貸、生活費）
    func generateRecurringEntries(for rocYear: Int) -> Int {
        let param = assumptions(for: rocYear)
        var added = 0
        for month in 1...12 {
            let sal = month == 1 ? param.monthlySalary : param.monthlySalary + param.salaryRaiseFromFeb
            let candidates: [(String, CashflowKind, Double, ExpenseCategory, Int)] = [
                ("每月薪資", .income, sal, .other, 5),
                ("房租收入", .income, param.monthlyRentalIncome, .other, 15),
                ("房貸支出", .expense, param.monthlyMortgageTotal, .mortgage, 10),
                ("家庭生活費", .expense, param.monthlyLivingBudget, .living, 28),
                (param.memberALabel, .expense, param.memberAllowanceA, .living, 28),
                (param.memberBLabel, .expense, param.memberAllowanceB, .living, 28)
            ]

            for item in candidates where item.2 > 0 {
                let exists = entries.contains {
                    $0.rocYear == rocYear && $0.month == month && $0.title == item.0 && $0.kind == item.1
                }
                if !exists {
                    entries.append(CashflowEntry(
                        rocYear: rocYear,
                        month: month,
                        date: ROCCalendar.date(rocYear: rocYear, month: month, day: item.4),
                        title: item.0,
                        kind: item.1,
                        amount: item.2,
                        category: item.3,
                        note: "由年度固定參數自動產生",
                        isEstimate: true
                    ))
                    added += 1
                }
            }
        }
        save()
        return added
    }

    // MARK: - Cashflow CRUD

    func addEntry(_ entry: CashflowEntry, autoAddBonusDeductions: Bool = false) {
        entries.insert(entry, at: 0)
        if autoAddBonusDeductions && entry.kind == .income && entry.amount > 0 {
            let tax5 = (entry.amount * 0.05).rounded()
            let health211 = (entry.amount * 0.0211).rounded()
            entries.insert(CashflowEntry(
                rocYear: entry.rocYear,
                month: entry.month,
                date: entry.date,
                title: "\(entry.title)預扣稅金 (5%)",
                kind: .expense,
                amount: tax5,
                category: .tax,
                note: "自動估算 5%"
            ), at: 1)
            entries.insert(CashflowEntry(
                rocYear: entry.rocYear,
                month: entry.month,
                date: entry.date,
                title: "\(entry.title)補充保費 (2.11%)",
                kind: .expense,
                amount: health211,
                category: .tax,
                note: "自動估算二代健保 2.11%"
            ), at: 2)
        }
        save()
    }

    func updateEntry(_ entry: CashflowEntry) {
        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[idx] = entry
            save()
        }
    }

    func deleteEntry(id: UUID) {
        entries.removeAll { $0.id == id }
        save()
    }

    // MARK: - Monthly Allowance CRUD & Sync

    func allowances(for rocYear: Int) -> [MonthlyAllowance] {
        (1...12).map { m in
            if let existing = allowances.first(where: { $0.rocYear == rocYear && $0.month == m }) {
                return existing
            }
            return MonthlyAllowance(rocYear: rocYear, month: m, cashAmount: 0, cardAmount: 0)
        }
    }

    func updateAllowance(_ item: MonthlyAllowance) {
        if let idx = allowances.firstIndex(where: { $0.rocYear == item.rocYear && $0.month == item.month }) {
            allowances[idx] = item
        } else {
            allowances.append(item)
        }
        save()
    }

    func syncAllowanceToLedger(_ item: MonthlyAllowance) {
        guard item.total > 0 else { return }
        let title = "每月零花彙整"
        if let idx = entries.firstIndex(where: {
            $0.rocYear == item.rocYear && $0.month == item.month && $0.title == title
        }) {
            entries[idx].amount = item.total
            entries[idx].note = "現金 \(Int(item.cashAmount)) + 刷卡 \(Int(item.cardAmount))"
        } else {
            entries.insert(CashflowEntry(
                rocYear: item.rocYear,
                month: item.month,
                date: ROCCalendar.date(rocYear: item.rocYear, month: item.month, day: 28),
                title: title,
                kind: .expense,
                amount: item.total,
                category: .living,
                note: "現金 \(Int(item.cashAmount)) + 刷卡 \(Int(item.cardAmount))"
            ), at: 0)
        }
        save()
    }

    // MARK: - Loans & ETFs CRUD

    func upsertLoan(_ loan: MortgageLoan) {
        if let idx = loans.firstIndex(where: { $0.id == loan.id }) {
            loans[idx] = loan
        } else {
            loans.append(loan)
        }
        save()
    }

    func deleteLoan(id: UUID) {
        loans.removeAll { $0.id == id }
        save()
    }

    func upsertETF(_ holding: ETFHolding) {
        if let idx = etfs.firstIndex(where: { $0.id == holding.id }) {
            etfs[idx] = holding
        } else {
            etfs.append(holding)
        }
        save()
    }

    func deleteETF(id: UUID) {
        etfs.removeAll { $0.id == id }
        save()
    }

    // MARK: - Special Lists CRUD & Post to Ledger

    func upsertSpecialList(_ list: SpecialList) {
        if let idx = specialLists.firstIndex(where: { $0.id == list.id }) {
            specialLists[idx] = list
        } else {
            specialLists.insert(list, at: 0)
        }
        save()
    }

    func deleteSpecialList(id: UUID) {
        specialLists.removeAll { $0.id == id }
        save()
    }

    func postSpecialListToLedger(_ list: SpecialList, month: Int) {
        guard list.totalAmount > 0 else { return }
        let entry = CashflowEntry(
            rocYear: list.rocYear,
            month: month,
            date: ROCCalendar.date(rocYear: list.rocYear, month: month, day: 15),
            title: list.title,
            kind: .expense,
            amount: list.totalAmount,
            category: list.kind.defaultExpenseCategory,
            note: "由「\(list.kind.rawValue)」清單彙整（共 \(list.items.count) 項）"
        )
        addEntry(entry)
    }

    // MARK: - Bonus History CRUD

    func upsertBonus(_ record: YearEndBonusRecord) {
        if let idx = bonusHistory.firstIndex(where: { $0.id == record.id }) {
            bonusHistory[idx] = record
        } else {
            bonusHistory.append(record)
        }
        bonusHistory.sort { $0.rocYear < $1.rocYear }
        save()
    }

    func deleteBonus(id: UUID) {
        bonusHistory.removeAll { $0.id == id }
        save()
    }

    // MARK: - CSV Export (UTF-8 BOM for Excel Compatibility)

    func exportEntriesCSV(rocYear: Int? = nil) -> String {
        let filtered = entries
            .filter { rocYear == nil || $0.rocYear == rocYear }
            .sorted { ($0.rocYear, $0.month, $0.date) < ($1.rocYear, $1.month, $1.date) }

        func esc(_ s: String) -> String {
            if s.contains(",") || s.contains("\"") || s.contains("\n") {
                return "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\""
            }
            return s
        }

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"

        var lines = ["民國年,月份,日期,類型,分類,項目名稱,金額,備註"]
        for item in filtered {
            let row = [
                String(item.rocYear),
                String(item.month),
                df.string(from: item.date),
                item.kind.label,
                item.category.displayName,
                item.title,
                String(Int(item.amount.rounded())),
                item.note
            ].map(esc).joined(separator: ",")
            lines.append(row)
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }
}
