import Foundation

// MARK: - Anonymized Realistic Taiwanese Household Sample Data

enum SampleDataFactory {

    static func makeSampleSnapshot() -> HouseholdSnapshot {
        let rocYear = 115
        let nextYear = 116
        let cal = Calendar.current

        func d(_ rocY: Int, _ m: Int, _ day: Int) -> Date {
            ROCCalendar.date(rocYear: rocY, month: m, day: day)
        }

        // 1. Annual Assumptions
        let assumptions: [AnnualAssumptions] = [
            AnnualAssumptions(
                rocYear: rocYear,
                openingCashBalance: 180_000,
                monthlySalary: 72_000,
                salaryRaiseFromFeb: 1_500,
                monthlyRentalIncome: 28_000,
                monthlyMortgageTotal: 68_500,
                monthlyLivingBudget: 42_000,
                memberAllowanceA: 20_000,
                memberAllowanceB: 15_000,
                memberALabel: "大寶生活費",
                memberBLabel: "二寶生活費"
            ),
            AnnualAssumptions(
                rocYear: nextYear,
                openingCashBalance: 250_000,
                monthlySalary: 73_500,
                salaryRaiseFromFeb: 1_500,
                monthlyRentalIncome: 28_000,
                monthlyMortgageTotal: 68_500,
                monthlyLivingBudget: 45_000,
                memberAllowanceA: 22_000,
                memberAllowanceB: 16_000,
                memberALabel: "大寶生活費",
                memberBLabel: "二寶生活費"
            )
        ]

        // 2. Sample Cashflow Entries across ROC 115
        var entries: [CashflowEntry] = []
        for month in 1...12 {
            let sal = month == 1 ? 72_000.0 : 73_500.0
            entries.append(CashflowEntry(rocYear: rocYear, month: month, date: d(rocYear, month, 5), title: "每月薪資", kind: .income, amount: sal, category: .other, note: "固定薪資入帳"))
            entries.append(CashflowEntry(rocYear: rocYear, month: month, date: d(rocYear, month, 10), title: "房貸月付（兩筆合計）", kind: .expense, amount: 68_500, category: .mortgage, note: "主房貸＋增貸"))
            entries.append(CashflowEntry(rocYear: rocYear, month: month, date: d(rocYear, month, 15), title: "店面租金收入", kind: .income, amount: 28_000, category: .other, note: "固定房租"))
            entries.append(CashflowEntry(rocYear: rocYear, month: month, date: d(rocYear, month, 28), title: "家庭生活費", kind: .expense, amount: month <= 6 ? 42_000 : 44_000, category: .living, note: "含日常零花與餐飲"))
            entries.append(CashflowEntry(rocYear: rocYear, month: month, date: d(rocYear, month, 28), title: "大寶生活費", kind: .expense, amount: 20_000, category: .living))
            entries.append(CashflowEntry(rocYear: rocYear, month: month, date: d(rocYear, month, 28), title: "二寶生活費", kind: .expense, amount: 15_000, category: .living))
        }

        // Seasonal, Dividend, Investment, Education & Tax items
        entries.append(contentsOf: [
            CashflowEntry(rocYear: rocYear, month: 1, date: d(rocYear, 1, 18), title: "00919 季配息", kind: .dividend, amount: 68_000, category: .other, note: "現金股利入帳"),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 10), title: "年終獎金", kind: .income, amount: 1_650_000, category: .other, note: "年度獎金"),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 10), title: "年終預扣稅金 (5%)", kind: .expense, amount: 82_500, category: .tax),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 10), title: "二代健保補充保費 (2.11%)", kind: .expense, amount: 34_815, category: .tax),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 12), title: "過年紅包", kind: .expense, amount: 52_000, category: .festival, note: "對應紅包名單"),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 12), title: "春節送禮", kind: .expense, amount: 8_400, category: .festival, note: "對應送禮名單"),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 14), title: "過年採購支出", kind: .expense, amount: 19_800, category: .festival),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 20), title: "ETF 定期加碼投入", kind: .investment, amount: 450_000, category: .other, note: "投入美債與高息 ETF"),
            CashflowEntry(rocYear: rocYear, month: 2, date: d(rocYear, 2, 24), title: "下學期學雜費", kind: .expense, amount: 38_000, category: .education),
            CashflowEntry(rocYear: rocYear, month: 4, date: d(rocYear, 4, 15), title: "美債 ETF 配息", kind: .dividend, amount: 42_000, category: .other),
            CashflowEntry(rocYear: rocYear, month: 5, date: d(rocYear, 5, 18), title: "年度綜合所得稅", kind: .expense, amount: 165_000, category: .tax),
            CashflowEntry(rocYear: rocYear, month: 5, date: d(rocYear, 5, 22), title: "房屋稅合計", kind: .expense, amount: 23_400, category: .tax),
            CashflowEntry(rocYear: rocYear, month: 6, date: d(rocYear, 6, 12), title: "全家保險年繳", kind: .expense, amount: 96_000, category: .insurance),
            CashflowEntry(rocYear: rocYear, month: 7, date: d(rocYear, 7, 16), title: "暑假家族旅遊", kind: .expense, amount: 145_000, category: .travel, note: "日本五天四夜"),
            CashflowEntry(rocYear: rocYear, month: 7, date: d(rocYear, 7, 20), title: "00919 季配息", kind: .dividend, amount: 72_000, category: .other),
            CashflowEntry(rocYear: rocYear, month: 9, date: d(rocYear, 9, 8), title: "上學期學雜費", kind: .expense, amount: 39_500, category: .education),
            CashflowEntry(rocYear: rocYear, month: 10, date: d(rocYear, 10, 15), title: "美債 ETF 配息", kind: .dividend, amount: 45_000, category: .other),
            CashflowEntry(rocYear: rocYear, month: 11, date: d(rocYear, 11, 10), title: "親友借款清償", kind: .expense, amount: 120_000, category: .repayment)
        ])

        // 3. Monthly Allowance (Cash vs Card)
        let cashSamples: [Double] = [28_500, 21_400, 24_200, 18_900, 22_100, 16_500, 19_800, 20_400, 18_200, 21_000, 19_500, 22_000]
        let cardSamples: [Double] = [14_200, 18_600, 19_100, 21_300, 19_400, 22_800, 23_100, 21_900, 20_800, 25_400, 24_000, 23_500]
        let allowances = (1...12).map { m in
            MonthlyAllowance(
                rocYear: rocYear,
                month: m,
                cashAmount: cashSamples[m - 1],
                cardAmount: cardSamples[m - 1],
                note: m <= 10 ? "實際結帳" : "參考預估"
            )
        }

        // 4. Mortgages (Primary + Refinance)
        let loans: [MortgageLoan] = [
            MortgageLoan(
                name: "自住房屋貸款",
                bankName: "範例銀行 A",
                principal: 18_000_000,
                year1Rate: 0.0206,
                year2Rate: 0.0218,
                year3PlusRate: 0.0235,
                totalMonths: 360,
                graceMonths: 24,
                startDate: cal.date(from: DateComponents(year: 2021, month: 6, day: 15)) ?? Date(),
                passbookBalance: 92_000,
                pendingTransfer: 0,
                extraPrepayments: [
                    LoanExtraPrepayment(periodNumber: 26, amount: 500_000, note: "年終提前還本"),
                    LoanExtraPrepayment(periodNumber: 38, amount: 400_000, note: "提前降本金")
                ],
                note: "每月 15 日自動扣款"
            ),
            MortgageLoan(
                name: "房屋增貸額度",
                bankName: "範例銀行 B",
                principal: 4_500_000,
                year1Rate: 0.0242,
                year2Rate: 0.0242,
                year3PlusRate: 0.0265,
                totalMonths: 300,
                graceMonths: 0,
                startDate: cal.date(from: DateComponents(year: 2024, month: 7, day: 13)) ?? Date(),
                passbookBalance: 12_500,
                pendingTransfer: 0,
                extraPrepayments: [],
                note: "每月 13 日扣款（餘額不足提醒示範）"
            )
        ]

        // 5. ETF Portfolio
        let etfs: [ETFHolding] = [
            ETFHolding(
                ticker: "00795B",
                name: "中信美國公債20年",
                ownerLabel: "配偶投資帳戶",
                shares: 10_000,
                averageCost: 29.60,
                totalCost: 296_400,
                currentPrice: 28.40,
                breakEvenPrice: 29.80,
                purchaseDate: d(114, 2, 15),
                dividends: [
                    ETFDividendRecord(date: d(114, 5, 20), shares: 10_000, dividendPerShare: 0.38, actualAmount: 3_800, note: "季配息入帳"),
                    ETFDividendRecord(date: d(114, 8, 20), shares: 10_000, dividendPerShare: 0.36, actualAmount: 3_600, note: "季配息入帳"),
                    ETFDividendRecord(date: d(114, 11, 20), shares: 10_000, dividendPerShare: 0.35, actualAmount: 3_500, note: "季配息入帳"),
                    ETFDividendRecord(date: d(115, 2, 20), shares: 10_000, dividendPerShare: 0.33, actualAmount: 3_300, isEstimate: true, note: "預估配息")
                ],
                note: "長天期美債領息配置"
            ),
            ETFHolding(
                ticker: "00919",
                name: "群益台灣精選高息",
                ownerLabel: "家庭核心帳戶",
                shares: 100_000,
                averageCost: 23.20,
                totalCost: 2_323_300,
                currentPrice: 24.80,
                breakEvenPrice: 23.35,
                purchaseDate: d(114, 3, 10),
                dividends: [
                    ETFDividendRecord(date: d(115, 1, 18), shares: 100_000, dividendPerShare: 0.68, actualAmount: 68_000, note: "Q1 配息"),
                    ETFDividendRecord(date: d(115, 7, 20), shares: 100_000, dividendPerShare: 0.72, actualAmount: 72_000, note: "Q3 配息")
                ],
                note: "季配高股息現金流"
            )
        ]

        // 6. Special Lists (紅包 / 春節送禮 / 過年支出 / 補憑證)
        let specialLists: [SpecialList] = [
            SpecialList(
                rocYear: rocYear,
                title: "115 年度春節紅包名單",
                kind: .redEnvelope,
                items: [
                    SpecialListItem(name: "父母長輩", quantity: 2, unitPrice: 12_000, isCompleted: true, note: "各一包"),
                    SpecialListItem(name: "配偶", quantity: 1, unitPrice: 16_000, isCompleted: true),
                    SpecialListItem(name: "家中晚輩", quantity: 4, unitPrice: 2_000, isCompleted: true),
                    SpecialListItem(name: "親友小孩", quantity: 2, unitPrice: 2_000, isCompleted: false, note: "初二拜年")
                ]
            ),
            SpecialList(
                rocYear: rocYear,
                title: "115 年度春節送禮名單",
                kind: .springGift,
                items: [
                    SpecialListItem(name: "娘家與親戚", itemDetail: "堅果禮盒", quantity: 8, unitPrice: 420, isCompleted: true),
                    SpecialListItem(name: "老師與教練", itemDetail: "手工蛋捲禮盒", quantity: 6, unitPrice: 420, isCompleted: true),
                    SpecialListItem(name: "好友與鄰居", itemDetail: "茶葉禮盒", quantity: 6, unitPrice: 420, isCompleted: false, note: "預留 2 盒備用")
                ]
            ),
            SpecialList(
                rocYear: rocYear,
                title: "115 過年採購與聚餐",
                kind: .newYearExpense,
                items: [
                    SpecialListItem(name: "賣場年菜與食材", quantity: 1, unitPrice: 9_800, isCompleted: true),
                    SpecialListItem(name: "拜拜水果與金紙", quantity: 1, unitPrice: 2_400, isCompleted: true),
                    SpecialListItem(name: "除夕與初二家族聚餐", quantity: 1, unitPrice: 7_600, isCompleted: true)
                ]
            ),
            SpecialList(
                rocYear: rocYear,
                title: "116 年度補憑證追蹤",
                kind: .voucherReimburse,
                targetAmount: 55_000,
                items: [
                    SpecialListItem(name: "無線耳機", quantity: 2, unitPrice: 6_990, date: d(115, 1, 17), isCompleted: true),
                    SpecialListItem(name: "手機升級", quantity: 1, unitPrice: 22_300, date: d(115, 1, 22), isCompleted: true),
                    SpecialListItem(name: "循環扇與吸塵器", quantity: 1, unitPrice: 5_698, date: d(115, 3, 5), isCompleted: true)
                ]
            )
        ]

        // 7. Tax Estimate, Bonus History, Retirement Plan
        let taxInput = TaxEstimateInput.defaultFor(rocYear: nextYear)

        let bonuses: [YearEndBonusRecord] = [
            YearEndBonusRecord(rocYear: 110, date: d(110, 2, 8), grossAmount: 980_000),
            YearEndBonusRecord(rocYear: 111, date: d(111, 1, 28), grossAmount: 1_250_000),
            YearEndBonusRecord(rocYear: 112, date: d(112, 1, 19), grossAmount: 1_480_000),
            YearEndBonusRecord(rocYear: 113, date: d(113, 2, 6), grossAmount: 1_920_000),
            YearEndBonusRecord(rocYear: 114, date: d(114, 1, 24), grossAmount: 1_780_000),
            YearEndBonusRecord(rocYear: 115, date: d(115, 2, 10), grossAmount: 1_650_000, note: "本年度實際發放")
        ]

        let retirement = RetirementPlanInput.defaultPlan()

        return HouseholdSnapshot(
            version: 1,
            exportedAt: Date(),
            selectedROCYear: rocYear,
            entries: entries,
            assumptions: assumptions,
            allowances: allowances,
            loans: loans,
            etfs: etfs,
            specialLists: specialLists,
            taxEstimate: taxInput,
            bonusHistory: bonuses,
            retirementPlan: retirement
        )
    }

    static func makeEmptySnapshot() -> HouseholdSnapshot {
        let currentROC = ROCCalendar.rocYear()
        return HouseholdSnapshot(
            version: 1,
            exportedAt: Date(),
            selectedROCYear: currentROC,
            entries: [],
            assumptions: [AnnualAssumptions.defaultFor(rocYear: currentROC)],
            allowances: (1...12).map { MonthlyAllowance(rocYear: currentROC, month: $0, cashAmount: 0, cardAmount: 0) },
            loans: [],
            etfs: [],
            specialLists: [],
            taxEstimate: TaxEstimateInput.defaultFor(rocYear: currentROC + 1),
            bonusHistory: [],
            retirementPlan: RetirementPlanInput.defaultPlan()
        )
    }
}
