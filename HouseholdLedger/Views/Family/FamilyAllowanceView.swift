import SwiftUI
import Charts
import CloudKit

// MARK: - 1. Child Mode Root View (兒子／女兒專屬 2 分頁極簡直覺介面)
// 僅顯示該角色自己的記帳資料，完全隔離家長與手足帳務

struct ChildModeRootView: View {
    @Environment(HouseholdStore.self) private var store
    @State private var selectedTab = 0
    @State private var showRoleSettings = false

    private var role: AppUserRole { store.userRole }
    private var displayName: String { store.displayName(for: role) }

    var body: some View {
        TabView(selection: $selectedTab) {
            ChildLedgerTabView(role: role, displayName: displayName, onOpenSettings: { showRoleSettings = true })
                .tabItem {
                    Label("零用錢記帳", systemImage: "plus.square.fill.on.square.fill")
                }
                .tag(0)

            ChildStatsTabView(role: role, displayName: displayName, onOpenSettings: { showRoleSettings = true })
                .tabItem {
                    Label("消費統計", systemImage: "chart.pie.fill")
                }
                .tag(1)
        }
        .sheet(isPresented: $showRoleSettings) {
            ChildSettingsSheet()
        }
    }
}

// MARK: - Child Tab 1: Quick Bookkeeping & Dual-Wallet Overview

private struct ChildLedgerTabView: View {
    @Environment(HouseholdStore.self) private var store
    let role: AppUserRole
    let displayName: String
    let onOpenSettings: () -> Void

    @State private var selectedMonth: Int = Calendar.current.component(.month, from: Date())
    @State private var payerFilter: ExpensePayer? = nil
    @State private var showAddSheet = false
    @State private var editingRecord: ChildExpenseRecord? = nil

    private var monthRecords: [ChildExpenseRecord] {
        store.childExpenses
            .filter { $0.ownerRole == role && $0.rocYear == store.selectedROCYear && $0.month == selectedMonth }
            .sorted { $0.date > $1.date }
    }

    private var visibleRecords: [ChildExpenseRecord] {
        guard let payerFilter else { return monthRecords }
        return monthRecords.filter { $0.payer == payerFilter }
    }

    private var parentPaidTotal: Double {
        monthRecords.filter { $0.payer == .parentPaid }.reduce(0) { $0 + $1.amount }
    }

    private var parentPaidUnsettled: Double {
        monthRecords.filter { $0.payer == .parentPaid && !$0.isSettled }.reduce(0) { $0 + $1.amount }
    }

    private var selfPaidTotal: Double {
        monthRecords.filter { $0.payer == .selfPaid }.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        NavigationStack {
            List {
                // Dual-Wallet Summary Hero
                Section {
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            // 爸爸付卡片
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 4) {
                                    Image(systemName: ExpensePayer.parentPaid.systemImage)
                                    Text("爸爸付（請款）")
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.9))

                                Text(Formatters.twd(parentPaidTotal))
                                    .font(.title3.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .minimumScaleFactor(0.75)
                                    .lineLimit(1)

                                Text(parentPaidUnsettled > 0 ? "待匯款 \(Formatters.compactTWD(parentPaidUnsettled))" : "本月已結清")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "#4338CA"), Color(hex: "#6366F1")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                            // 自己付卡片（私人）
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 4) {
                                    Image(systemName: ExpensePayer.selfPaid.systemImage)
                                    Text("自己付（私人）")
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)

                                Text(Formatters.twd(selfPaidTotal))
                                    .font(.title3.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                                    .minimumScaleFactor(0.75)
                                    .lineLimit(1)

                                Text("僅自己可見，不公開")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        // Sync indicator + Quick Add CTA
                        Button {
                            showAddSheet = true
                        } label: {
                            Label("記一筆消費（爸爸付 ／ 自己付）", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.accentColor)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                // Month & Payer Filter
                Section {
                    Picker("帳本篩選", selection: $payerFilter) {
                        Text("全部 (\(monthRecords.count))").tag(ExpensePayer?.none)
                        Text("爸爸付").tag(ExpensePayer?.some(.parentPaid))
                        Text("自己付").tag(ExpensePayer?.some(.selfPaid))
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }

                // Transaction List
                Section {
                    if visibleRecords.isEmpty {
                        ContentUnavailableView(
                            "\(selectedMonth) 月還沒有紀錄",
                            systemImage: "tray",
                            description: Text("點擊上方「記一筆消費」，輕鬆區分爸爸付與自己付。")
                        )
                    } else {
                        ForEach(visibleRecords) { item in
                            Button {
                                editingRecord = item
                            } label: {
                                ChildExpenseRowView(record: item, showPayerBadge: true)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.deleteChildExpense(id: item.id)
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("民國 \(store.selectedROCYear) 年 \(selectedMonth) 月明細")
                        Spacer()
                        Text(store.familySync.syncStatusText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable {
                await store.refreshFamilyCloudSync()
            }
            .navigationTitle("\(displayName)的記帳本")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(1...12, id: \.self) { m in
                            Button("\(m) 月") { selectedMonth = m }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("民國 \(store.selectedROCYear) 年 \(selectedMonth) 月")
                                .font(.caption.weight(.bold))
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(Capsule())
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                ChildExpenseEditorSheet(
                    ownerRole: role,
                    rocYear: store.selectedROCYear,
                    defaultMonth: selectedMonth,
                    existing: nil
                ) { record in
                    store.upsertChildExpense(record)
                }
            }
            .sheet(item: $editingRecord) { rec in
                ChildExpenseEditorSheet(
                    ownerRole: rec.ownerRole,
                    rocYear: rec.rocYear,
                    defaultMonth: rec.month,
                    existing: rec
                ) { updated in
                    store.upsertChildExpense(updated)
                }
            }
        }
    }
}

// MARK: - Child Tab 2: Visual Breakdown

private struct ChildStatsTabView: View {
    @Environment(HouseholdStore.self) private var store
    let role: AppUserRole
    let displayName: String
    let onOpenSettings: () -> Void

    @State private var payerScope: Int = 0 // 0=全部, 1=爸爸付, 2=自己付

    private var records: [ChildExpenseRecord] {
        store.childExpenses.filter { item in
            guard item.ownerRole == role && item.rocYear == store.selectedROCYear else { return false }
            if payerScope == 1 { return item.payer == .parentPaid }
            if payerScope == 2 { return item.payer == .selfPaid }
            return true
        }
    }

    private var breakdown: [(ChildExpenseCategory, Double)] {
        var map: [ChildExpenseCategory: Double] = [:]
        for item in records {
            map[item.category, default: 0] += item.amount
        }
        return map.sorted { $0.value > $1.value }
    }

    private var grandTotal: Double {
        records.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("統計範圍", selection: $payerScope) {
                        Text("全部消費").tag(0)
                        Text("爸爸付").tag(1)
                        Text("自己付").tag(2)
                    }
                    .pickerStyle(.segmented)

                    DashboardCard(title: "民國 \(store.selectedROCYear) 年分類佔比", trailingText: Formatters.twd(grandTotal)) {
                        if breakdown.isEmpty {
                            ContentUnavailableView("尚無消費資料", systemImage: "chart.pie")
                                .frame(height: 150)
                        } else {
                            HStack(spacing: 16) {
                                Chart(breakdown, id: \.0) { cat, amt in
                                    SectorMark(
                                        angle: .value("金額", amt),
                                        innerRadius: .ratio(0.60),
                                        angularInset: 1.5
                                    )
                                    .foregroundStyle(Color(hex: cat.hexColor))
                                    .cornerRadius(4)
                                }
                                .frame(width: 136, height: 136)

                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(breakdown, id: \.0) { cat, amt in
                                        HStack(spacing: 6) {
                                            Circle().fill(Color(hex: cat.hexColor)).frame(width: 8, height: 8)
                                            Text(cat.rawValue).font(.caption.weight(.medium))
                                            Spacer()
                                            Text(grandTotal > 0 ? Formatters.percent(amt / grandTotal) : "0%")
                                                .font(.caption.weight(.semibold))
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }

                            Divider()

                            ForEach(breakdown, id: \.0) { cat, amt in
                                HStack {
                                    Label(cat.rawValue, systemImage: cat.systemImage)
                                        .font(.subheadline)
                                        .foregroundStyle(Color(hex: cat.hexColor))
                                    Spacer()
                                    Text(Formatters.twd(amt))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("\(displayName)的消費統計")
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

// MARK: - 2. Parent Live View: 子女即時請款明細與月底匯款連動 (整合於爸爸 Tab 2)
// 嚴格只顯示 payer == .parentPaid，子女私人帳完全不出現

struct ParentFamilyReimbursementView: View {
    @Environment(HouseholdStore.self) private var store

    @State private var selectedMonth: Int = Calendar.current.component(.month, from: Date())
    @State private var childFilter: AppUserRole? = nil // nil = 兒子+女兒
    @State private var showQuickAddForChild: AppUserRole? = nil
    @State private var shareToast: String? = nil
    @State private var activeShareURL: URL? = nil

    private var sonName: String { store.displayName(for: .son) }
    private var daughterName: String { store.displayName(for: .daughter) }

    /// 爸爸端嚴格只讀 .parentPaid
    private var visibleParentPaidRecords: [ChildExpenseRecord] {
        store.childExpenses
            .filter { item in
                item.payer == .parentPaid
                    && item.rocYear == store.selectedROCYear
                    && item.month == selectedMonth
                    && (childFilter == nil || item.ownerRole == childFilter)
            }
            .sorted { $0.date > $1.date }
    }

    private func totals(for child: AppUserRole) -> (total: Double, unsettled: Double, count: Int) {
        let items = store.childExpenses.filter {
            $0.ownerRole == child
                && $0.payer == .parentPaid
                && $0.rocYear == store.selectedROCYear
                && $0.month == selectedMonth
        }
        let total = items.reduce(0) { $0 + $1.amount }
        let unsettled = items.filter { !$0.isSettled }.reduce(0) { $0 + $1.amount }
        return (total, unsettled, items.count)
    }

    var body: some View {
        let sonStat = totals(for: .son)
        let daughterStat = totals(for: .daughter)
        let param = store.assumptions(for: store.selectedROCYear)

        List {
            // Month picker + Dual Child Live Summary Cards
            Section {
                VStack(spacing: 12) {
                    HStack {
                        Menu {
                            ForEach(1...12, id: \.self) { m in
                                Button("民國 \(store.selectedROCYear) 年 \(m) 月") { selectedMonth = m }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text("民國 \(store.selectedROCYear) 年 \(selectedMonth) 月請款總覽")
                                    .font(.subheadline.weight(.bold))
                                Image(systemName: "chevron.down").font(.caption2)
                            }
                        }
                        Spacer()
                        Button {
                            Task { await store.refreshFamilyCloudSync() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    HStack(spacing: 12) {
                        childReimbursementCard(
                            role: .son,
                            name: sonName,
                            total: sonStat.total,
                            unsettled: sonStat.unsettled,
                            budget: param.memberAllowanceA,
                            count: sonStat.count,
                            accentHex: "#3B82F6"
                        )
                        childReimbursementCard(
                            role: .daughter,
                            name: daughterName,
                            total: daughterStat.total,
                            unsettled: daughterStat.unsettled,
                            budget: param.memberAllowanceB,
                            count: daughterStat.count,
                            accentHex: "#EC4899"
                        )
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if let shareToast {
                Section {
                    Label(shareToast, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "#059669"))
                }
            }

            // Filter + Live Feed
            Section {
                Picker("篩選對象", selection: $childFilter) {
                    Text("全部子女").tag(AppUserRole?.none)
                    Text(sonName).tag(AppUserRole?.some(.son))
                    Text(daughterName).tag(AppUserRole?.some(.daughter))
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }

            Section {
                if visibleParentPaidRecords.isEmpty {
                    ContentUnavailableView(
                        "\(selectedMonth) 月尚無子女請款明細",
                        systemImage: "person.2.wave.2",
                        description: Text("當兒子或女兒在手機記下「爸爸付」消費時，明細會即時同步到此並自動加總至當月生活費。")
                    )
                } else {
                    ForEach(visibleParentPaidRecords) { rec in
                        ChildExpenseRowView(
                            record: rec,
                            showPayerBadge: false,
                            ownerTag: store.displayName(for: rec.ownerRole)
                        )
                    }
                }
            } header: {
                HStack {
                    Text("即時請款明細（僅顯示「爸爸付」）")
                    Spacer()
                    Text("\(visibleParentPaidRecords.count) 筆")
                }
            }

            // iCloud Shared Zone Invite Section
            Section {
                Button {
                    Task { await generateInvite(for: .son) }
                } label: {
                    Label("建立「\(sonName)」專屬 iCloud 同步邀請", systemImage: "person.badge.plus")
                }

                Button {
                    Task { await generateInvite(for: .daughter) }
                } label: {
                    Label("建立「\(daughterName)」專屬 iCloud 同步邀請", systemImage: "person.badge.plus")
                }

                if let activeShareURL {
                    ShareLink(item: activeShareURL) {
                        Label("分享最新產生的 iCloud 邀請連結", systemImage: "square.and.arrow.up")
                            .foregroundStyle(Color.accentColor)
                    }
                }

                HStack {
                    Text("同步狀態")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(store.familySync.syncStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Apple iCloud 家庭即時同步（零第三方費用）")
            } footer: {
                Text("系統為兒子與女兒建立兩條完全獨立的 CloudKit 共享通道：兒子只看得到自己、女兒只看得到自己、爸爸只看得到兩人「爸爸付」的明細。")
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.refreshFamilyCloudSync()
        }
        .sheet(item: $showQuickAddForChild) { childRole in
            ChildExpenseEditorSheet(
                ownerRole: childRole,
                rocYear: store.selectedROCYear,
                defaultMonth: selectedMonth,
                existing: nil
            ) { rec in
                store.upsertChildExpense(rec)
                shareToast = "已為\(store.displayName(for: childRole))新增並連動更新 \(selectedMonth) 月生活費。"
            }
        }
    }

    private func childReimbursementCard(
        role: AppUserRole,
        name: String,
        total: Double,
        unsettled: Double,
        budget: Double,
        count: Int,
        accentHex: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name)
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button {
                    showQuickAddForChild = role
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color(hex: accentHex))
                }
                .buttonStyle(.plain)
            }

            Text(Formatters.twd(total))
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Color(hex: accentHex))
                .minimumScaleFactor(0.75)
                .lineLimit(1)

            Text("預算 \(Formatters.compactTWD(budget)) · \(count) 筆")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if unsettled > 0 {
                Button {
                    store.settleChildMonth(childRole: role, rocYear: store.selectedROCYear, month: selectedMonth)
                    shareToast = "已結算\(name) \(selectedMonth) 月匯款 \(Formatters.twd(total))，並確認寫入年度帳本！"
                } label: {
                    Text("月底匯款結算")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color(hex: "#059669"))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            } else {
                Text(total > 0 ? "✓ 已匯款結清" : "尚無請款")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(total > 0 ? Color(hex: "#059669") : .secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
                    .background(Color(.tertiarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func generateInvite(for child: AppUserRole) async {
        do {
            let share = try await store.familySync.createShareForChild(child)
            await MainActor.run {
                activeShareURL = share.url
                shareToast = "已建立「\(store.displayName(for: child))」專屬 iCloud 共享連結，請點擊下方分享給對方。"
            }
        } catch {
            await MainActor.run {
                shareToast = "請先在 Xcode 開啟 iCloud / CloudKit 並於實機登入 Apple ID：\(error.localizedDescription)"
            }
        }
    }
}

// MARK: - 3. Shared Reusable Row & Editor Sheet (精簡共用，零重複程式碼)

private struct ChildExpenseRowView: View {
    let record: ChildExpenseRecord
    let showPayerBadge: Bool
    var ownerTag: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: record.category.hexColor).opacity(0.15))
                    .frame(width: 38, height: 38)
                Image(systemName: record.category.systemImage)
                    .foregroundStyle(Color(hex: record.category.hexColor))
                    .font(.system(size: 15, weight: .semibold))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if let ownerTag {
                        Text(ownerTag)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.14))
                            .foregroundStyle(Color.accentColor)
                            .clipShape(Capsule())
                    }
                    if showPayerBadge {
                        Text(record.payer.shortLabel)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color(hex: record.payer.hexColor).opacity(0.15))
                            .foregroundStyle(Color(hex: record.payer.hexColor))
                            .clipShape(Capsule())
                    }
                }
                HStack(spacing: 6) {
                    Text(record.category.rawValue)
                    Text("· \(Formatters.shortDate(record.date))")
                    if record.payer == .parentPaid && record.isSettled {
                        Text("· 已匯款")
                            .foregroundStyle(Color(hex: "#059669"))
                    }
                    if !record.note.isEmpty {
                        Text("· \(record.note)").lineLimit(1)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Text(Formatters.twd(record.amount))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(record.payer == .parentPaid ? Color(hex: "#4F46E5") : .primary)
        }
        .padding(.vertical, 2)
    }
}

struct ChildExpenseEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let ownerRole: AppUserRole
    let rocYear: Int
    let existing: ChildExpenseRecord?
    let onSave: (ChildExpenseRecord) -> Void

    @State private var payer: ExpensePayer
    @State private var category: ChildExpenseCategory
    @State private var title: String
    @State private var amountText: String
    @State private var date: Date
    @State private var note: String

    init(ownerRole: AppUserRole, rocYear: Int, defaultMonth: Int, existing: ChildExpenseRecord?, onSave: @escaping (ChildExpenseRecord) -> Void) {
        self.ownerRole = ownerRole
        self.rocYear = rocYear
        self.existing = existing
        self.onSave = onSave
        _payer = State(initialValue: existing?.payer ?? .parentPaid)
        _category = State(initialValue: existing?.category ?? .food)
        _title = State(initialValue: existing?.title ?? "")
        _amountText = State(initialValue: existing.map { String(Int($0.amount.rounded())) } ?? "")
        _date = State(initialValue: existing?.date ?? ROCCalendar.date(rocYear: rocYear, month: defaultMonth, day: min(28, Calendar.current.component(.day, from: Date()))))
        _note = State(initialValue: existing?.note ?? "")
    }

    private var parsedAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)) ?? 0
    }

    private let quickStudentPresets: [(title: String, cat: ChildExpenseCategory)] = [
        ("午餐", .food),
        ("晚餐", .food),
        ("咖啡飲料", .food),
        ("捷運/高鐵", .transport),
        ("參考書教材", .study),
        ("日用品", .daily),
        ("運動球費", .sportFun)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("這筆花費由誰負擔？（一鍵點選）") {
                    HStack(spacing: 10) {
                        ForEach(ExpensePayer.allCases) { p in
                            let selected = (payer == p)
                            Button {
                                Haptics.tap()
                                payer = p
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Image(systemName: p.systemImage)
                                            .font(.title3)
                                        Spacer()
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.subheadline)
                                        }
                                    }
                                    Text(p.shortLabel)
                                        .font(.subheadline.weight(.bold))
                                    Text(p == .parentPaid ? "即時同步月底請款" : "私人帳爸爸看不到")
                                        .font(.caption2)
                                        .opacity(0.85)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(selected ? Color(hex: p.hexColor) : Color(.tertiarySystemGroupedBackground))
                                .foregroundStyle(selected ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }

                Section("金額與常用項目") {
                    HStack {
                        Text("NT$").font(.headline).foregroundStyle(.secondary)
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                    }
                    .padding(.vertical, 2)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickStudentPresets, id: \.title) { preset in
                                Button(preset.title) {
                                    Haptics.tap()
                                    title = preset.title
                                    category = preset.cat
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(title == preset.title ? Color.accentColor : Color(.tertiarySystemGroupedBackground))
                                .foregroundStyle(title == preset.title ? .white : .primary)
                                .clipShape(Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    TextField("品項說明（例如：午餐、捷運儲值、參考書）", text: $title)
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("備註（選填）", text: $note)
                }

                Section("快速選擇分類") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 8) {
                        ForEach(ChildExpenseCategory.allCases) { cat in
                            let selected = (cat == category)
                            Button {
                                category = cat
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: cat.systemImage)
                                        .font(.system(size: 16, weight: .semibold))
                                    Text(cat.rawValue)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(selected ? Color(hex: cat.hexColor).opacity(0.18) : Color(.tertiarySystemGroupedBackground))
                                .foregroundStyle(selected ? Color(hex: cat.hexColor) : .primary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(selected ? Color(hex: cat.hexColor) : .clear, lineWidth: 1.5)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(existing == nil ? "新增零用錢消費" : "編輯消費")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        let month = Calendar.current.component(.month, from: date)
                        let roc = ROCCalendar.rocYear(from: date)
                        let rec = ChildExpenseRecord(
                            id: existing?.id ?? UUID(),
                            ownerRole: ownerRole,
                            rocYear: roc,
                            month: month,
                            date: date,
                            title: title.trimmingCharacters(in: .whitespaces).isEmpty ? category.rawValue : title.trimmingCharacters(in: .whitespaces),
                            amount: parsedAmount,
                            category: category,
                            payer: payer,
                            note: note.trimmingCharacters(in: .whitespaces),
                            isSettled: existing?.isSettled ?? false,
                            updatedAt: Date()
                        )
                        onSave(rec)
                        dismiss()
                    }
                    .disabled(parsedAmount <= 0)
                }
            }
        }
    }
}

// MARK: - Child Settings Sheet (外觀、同步狀態與角色設定)

private struct ChildSettingsSheet: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            Form {
                Section("外觀主題") {
                    Picker("顯示風格", selection: $bindableStore.themePreference) {
                        ForEach(AppThemePreference.allCases) { pref in
                            Text(pref.label).tag(pref)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("iCloud 即時同步") {
                    HStack {
                        Text("狀態")
                        Spacer()
                        Text(store.familySync.syncStatusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("立即手動同步") {
                        Task { await store.refreshFamilyCloudSync() }
                    }
                }

                Section {
                    Picker("本機裝置角色", selection: $bindableStore.userRole) {
                        ForEach(AppUserRole.allCases) { role in
                            Text(role.label).tag(role)
                        }
                    }
                } header: {
                    Text("裝置角色切換")
                } footer: {
                    Text("正式安裝給家人時，在各自手機選擇對應角色即可；各自只會透過獨立的 iCloud 共享區存取自己的帳本。")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
