import Foundation

// MARK: - Taiwan Income & House Tax Estimator (對應 115 / 116 繳稅預估)

struct HouseTaxProperty: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var label: String              // 例如：自用住宅 A、店面營業用 B
    var usageType: String          // 自住 / 非自住 / 營業
    var assessedValue: Double      // 課稅現值
    var taxRatePercent: Double     // 稅率 %（例如 1.2 或 3.0）
    var ownershipShare: Double = 1.0 // 持分比例（例如 0.5 或 1.0）

    var estimatedTax: Double {
        (assessedValue * (taxRatePercent / 100.0) * ownershipShare).rounded()
    }
}

struct LandTaxParcel: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var ownerLabel: String          // 例如：一般土地 / 自用住宅用地
    var usageType: String           // 一般土地 (1%) / 自用住宅用地 (0.2%)
    var areaSquareMeters: Double
    var assessedLandValue: Double   // 地價（元）
    var taxRatePercent: Double      // 1.0 or 0.2
    var note: String = ""

    var estimatedTax: Double {
        floor(assessedLandValue * (taxRatePercent / 100.0))
    }
}

struct TaxEstimateInput: Codable, Hashable {
    var rocYear: Int
    // 所得項目
    var yearEndBonusIncome: Double
    var annualMonthlySalary: Double
    var unusedLeaveBonus: Double
    var interestIncome: Double
    var rentalNetIncome: Double
    var businessIncome: Double
    var dividendSeparateIncome: Double   // 需計稅之股利所得（自動比較合併 8.5% 抵減 vs 分開 28%）

    // 免稅額與特別扣除額（116 年度預估參數）
    var exemptionCount: Int              // 申報戶人數（如 4 人）
    var exemptionPerPerson: Double       // 101,000
    var salarySpecialDeduction: Double   // 227,000
    var standardDeductionMarried: Double // 272,000

    // 列舉扣除項目
    var insuranceDeduction: Double       // 商業保險（上限 24,000/人）
    var healthInsuranceDeduction: Double // 健保費（核實無上限）
    var medicalDeduction: Double         // 醫藥及生育費
    var rawMortgageInterest: Double      // 原始自用房貸利息（上限 300,000 須扣儲蓄特別扣除）

    // 已預扣稅額
    var withheldBonusTaxRate: Double = 0.05

    // 房屋稅與地價稅清單
    var properties: [HouseTaxProperty] = []
    var landParcels: [LandTaxParcel] = []

    static func defaultFor(rocYear: Int) -> TaxEstimateInput {
        TaxEstimateInput(
            rocYear: rocYear,
            yearEndBonusIncome: 1_200_000,
            annualMonthlySalary: 840_000,
            unusedLeaveBonus: 35_000,
            interestIncome: 15_000,
            rentalNetIncome: 135_000,
            businessIncome: 0,
            dividendSeparateIncome: 120_000,
            exemptionCount: 4,
            exemptionPerPerson: 101_000,
            salarySpecialDeduction: 227_000,
            standardDeductionMarried: 272_000,
            insuranceDeduction: 96_000,
            healthInsuranceDeduction: 85_000,
            medicalDeduction: 12_000,
            rawMortgageInterest: 240_000,
            withheldBonusTaxRate: 0.05,
            properties: [
                HouseTaxProperty(label: "自用住宅（持分 1/2）", usageType: "自住", assessedValue: 1_500_000, taxRatePercent: 1.2, ownershipShare: 0.5),
                HouseTaxProperty(label: "營業店面", usageType: "營業", assessedValue: 480_000, taxRatePercent: 3.0, ownershipShare: 1.0)
            ],
            landParcels: [
                LandTaxParcel(ownerLabel: "一般土地", usageType: "一般土地", areaSquareMeters: 12, assessedLandValue: 280_000, taxRatePercent: 1.0),
                LandTaxParcel(ownerLabel: "自用住宅用地", usageType: "自用住宅用地", areaSquareMeters: 46, assessedLandValue: 690_000, taxRatePercent: 0.2)
            ]
        )
    }
}

struct TaxEstimateResult {
    let grossIncome: Double
    let netAssessableIncome: Double
    let totalExemptions: Double
    let savingsDeduction: Double
    let deductibleMortgageInterest: Double
    let itemizedDeductionTotal: Double
    let adoptedDeductionType: String // "列舉" or "標準"
    let adoptedDeductionAmount: Double
    let taxRate: Double
    let progressiveDifference: Double
    let regularTaxBeforeCredits: Double
    let dividendMergedTax: Double        // 股利×邊際稅率 - min(股利×8.5%, 80000)
    let dividendSeparateTax: Double      // 股利×28%
    let recommendedDividendTax: Double   // 兩者取較低
    let dividendRecommendation: String   // 建議合併／分開計稅，省 X 元
    let withheldBonusTax: Double
    let incomeTaxPayableWithoutDividend: Double // 綜所稅應補（已扣年終預扣）
    let finalPayableTax: Double          // 綜所稅應補 + 較低股利稅
    let totalHouseTax: Double
    let totalLandTax: Double
    let grandTotalAnnualTaxes: Double    // 綜所稅 + 股利稅 + 房屋稅 + 地價稅
}

// MARK: - Year-End Bonus History (對應 年終獎金統計表)

struct YearEndBonusRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var rocYear: Int
    var date: Date
    var grossAmount: Double
    var withholdingRate: Double = 0.05
    var note: String = ""

    var withheldTax: Double {
        (grossAmount * withholdingRate).rounded()
    }

    var netAmount: Double {
        (grossAmount - withheldTax).rounded()
    }
}

// MARK: - Labor Retirement Plan (對應 勞工退休金：65 歲退休試算)

struct RetirementPlanInput: Codable, Hashable {
    var birthDate: Date
    var laborInsuranceStartDate: Date
    var newSystemStartDate: Date
    var selfContributionStartDate: Date
    var insuranceBreakMonths: Int = 0
    var insuredSalary: Double = 45_800
    var currentMonthlySalary: Double = 75_000
    var contributionWage: Double = 150_000
    var employerContributionRate: Double = 0.06
    var selfContributionRate: Double = 0.06
    var existingEmployerPrincipal: Double = 1_400_000
    var existingSelfPrincipal: Double = 200_000
    var existingEmployerReturn: Double = 1_000_000
    var existingSelfReturn: Double = 25_000
    var expectedAnnualReturnRate: Double = 0.0585
    var targetRetirementAge: Int = 65
    var annualSalaryGrowth: Double = 2_000

    static func defaultPlan() -> RetirementPlanInput {
        let cal = Calendar.current
        func makeDate(_ y: Int, _ m: Int, _ d: Int) -> Date {
            cal.date(from: DateComponents(year: y, month: m, day: d)) ?? Date()
        }
        return RetirementPlanInput(
            birthDate: makeDate(1975, 6, 15),
            laborInsuranceStartDate: makeDate(2000, 9, 1),
            newSystemStartDate: makeDate(2005, 7, 1),
            selfContributionStartDate: makeDate(2024, 3, 1),
            insuranceBreakMonths: 0,
            insuredSalary: 45_800,
            currentMonthlySalary: 75_000,
            contributionWage: 150_000,
            employerContributionRate: 0.06,
            selfContributionRate: 0.06,
            existingEmployerPrincipal: 1_200_000,
            existingSelfPrincipal: 180_000,
            existingEmployerReturn: 850_000,
            existingSelfReturn: 20_000,
            expectedAnnualReturnRate: 0.0585,
            targetRetirementAge: 65,
            annualSalaryGrowth: 2_000
        )
    }
}

struct RetirementProjectionYear: Identifiable, Hashable {
    var id: Int { year }
    let year: Int
    let age: Double
    let laborInsuranceYears: Double
    let oldSystemSettlement: Double
    let employerPrincipal: Double
    let selfPrincipal: Double
    let totalReturn: Double
    let newSystemTotal: Double
}

struct RetirementEstimateResult {
    let retirementDate: Date
    let laborInsuranceYearsAtRetirement: Double
    let formulaAMonthly: Double
    let formulaBMonthly: Double
    let bestLaborPensionMonthly: Double
    let oldSystemSettlementAtRetirement: Double
    let newSystemTotalAtRetirement: Double
    let newSystemMonthly15Years: Double
    let combinedMonthlyEstimate: Double
    let yearlyProjections: [RetirementProjectionYear]
}
