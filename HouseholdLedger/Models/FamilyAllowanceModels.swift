import Foundation

// MARK: - App User Role (同一個 App 支援三種角色，權限與介面完全隔離)

enum AppUserRole: String, Codable, CaseIterable, Identifiable {
    case parent = "parent"
    case son = "son"
    case daughter = "daughter"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .parent: return "家長（完整帳本）"
        case .son: return "兒子（零用錢記帳）"
        case .daughter: return "女兒（零用錢記帳）"
        }
    }

    var shortName: String {
        switch self {
        case .parent: return "爸爸"
        case .son: return "兒子"
        case .daughter: return "女兒"
        }
    }

    var isChild: Bool {
        self == .son || self == .daughter
    }

    var systemImage: String {
        switch self {
        case .parent: return "person.crop.circle.badge.checkmark"
        case .son: return "figure.stand"
        case .daughter: return "figure.stand.dress"
        }
    }

    var cloudZoneName: String {
        switch self {
        case .parent: return "ParentPrivateZone"
        case .son: return "FamilyShare_Son"
        case .daughter: return "FamilyShare_Daughter"
        }
    }
}

// MARK: - Expense Payer (爸爸付 vs 自己付 — 隱私隔離核心)

enum ExpensePayer: String, Codable, CaseIterable, Identifiable {
    case parentPaid = "parentPaid"  // 算爸爸身上 → 即時同步給爸爸 & 連動本月生活費
    case selfPaid = "selfPaid"      // 自己付費 → 僅存本機/私有區，爸爸完全看不到

    var id: String { rawValue }

    var label: String {
        switch self {
        case .parentPaid: return "爸爸付（月底請款）"
        case .selfPaid: return "自己付（私人不公開）"
        }
    }

    var shortLabel: String {
        switch self {
        case .parentPaid: return "爸爸付"
        case .selfPaid: return "自己付"
        }
    }

    var subtitle: String {
        switch self {
        case .parentPaid: return "即時同步給爸爸，自動計入月底匯款"
        case .selfPaid: return "僅自己手機可見，不會傳給爸爸"
        }
    }

    var systemImage: String {
        switch self {
        case .parentPaid: return "arrow.triangle.2.circlepath.circle.fill"
        case .selfPaid: return "lock.fill"
        }
    }

    var hexColor: String {
        switch self {
        case .parentPaid: return "#4F46E5"
        case .selfPaid: return "#64748B"
        }
    }
}

// MARK: - Everyday Child Expense Categories (精簡直覺分類)

enum ChildExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case food = "餐飲飲食"
    case transport = "交通出行"
    case daily = "日常用品"
    case study = "學習書籍"
    case sportFun = "運動娛樂"
    case medical = "醫療保健"
    case other = "其他"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .food: return "fork.knife"
        case .transport: return "tram.fill"
        case .daily: return "bag.fill"
        case .study: return "book.fill"
        case .sportFun: return "figure.run"
        case .medical: return "cross.case.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }

    var hexColor: String {
        switch self {
        case .food: return "#F97316"
        case .transport: return "#3B82F6"
        case .daily: return "#EC4899"
        case .study: return "#6366F1"
        case .sportFun: return "#14B8A6"
        case .medical: return "#EF4444"
        case .other: return "#64748B"
        }
    }
}

// MARK: - Child Expense Record (共用精簡資料結構)

struct ChildExpenseRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var ownerRole: AppUserRole       // .son or .daughter
    var rocYear: Int
    var month: Int
    var date: Date
    var title: String
    var amount: Double
    var category: ChildExpenseCategory
    var payer: ExpensePayer          // .parentPaid or .selfPaid
    var note: String = ""
    var isSettled: Bool = false      // 月底爸爸匯款後標記為已結算
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        ownerRole: AppUserRole,
        rocYear: Int,
        month: Int,
        date: Date = Date(),
        title: String,
        amount: Double,
        category: ChildExpenseCategory = .food,
        payer: ExpensePayer = .parentPaid,
        note: String = "",
        isSettled: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.ownerRole = ownerRole
        self.rocYear = rocYear
        self.month = max(1, min(12, month))
        self.date = date
        self.title = title
        self.amount = max(0, amount)
        self.category = category
        self.payer = payer
        self.note = note
        self.isSettled = isSettled
        self.updatedAt = updatedAt
    }
}
