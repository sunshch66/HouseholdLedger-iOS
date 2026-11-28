import Foundation

// MARK: - ROC Calendar Helper

enum ROCCalendar {
    static func rocYear(from date: Date = Date()) -> Int {
        let gregorianYear = Calendar.current.component(.year, from: date)
        return gregorianYear - 1911
    }

    static func gregorianYear(fromROC rocYear: Int) -> Int {
        rocYear + 1911
    }

    static func date(rocYear: Int, month: Int, day: Int) -> Date {
        var components = DateComponents()
        components.year = gregorianYear(fromROC: rocYear)
        components.month = max(1, min(12, month))
        components.day = max(1, min(28, day))
        return Calendar.current.date(from: components) ?? Date()
    }
}

// MARK: - Cashflow Entry Kind & Categories (對應 115 / 116 主帳本)

enum CashflowKind: String, Codable, CaseIterable, Identifiable {
    case income = "income"
    case expense = "expense"
    case dividend = "dividend"
    case investment = "investment"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .income: return "收入"
        case .expense: return "支出"
        case .dividend: return "股利"
        case .investment: return "投入金額"
        }
    }

    var systemImage: String {
        switch self {
        case .income: return "arrow.down.circle.fill"
        case .expense: return "arrow.up.circle.fill"
        case .dividend: return "sparkles"
        case .investment: return "chart.line.uptrend.xyaxis.circle.fill"
        }
    }
}

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case mortgage = "房貸"
    case living = "生活費"
    case tax = "稅費"
    case insurance = "保險"
    case education = "教育"
    case travel = "旅遊活動"
    case festival = "年節"
    case repayment = "還款"
    case other = "其他"

    var id: String { rawValue }

    var displayName: String { rawValue }

    var systemImage: String {
        switch self {
        case .mortgage: return "house.fill"
        case .living: return "cart.fill"
        case .tax: return "building.columns.fill"
        case .insurance: return "shield.checkered"
        case .education: return "book.fill"
        case .travel: return "airplane"
        case .festival: return "gift.fill"
        case .repayment: return "arrow.uturn.backward.circle.fill"
        case .other: return "square.grid.2x2.fill"
        }
    }

    var hexColor: String {
        switch self {
        case .mortgage: return "#6366F1"
        case .living: return "#F97316"
        case .tax: return "#EF4444"
        case .insurance: return "#14B8A6"
        case .education: return "#3B82F6"
        case .travel: return "#EC4899"
        case .festival: return "#F59E0B"
        case .repayment: return "#8B5CF6"
        case .other: return "#64748B"
        }
    }
}

struct CashflowEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var rocYear: Int
    var month: Int
    var date: Date
    var title: String
    var kind: CashflowKind
    var amount: Double
    var category: ExpenseCategory
    var note: String = ""
    var isEstimate: Bool = false

    init(
        id: UUID = UUID(),
        rocYear: Int,
        month: Int,
        date: Date,
        title: String,
        kind: CashflowKind,
        amount: Double,
        category: ExpenseCategory = .other,
        note: String = "",
        isEstimate: Bool = false
    ) {
        self.id = id
        self.rocYear = rocYear
        self.month = max(1, min(12, month))
        self.date = date
        self.title = title
        self.kind = kind
        self.amount = max(0, amount)
        self.category = category
        self.note = note
        self.isEstimate = isEstimate
    }
}

// MARK: - Annual Cashflow Assumptions (對應 116 右側「假設參數」與每月生活費表)

struct AnnualAssumptions: Codable, Hashable, Identifiable {
    var id: Int { rocYear }
    var rocYear: Int
    var openingCashBalance: Double
    var monthlySalary: Double
    var salaryRaiseFromFeb: Double
    var monthlyRentalIncome: Double
    var monthlyMortgageTotal: Double
    var monthlyLivingBudget: Double
    var memberAllowanceA: Double
    var memberAllowanceB: Double
    var memberALabel: String
    var memberBLabel: String

    static func defaultFor(rocYear: Int) -> AnnualAssumptions {
        AnnualAssumptions(
            rocYear: rocYear,
            openingCashBalance: 0,
            monthlySalary: 70_000,
            salaryRaiseFromFeb: 1_500,
            monthlyRentalIncome: 25_000,
            monthlyMortgageTotal: 65_000,
            monthlyLivingBudget: 42_000,
            memberAllowanceA: 20_000,
            memberAllowanceB: 15_000,
            memberALabel: "成員 A 生活費",
            memberBLabel: "成員 B 生活費"
        )
    }
}

// MARK: - Monthly Allowance (對應 115年每月零花：現金 vs 刷卡)

struct MonthlyAllowance: Identifiable, Codable, Hashable {
    var id: String { "\(rocYear)-\(month)" }
    var rocYear: Int
    var month: Int
    var cashAmount: Double
    var cardAmount: Double
    var note: String = ""

    var total: Double {
        (cashAmount + cardAmount).rounded()
    }
}
