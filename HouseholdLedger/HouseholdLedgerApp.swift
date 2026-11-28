import SwiftUI

@main
struct HouseholdLedgerApp: App {
    @State private var store = HouseholdStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .preferredColorScheme(store.themePreference.colorScheme)
        }
    }
}
