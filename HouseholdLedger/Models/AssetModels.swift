import Foundation

// MARK: - Mortgage / Refinance Loan Models (對應 貸款明細 / 三信增貸)

struct LoanExtraPrepayment: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var periodNumber: Int
    var amount: Double
    var note: String = ""
}

struct LoanRateStep: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var fromPeriod: Int
    var annualRate: Double
}

struct MortgageLoan: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var bankName: String
    var principal: Double
    var originationFee: Double = 0
    var year1Rate: Double          // e.g. 0.0218 for 2.18%
    var year2Rate: Double
    var year3PlusRate: Double
    var totalMonths: Int           // e.g. 360 or 300
    var graceMonths: Int           // e.g. 24 or 0
    var startDate: Date
    var passbookBalance: Double    // 存摺餘額
    var pendingTransfer: Double    // 待匯入 / 週轉總額
    var extraPrepayments: [LoanExtraPrepayment] = []
    var rateHistory: [LoanRateStep] = []
    var note: String = ""
}

struct LoanAmortizationRow: Identifiable, Hashable {
    var id: Int { period }
    let period: Int
    let paymentDate: Date
    let annualRate: Double
    let principalPaid: Double
    let interestPaid: Double
    let totalPayment: Double
    let extraPrincipal: Double
    let remainingBalance: Double
}

struct LoanSummaryMetrics {
    let currentPeriod: Int
    let currentRate: Double
    let currentMonthlyPayment: Double
    let currentPrincipalPaid: Double
    let currentInterestPaid: Double
    let currentRemainingBalance: Double
    let totalInterest: Double
    let totalRepayment: Double
    let averageMonthlyInterest: Double
    let annualInterestForTax: Double
    let lastPaymentDate: Date
    let passbookNetAfterDue: Double
    let schedule: [LoanAmortizationRow]
}

// MARK: - ETF Holdings & Dividends (對應 ETF_Mandy & 116 持股參數)

struct ETFDividendRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date
    var shares: Double
    var dividendPerShare: Double
    var actualAmount: Double
    var isEstimate: Bool = false
    var note: String = ""
}

struct ETFHolding: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var ticker: String
    var name: String
    var ownerLabel: String
    var shares: Double             // 成交股數 (1 張 = 1000 股)
    var averageCost: Double        // 成交均價
    var totalCost: Double          // 投資成本（含手續費）
    var currentPrice: Double       // 現價
    var breakEvenPrice: Double     // 損益平衡價
    var purchaseDate: Date
    var dividends: [ETFDividendRecord] = []
    var note: String = ""

    var marketValue: Double {
        (shares * currentPrice).rounded()
    }

    var unrealizedPnL: Double {
        (marketValue - totalCost).rounded()
    }

    var totalDividends: Double {
        dividends.reduce(0) { $0 + $1.actualAmount }.rounded()
    }

    var totalReturnWithDividends: Double {
        (unrealizedPnL + totalDividends).rounded()
    }

    var totalReturnRate: Double {
        guard totalCost > 0 else { return 0 }
        return totalReturnWithDividends / totalCost
    }

    var lots: Double {
        shares / 1000.0
    }
}
