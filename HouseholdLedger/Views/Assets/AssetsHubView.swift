import SwiftUI

struct AssetsHubView: View {
    @State private var segment = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("資產負債", selection: $segment) {
                    Text("房貸與增貸").tag(0)
                    Text("ETF 持股與配息").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                if segment == 0 {
                    LoansView()
                } else {
                    ETFPortfolioView()
                }
            }
            .navigationTitle(segment == 0 ? "房貸與攤還試算" : "ETF 投資與配息")
        }
    }
}
