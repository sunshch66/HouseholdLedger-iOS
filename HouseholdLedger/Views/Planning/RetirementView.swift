import SwiftUI
import Charts

struct RetirementView: View {
    @Environment(HouseholdStore.self) private var store

    private var estimate: RetirementEstimateResult {
        FinancialCalculators.calculateRetirement(input: store.retirementPlan)
    }

    var body: some View {
        @Bindable var bindableStore = store

        Form {
            Section("\(store.retirementPlan.targetRetirementAge) 歲退休請領試算摘要") {
                VStack(spacing: 10) {
                    HStack {
                        Text("預估退休合併月領")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(Formatters.twd(estimate.combinedMonthlyEstimate))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color(hex: "#059669"))
                            .monospacedDigit()
                    }
                    Divider()
                    kv("建議退休日（生日月底）", Formatters.shortDate(estimate.retirementDate))
                    kv("屆退勞保總年資", "\(String(format: "%.2f", estimate.laborInsuranceYearsAtRetirement)) 年")
                    kv("勞保年金 A 式 / B 式", "\(Formatters.twd(estimate.formulaAMonthly)) / \(Formatters.twd(estimate.formulaBMonthly))")
                    kv("勞保年金擇優月領", Formatters.twd(estimate.bestLaborPensionMonthly))
                    kv("勞退新制屆退累積總額", Formatters.twd(estimate.newSystemTotalAtRetirement))
                    kv("新制 15 年分期概估月領", Formatters.twd(estimate.newSystemMonthly15Years))
                    kv("勞退舊制結清試算", Formatters.twd(estimate.oldSystemSettlementAtRetirement))
                }
                .padding(.vertical, 4)
            }

            if !estimate.yearlyProjections.isEmpty {
                Section("勞退新制資產成長曲線") {
                    Chart(estimate.yearlyProjections) { row in
                        AreaMark(
                            x: .value("西元年", "\(row.year)"),
                            y: .value("新制總計", row.newSystemTotal)
                        )
                        .foregroundStyle(Color(hex: "#059669").opacity(0.22))

                        LineMark(
                            x: .value("西元年", "\(row.year)"),
                            y: .value("新制總計", row.newSystemTotal)
                        )
                        .foregroundStyle(Color(hex: "#059669"))
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { val in
                            AxisGridLine()
                            if let num = val.as(Double.self) {
                                AxisValueLabel(Formatters.compactTWD(num))
                            }
                        }
                    }
                    .frame(height: 170)
                }
            }

            Section("試算參數設定") {
                DatePicker("出生日期", selection: $bindableStore.retirementPlan.birthDate, displayedComponents: .date)
                DatePicker("勞保起始投保日", selection: $bindableStore.retirementPlan.laborInsuranceStartDate, displayedComponents: .date)
                DatePicker("勞退新制起始日", selection: $bindableStore.retirementPlan.newSystemStartDate, displayedComponents: .date)
                Stepper("預計退休年齡：\(store.retirementPlan.targetRetirementAge) 歲", value: $bindableStore.retirementPlan.targetRetirementAge, in: 55...70)
                numRow("平均月投保薪資", value: $bindableStore.retirementPlan.insuredSalary)
                numRow("勞退提繳工資", value: $bindableStore.retirementPlan.contributionWage)
                numRow("目前月薪（舊制參考）", value: $bindableStore.retirementPlan.currentMonthlySalary)
                numRow("現有雇提本金", value: $bindableStore.retirementPlan.existingEmployerPrincipal)
                numRow("現有自提本金", value: $bindableStore.retirementPlan.existingSelfPrincipal)
                numRow("現有累計收益（雇提）", value: $bindableStore.retirementPlan.existingEmployerReturn)
                HStack {
                    Text("預期年化報酬率 (%)")
                    Spacer()
                    TextField("5.85", value: Binding(
                        get: { store.retirementPlan.expectedAnnualReturnRate * 100 },
                        set: { store.retirementPlan.expectedAnnualReturnRate = $0 / 100.0 }
                    ), format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                }
            }

            Section("逐年累積預估表") {
                ForEach(estimate.yearlyProjections) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(row.year) 年 · \(String(format: "%.1f", row.age)) 歲")
                                .font(.caption.weight(.bold))
                            Text("年資 \(String(format: "%.1f", row.laborInsuranceYears)) 年 · 收益 \(Formatters.compactTWD(row.totalReturn))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Formatters.twd(row.newSystemTotal))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                    }
                }
            }
        }
        .keyboardDoneToolbar()
        .onChange(of: store.retirementPlan) { _, _ in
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
