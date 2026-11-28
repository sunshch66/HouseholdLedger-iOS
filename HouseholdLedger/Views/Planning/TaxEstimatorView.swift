import SwiftUI

struct TaxEstimatorView: View {
    @Environment(HouseholdStore.self) private var store

    private var result: TaxEstimateResult {
        FinancialCalculators.calculateTaiwanTax(input: store.taxEstimate)
    }

    private var totalLoanAnnualInterest: Double {
        store.loans.reduce(0) { $0 + FinancialCalculators.calculateLoanMetrics(loan: $1).annualInterestForTax }
    }

    var body: some View {
        @Bindable var bindableStore = store

        Form {
            Section("預估應納稅額摘要（民國 \(store.taxEstimate.rocYear) 年申報）") {
                VStack(spacing: 10) {
                    HStack {
                        Text("預估應補／應退綜所稅")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(Formatters.twd(result.finalPayableTax))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(result.finalPayableTax > 0 ? Color(hex: "#E11D48") : Color(hex: "#059669"))
                            .monospacedDigit()
                    }
                    Divider()
                    kv("綜合所得淨額", Formatters.twd(result.netAssessableIncome))
                    kv("適用稅率 / 累進差額", "\(Formatters.percent(result.taxRate, digits: 0)) / \(Formatters.twd(result.progressiveDifference))")
                    kv("自動採用扣除方式", "\(result.adoptedDeductionType)扣除（\(Formatters.twd(result.adoptedDeductionAmount))）")
                    kv("可列舉房貸利息（扣儲蓄後）", Formatters.twd(result.deductibleMortgageInterest))
                    kv("股利分離課稅 (28%)", Formatters.twd(result.dividendSeparateTax))
                    kv("減：年終獎金已預扣 (5%)", "-\(Formatters.twd(result.withheldBonusTax))")
                    kv("房屋稅預估合計", Formatters.twd(result.totalHouseTax))
                }
                .padding(.vertical, 4)
            }

            Section("年度所得項目") {
                numRow("年終獎金所得", value: $bindableStore.taxEstimate.yearEndBonusIncome)
                numRow("全年固定月薪", value: $bindableStore.taxEstimate.annualMonthlySalary)
                numRow("不休假獎金", value: $bindableStore.taxEstimate.unusedLeaveBonus)
                numRow("銀行存款利息", value: $bindableStore.taxEstimate.interestIncome)
                numRow("租賃淨所得", value: $bindableStore.taxEstimate.rentalNetIncome)
                numRow("營利／其他所得", value: $bindableStore.taxEstimate.businessIncome)
                numRow("分離課稅股利 (28%)", value: $bindableStore.taxEstimate.dividendSeparateIncome)
            }

            Section("免稅額與列舉扣除") {
                Stepper("申報戶免稅人數：\(store.taxEstimate.exemptionCount) 人", value: $bindableStore.taxEstimate.exemptionCount, in: 1...12)
                numRow("每人免稅額", value: $bindableStore.taxEstimate.exemptionPerPerson)
                numRow("薪資特別扣除額", value: $bindableStore.taxEstimate.salarySpecialDeduction)
                numRow("標準扣除額（有配偶）", value: $bindableStore.taxEstimate.standardDeductionMarried)
                numRow("商業保險費", value: $bindableStore.taxEstimate.insuranceDeduction)
                numRow("全民健保費", value: $bindableStore.taxEstimate.healthInsuranceDeduction)
                numRow("醫藥及生育費", value: $bindableStore.taxEstimate.medicalDeduction)
                numRow("自用房貸年利息", value: $bindableStore.taxEstimate.rawMortgageInterest)

                if totalLoanAnnualInterest > 0 {
                    Button {
                        store.taxEstimate.rawMortgageInterest = totalLoanAnnualInterest
                        store.save()
                    } label: {
                        Label("帶入房貸模組估算利息（\(Formatters.twd(totalLoanAnnualInterest))）", systemImage: "arrow.down.doc")
                    }
                }
            }

            Section("房屋稅試算（合計 \(Formatters.twd(result.totalHouseTax))）") {
                ForEach($bindableStore.taxEstimate.properties) { $prop in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(prop.label).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(Formatters.twd(prop.estimatedTax))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                        }
                        HStack {
                            Text("現值 \(Formatters.compactTWD(prop.assessedValue)) · 稅率 \(String(format: "%.1f", prop.taxRatePercent))% · 持分 \(Int(prop.ownershipShare * 100))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .onChange(of: store.taxEstimate) { _, _ in
            store.save()
        }
    }

    private func kv(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(v).font(.caption.weight(.semibold)).monospacedDigit()
        }
    }

    private func numRow(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 120)
        }
    }
}
