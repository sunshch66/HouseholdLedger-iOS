import SwiftUI

struct PlanningHubView: View {
    @State private var segment = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("理財試算工具", selection: $segment) {
                    Text("綜所稅／房屋稅").tag(0)
                    Text("歷年年終").tag(1)
                    Text("勞保勞退").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                switch segment {
                case 0:
                    TaxEstimatorView()
                case 1:
                    BonusHistoryView()
                default:
                    RetirementView()
                }
            }
            .navigationTitle(titleForSegment)
        }
    }

    private var titleForSegment: String {
        switch segment {
        case 0: return "台灣繳稅預估"
        case 1: return "歷年年終統計"
        default: return "勞工退休金試算"
        }
    }
}
