import Foundation

// MARK: - Seasonal & Voucher Special Lists (對應 過年紅包 / 春節送禮 / 過年支出 / 補憑證)

enum SpecialListKind: String, Codable, CaseIterable, Identifiable {
    case redEnvelope = "過年紅包"
    case springGift = "春節送禮"
    case newYearExpense = "過年支出"
    case voucherReimburse = "補憑證清單"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .redEnvelope: return "envelope.open.fill"
        case .springGift: return "gift.fill"
        case .newYearExpense: return "fireworks"
        case .voucherReimburse: return "doc.text.fill"
        }
    }

    var defaultExpenseCategory: ExpenseCategory {
        switch self {
        case .redEnvelope, .springGift, .newYearExpense:
            return .festival
        case .voucherReimburse:
            return .other
        }
    }

    var hexColor: String {
        switch self {
        case .redEnvelope: return "#E11D48"
        case .springGift: return "#F59E0B"
        case .newYearExpense: return "#EA580C"
        case .voucherReimburse: return "#4F46E5"
        }
    }
}

struct SpecialListItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String               // 對象或項目名稱
    var itemDetail: String = ""    // 品名（如禮盒名稱）
    var quantity: Double = 1
    var unitPrice: Double = 0
    var date: Date? = nil
    var isCompleted: Bool = false
    var note: String = ""

    var subtotal: Double {
        (quantity * unitPrice).rounded()
    }
}

struct SpecialList: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var rocYear: Int
    var title: String
    var kind: SpecialListKind
    var targetAmount: Double = 0   // 補憑證目標額度（0 表示不啟用缺額追蹤）
    var items: [SpecialListItem] = []

    var totalAmount: Double {
        items.reduce(0) { $0 + $1.subtotal }.rounded()
    }

    var shortfall: Double {
        guard targetAmount > 0 else { return 0 }
        return (totalAmount - targetAmount).rounded()
    }
}
