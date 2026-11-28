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
            Section("民國 \(store.taxEstimate.rocYear) 年度稅費總覽") {
                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("全年度預估總稅負")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("綜所稅＋股利稅＋房屋稅＋地價稅")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Formatters.twd(result.grandTotalAnnualTaxes))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color(hex: "#E11D48"))
                            .monospacedDigit()
                    }
                    Divider()
                    kv("綜所稅應補（5月申報，已扣年終預扣）", Formatters.twd(result.incomeTaxPayableWithoutDividend))
                    kv("股利稅（自動擇優）", Formatters.twd(result.recommendedDividendTax))
                    HStack {
                        Text("  └ 合併計稅 vs 分開 28%")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(result.dividendRecommendation)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: "#059669"))
                    }
                    kv("房屋稅合計（5月繳納）", Formatters.twd(result.totalHouseTax))
                    kv("地價稅合計（11月繳納）", Formatters.twd(result.totalLandTax))
                }
                .padding(.vertical, 4)
            }

            Section("綜所稅計算明細") {
                kv("綜合所得淨額", Formatters.twd(result.netAssessableIncome))
                kv("適用邊際稅率 / 累進差額", "\(Formatters.percent(result.taxRate, digits: 0)) / \(Formatters.twd(result.progressiveDifference))")
                kv("自動採用扣除方式", "\(result.adoptedDeductionType)扣除（\(Formatters.twd(result.adoptedDeductionAmount))）")
                kv("可列舉房貸利息（扣儲蓄特扣後）", Formatters.twd(result.deductibleMortgageInterest))
                kv("應納稅額總計（預扣前）", Formatters.twd(result.regularTaxBeforeCredits))
                kv("減：年終獎金已預扣 (5%)", "-\(Formatters.twd(result.withheldBonusTax))")
                kv("股利合併計稅 / 分開計稅", "\(Formatters.twd(result.dividendMergedTax)) / \(Formatters.twd(result.dividendSeparateTax))")
            }

            Section("年度所得項目") {
                numRow("年終獎金所得", value: $bindableStore.taxEstimate.yearEndBonusIncome)
                numRow("全年固定月薪", value: $bindableStore.taxEstimate.annualMonthlySalary)
                numRow("不休假獎金", value: $bindableStore.taxEstimate.unusedLeaveBonus)
                numRow("銀行存款利息", value: $bindableStore.taxEstimate.interestIncome)
                numRow("租賃淨所得", value: $bindableStore.taxEstimate.rentalNetIncome)
                numRow("營利／其他所得", value: $bindableStore.taxEstimate.businessIncome)
                numRow("應稅股利金額", value: $bindableStore.taxEstimate.dividendSeparateIncome)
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
                        Text("現值 \(Formatters.compactTWD(prop.assessedValue)) · 稅率 \(String(format: "%.1f", prop.taxRatePercent))% · 持分 \(Int(prop.ownershipShare * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("地價稅試算（合計 \(Formatters.twd(result.totalLandTax))）") {
                if store.taxEstimate.landParcels.isEmpty {
                    Text("尚無土地資料").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(store.taxEstimate.landParcels) { parcel in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(parcel.ownerLabel) · \(parcel.usageType)")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(Formatters.twd(parcel.estimatedTax))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                            }
                            Text("面積 \(String(format: "%.2f", parcel.areaSquareMeters)) ㎡ · 地價 \(Formatters.twd(parcel.assessedLandValue)) · 稅率 \(String(format: "%.1f", parcel.taxRatePercent))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .keyboardDoneToolbar()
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
