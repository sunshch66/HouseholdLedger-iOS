import Foundation

// MARK: - Monthly & Annual Cashflow Aggregation

struct MonthlyCashflowSummary: Identifiable, Hashable {
    var id: Int { month }
    let month: Int
    let income: Double
    let expense: Double
    let netBalance: Double
    let dividend: Double
    let investment: Double
    let cumulativeCashAfterInvestment: Double
}

struct CategoryExpenseBreakdown: Identifiable, Hashable {
    var id: String { category.rawValue }
    let category: ExpenseCategory
    let amount: Double
    let percentage: Double
    let count: Int
}

enum FinancialCalculators {

    // MARK: 1. Annual 12-Month Cashflow Summary — Single-pass O(N) (對應 116「月度摘要」)

    static func monthlySummaries(
        entries: [CashflowEntry],
        rocYear: Int,
        openingCashBalance: Double
    ) -> [MonthlyCashflowSummary] {
        var inc = Array(repeating: 0.0, count: 13)
        var exp = Array(repeating: 0.0, count: 13)
        var div = Array(repeating: 0.0, count: 13)
        var inv = Array(repeating: 0.0, count: 13)

        for item in entries where item.rocYear == rocYear {
            let m = item.month
            guard m >= 1 && m <= 12 else { continue }
            switch item.kind {
            case .income: inc[m] += item.amount
            case .expense: exp[m] += item.amount
            case .dividend: div[m] += item.amount
            case .investment: inv[m] += item.amount
            }
        }

        var runningCash = openingCashBalance
        var summaries: [MonthlyCashflowSummary] = []
        summaries.reserveCapacity(12)

        for month in 1...12 {
            let mInc = inc[month].rounded()
            let mExp = exp[month].rounded()
            let mDiv = div[month].rounded()
            let mInv = inv[month].rounded()
            let net = (mInc - mExp).rounded()
            runningCash = (runningCash + net - mInv).rounded()

            summaries.append(MonthlyCashflowSummary(
                month: month,
                income: mInc,
                expense: mExp,
                netBalance: net,
                dividend: mDiv,
                investment: mInv,
                cumulativeCashAfterInvestment: runningCash
            ))
        }
        return summaries
    }

    static func expenseBreakdown(entries: [CashflowEntry], rocYear: Int, month: Int? = nil) -> [CategoryExpenseBreakdown] {
        let filtered = entries.filter { entry in
            entry.rocYear == rocYear
                && entry.kind == .expense
                && (month == nil || entry.month == month)
        }
        let grandTotal = filtered.reduce(0) { $0 + $1.amount }
        var grouped: [ExpenseCategory: (Double, Int)] = [:]
        for item in filtered {
            let current = grouped[item.category] ?? (0, 0)
            grouped[item.category] = (current.0 + item.amount, current.1 + 1)
        }

        return grouped
            .map { category, stats in
                CategoryExpenseBreakdown(
                    category: category,
                    amount: stats.0.rounded(),
                    percentage: grandTotal > 0 ? stats.0 / grandTotal : 0,
                    count: stats.1
                )
            }
            .sorted { $0.amount > $1.amount }
    }

    // MARK: 2. Mortgage Amortization Engine (對應 貸款明細 / 三信增貸)

    static func calculateLoanMetrics(loan: MortgageLoan, asOf referenceDate: Date = Date()) -> LoanSummaryMetrics {
        let cal = Calendar.current
        let totalMonths = max(1, loan.totalMonths)
        let graceMonths = max(0, min(loan.graceMonths, totalMonths - 1))
        let prepayMap = Dictionary(grouping: loan.extraPrepayments, by: { $0.periodNumber })
            .mapValues { $0.reduce(0) { $0 + $1.amount } }

        var remaining = max(0, loan.principal)
        var schedule: [LoanAmortizationRow] = []
        schedule.reserveCapacity(totalMonths)

        var totalInterest: Double = 0
        var totalRepayment: Double = 0

        let sortedRates = loan.rateHistory.sorted { $0.fromPeriod < $1.fromPeriod }

        for period in 1...totalMonths {
            if remaining <= 0.5 { break }

            let paymentDate = cal.date(byAdding: .month, value: period - 1, to: loan.startDate) ?? loan.startDate
            let annualRate: Double
            if let matched = sortedRates.last(where: { $0.fromPeriod <= period }) {
                annualRate = matched.annualRate
            } else if period <= 12 {
                annualRate = loan.year1Rate
            } else if period <= 24 {
                annualRate = loan.year2Rate
            } else {
                annualRate = loan.year3PlusRate
            }

            let monthlyRate = annualRate / 12.0
            let interest = (remaining * monthlyRate)
            let principalPaid: Double

            if period <= graceMonths {
                principalPaid = 0
            } else {
                let remainingPeriods = max(1, totalMonths - period + 1)
                if monthlyRate == 0 {
                    principalPaid = remaining / Double(remainingPeriods)
                } else {
                    let factor = pow(1 + monthlyRate, Double(remainingPeriods))
                    let pmt = remaining * (monthlyRate * factor) / (factor - 1)
                    principalPaid = min(remaining, max(0, pmt - interest))
                }
            }

            let extra = min(max(0, remaining - principalPaid), prepayMap[period] ?? 0)
            let newBalance = max(0, remaining - principalPaid - extra)
            let totalPay = principalPaid + interest

            totalInterest += interest
            totalRepayment += totalPay + extra

            schedule.append(LoanAmortizationRow(
                period: period,
                paymentDate: paymentDate,
                annualRate: annualRate,
                principalPaid: principalPaid.rounded(),
                interestPaid: interest.rounded(),
                totalPayment: totalPay.rounded(),
                extraPrincipal: extra.rounded(),
                remainingBalance: newBalance.rounded()
            ))

            remaining = newBalance
        }

        // Determine current period closest to referenceDate
        let currentRow = schedule.first(where: { $0.paymentDate >= referenceDate })
            ?? schedule.last
            ?? LoanAmortizationRow(
                period: 1,
                paymentDate: loan.startDate,
                annualRate: loan.year1Rate,
                principalPaid: 0,
                interestPaid: 0,
                totalPayment: 0,
                extraPrincipal: 0,
                remainingBalance: loan.principal
            )

        // Annual interest paid in reference calendar year (useful for Taiwan tax mortgage deduction!)
        let refYear = cal.component(.year, from: referenceDate)
        let annualInterestForTax = schedule
            .filter { cal.component(.year, from: $0.paymentDate) == refYear }
            .reduce(0) { $0 + $1.interestPaid }

        let passbookNet = (loan.passbookBalance + loan.pendingTransfer - currentRow.totalPayment).rounded()

        return LoanSummaryMetrics(
            currentPeriod: currentRow.period,
            currentRate: currentRow.annualRate,
            currentMonthlyPayment: currentRow.totalPayment,
            currentPrincipalPaid: currentRow.principalPaid,
            currentInterestPaid: currentRow.interestPaid,
            currentRemainingBalance: currentRow.remainingBalance,
            totalInterest: totalInterest.rounded(),
            totalRepayment: totalRepayment.rounded(),
            averageMonthlyInterest: (totalInterest / Double(max(1, schedule.count))).rounded(),
            annualInterestForTax: annualInterestForTax.rounded(),
            lastPaymentDate: schedule.last?.paymentDate ?? loan.startDate,
            passbookNetAfterDue: passbookNet,
            schedule: schedule
        )
    }

    // MARK: 3. Taiwan Income Tax + House Tax Calculator (對應 116繳稅預估)

    static func calculateTaiwanTax(input: TaxEstimateInput) -> TaxEstimateResult {
        // 總所得（扣除薪資特別扣除額）
        let grossIncome = (
            input.yearEndBonusIncome
            + input.annualMonthlySalary
            + input.unusedLeaveBonus
            + input.interestIncome
            + input.rentalNetIncome
            + input.businessIncome
            - input.salarySpecialDeduction
        ).rounded()

        let totalExemptions = Double(max(1, input.exemptionCount)) * input.exemptionPerPerson
        // 儲蓄投資特別扣除額上限 270,000
        let savingsDeduction = min(max(0, input.interestIncome), 270_000)
        // 自用住宅購屋借款利息上限 300,000，且須先扣除儲蓄投資特別扣除額
        let deductibleMortgageInterest = max(0, min(input.rawMortgageInterest, 300_000) - savingsDeduction)

        let itemizedTotal = (
            input.insuranceDeduction
            + input.healthInsuranceDeduction
            + input.medicalDeduction
            + deductibleMortgageInterest
        ).rounded()

        let useItemized = itemizedTotal >= input.standardDeductionMarried
        let adoptedDeductionAmount = useItemized ? itemizedTotal : input.standardDeductionMarried
        let adoptedType = useItemized ? "列舉" : "標準"

        let totalDeductionsAndExemptions = totalExemptions + adoptedDeductionAmount + savingsDeduction
        let netIncome = max(0, grossIncome - totalDeductionsAndExemptions).rounded()

        // 116 年度預估綜合所得稅級距（依 Excel 116繳稅預估表）
        let (rate, diff): (Double, Double)
        switch netIncome {
        case ...610_000:
            (rate, diff) = (0.05, 0)
        case 610_001...1_380_000:
            (rate, diff) = (0.12, 42_700)
        case 1_380_001...2_770_000:
            (rate, diff) = (0.20, 153_100)
        case 2_770_001...5_190_000:
            (rate, diff) = (0.30, 430_100)
        default:
            (rate, diff) = (0.40, 949_100)
        }

        let regularTax = max(0, (netIncome * rate - diff)).rounded()
        // 股利合併計稅 vs 分開計稅自動比較（對齊 Excel 116繳稅預估 R66..R68）
        let dividendCredit = min(input.dividendSeparateIncome * 0.085, 80_000)
        let dividendMergedTax = (input.dividendSeparateIncome * rate - dividendCredit).rounded()
        let dividendSeparateTax = (input.dividendSeparateIncome * 0.28).rounded()
        let recommendedDividendTax = min(dividendMergedTax, dividendSeparateTax)
        let dividendDiff = abs(dividendSeparateTax - dividendMergedTax).rounded()
        let dividendRecommendation: String
        if input.dividendSeparateIncome <= 0 {
            dividendRecommendation = "無應稅股利"
        } else if dividendMergedTax <= dividendSeparateTax {
            dividendRecommendation = "建議合併計稅，省 \(Int(dividendDiff)) 元"
        } else {
            dividendRecommendation = "建議分開計稅，省 \(Int(dividendDiff)) 元"
        }

        let withheldBonusTax = (input.yearEndBonusIncome * input.withheldBonusTaxRate).rounded()
        let incomeTaxWithoutDividend = (regularTax - withheldBonusTax).rounded()
        let finalPayable = (incomeTaxWithoutDividend + recommendedDividendTax).rounded()

        let totalHouseTax = input.properties.reduce(0) { $0 + $1.estimatedTax }.rounded()
        let totalLandTax = input.landParcels.reduce(0) { $0 + $1.estimatedTax }.rounded()
        let grandTotal = (max(0, finalPayable) + totalHouseTax + totalLandTax).rounded()

        return TaxEstimateResult(
            grossIncome: grossIncome,
            netAssessableIncome: netIncome,
            totalExemptions: totalExemptions,
            savingsDeduction: savingsDeduction,
            deductibleMortgageInterest: deductibleMortgageInterest,
            itemizedDeductionTotal: itemizedTotal,
            adoptedDeductionType: adoptedType,
            adoptedDeductionAmount: adoptedDeductionAmount,
            taxRate: rate,
            progressiveDifference: diff,
            regularTaxBeforeCredits: regularTax,
            dividendMergedTax: dividendMergedTax,
            dividendSeparateTax: dividendSeparateTax,
            recommendedDividendTax: recommendedDividendTax,
            dividendRecommendation: dividendRecommendation,
            withheldBonusTax: withheldBonusTax,
            incomeTaxPayableWithoutDividend: incomeTaxWithoutDividend,
            finalPayableTax: finalPayable,
            totalHouseTax: totalHouseTax,
            totalLandTax: totalLandTax,
            grandTotalAnnualTaxes: grandTotal
        )
    }

    // MARK: 4. Labor Insurance & Retirement Calculator (對應 勞工退休金)

    static func calculateRetirement(input: RetirementPlanInput, asOf now: Date = Date()) -> RetirementEstimateResult {
        let cal = Calendar.current
        let targetAge = max(55, min(75, input.targetRetirementAge))

        // 目標退休生日當月月底（建議退休日）
        let birthdayAtTarget = cal.date(byAdding: .year, value: targetAge, to: input.birthDate) ?? now
        let startOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: birthdayAtTarget)) ?? birthdayAtTarget
        let retirementDate = cal.date(byAdding: DateComponents(month: 1, day: -1), to: startOfMonth) ?? birthdayAtTarget

        let oldSystemYears = max(0, Double(cal.component(.year, from: input.newSystemStartDate) - cal.component(.year, from: input.laborInsuranceStartDate)))

        func laborInsuranceYears(until date: Date) -> Double {
            let comps = cal.dateComponents([.month, .day], from: input.laborInsuranceStartDate, to: date)
            let rawMonths = max(0, (comps.month ?? 0) + ((comps.day ?? 0) > 0 ? 1 : 0) - input.insuranceBreakMonths)
            return Double(rawMonths) / 12.0
        }

        let nowYear = cal.component(.year, from: now)
        let retireYear = max(nowYear, cal.component(.year, from: retirementDate))

        var employerPrincipal = input.existingEmployerPrincipal
        var selfPrincipal = input.existingSelfPrincipal
        var employerReturn = input.existingEmployerReturn
        var selfReturn = input.existingSelfReturn
        var salary = input.currentMonthlySalary

        let annualEmployerAdd = input.contributionWage * input.employerContributionRate * 12.0
        let annualSelfAdd = input.contributionWage * input.selfContributionRate * 12.0
        let r = input.expectedAnnualReturnRate

        var projections: [RetirementProjectionYear] = []

        for year in nowYear...retireYear {
            let isFirst = (year == nowYear)
            let isLast = (year == retireYear)
            let checkDate: Date
            if isLast {
                checkDate = retirementDate
            } else {
                checkDate = cal.date(from: DateComponents(year: year, month: 12, day: 31)) ?? now
            }

            let ageDays = max(0, checkDate.timeIntervalSince(input.birthDate) / 86_400.0)
            let age = ageDays / 365.0
            let liYears = laborInsuranceYears(until: checkDate)

            if !isFirst {
                let fraction: Double
                if isLast {
                    let monthsInFinalYear = Double(cal.component(.month, from: retirementDate))
                    fraction = max(1.0 / 12.0, monthsInFinalYear / 12.0)
                } else {
                    fraction = 1.0
                }
                salary += input.annualSalaryGrowth * fraction
                let addEmp = annualEmployerAdd * fraction
                let addSelf = annualSelfAdd * fraction

                // 年初餘額複利 + 當年分月投入半期計息（對齊 Excel 勞工退休金公式）
                employerReturn = employerReturn + (employerPrincipal + employerReturn) * r * fraction + addEmp * (r * fraction) / 2.0
                selfReturn = selfReturn + (selfPrincipal + selfReturn) * r * fraction + addSelf * (r * fraction) / 2.0
                employerPrincipal += addEmp
                selfPrincipal += addSelf
            }

            let oldSettlement = (oldSystemYears * salary * 2.0).rounded()
            let totalRet = (employerReturn + selfReturn).rounded()
            let newTotal = (employerPrincipal + selfPrincipal + totalRet).rounded()

            projections.append(RetirementProjectionYear(
                year: year,
                age: (age * 10).rounded() / 10,
                laborInsuranceYears: (liYears * 100).rounded() / 100,
                oldSystemSettlement: oldSettlement,
                employerPrincipal: employerPrincipal.rounded(),
                selfPrincipal: selfPrincipal.rounded(),
                totalReturn: totalRet,
                newSystemTotal: newTotal
            ))
        }

        let finalYears = laborInsuranceYears(until: retirementDate)
        // 勞保年金 A 式與 B 式
        let formulaA = (input.insuredSalary * finalYears * 0.00775 + 3_000).rounded()
        let formulaB = (input.insuredSalary * finalYears * 0.0155).rounded()
        let bestPension = max(formulaA, formulaB)

        let lastProj = projections.last
        let finalNewTotal = lastProj?.newSystemTotal ?? (input.existingEmployerPrincipal + input.existingSelfPrincipal)
        let finalOldSettlement = lastProj?.oldSystemSettlement ?? 0
        // 新制 15 年（180 個月）分期概估月領
        let newSystemMonthly = (finalNewTotal / 180.0).rounded()

        return RetirementEstimateResult(
            retirementDate: retirementDate,
            laborInsuranceYearsAtRetirement: (finalYears * 100).rounded() / 100,
            formulaAMonthly: formulaA,
            formulaBMonthly: formulaB,
            bestLaborPensionMonthly: bestPension,
            oldSystemSettlementAtRetirement: finalOldSettlement,
            newSystemTotalAtRetirement: finalNewTotal,
            newSystemMonthly15Years: newSystemMonthly,
            combinedMonthlyEstimate: (bestPension + newSystemMonthly).rounded(),
            yearlyProjections: projections
        )
    }
}
