import SwiftUI

struct ContentView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = 0
    @State private var showBackupSheet = false

    var body: some View {
        Group {
            if store.userRole.isChild {
                ChildModeRootView()
            } else {
                TabView(selection: $selectedTab) {
                    OverviewView(
                        onOpenSettings: { showBackupSheet = true },
                        onJumpToLedger: { selectedTab = 1 },
                        onJumpToLoans: { selectedTab = 2 }
                    )
                    .tabItem {
                        Label("總覽", systemImage: "chart.pie.fill")
                    }
                    .tag(0)

                    LedgerHubView(onOpenSettings: { showBackupSheet = true })
                        .tabItem {
                            Label("帳本與零花", systemImage: "list.bullet.rectangle.portrait.fill")
                        }
                        .tag(1)

                    AssetsHubView()
                        .tabItem {
                            Label("房貸與投資", systemImage: "building.2.fill")
                        }
                        .tag(2)

                    SpecialListsView()
                        .tabItem {
                            Label("專項清單", systemImage: "gift.fill")
                        }
                        .tag(3)

                    PlanningHubView()
                        .tabItem {
                            Label("稅務與退休", systemImage: "doc.text.magnifyingglass")
                        }
                        .tag(4)
                }
                .sheet(isPresented: $showBackupSheet) {
                    BackupSettingsView()
                }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await store.refreshFamilyCloudSync() }
            }
        }
        .task {
            await store.familySync.registerRealtimeSubscription(actingAs: store.userRole)
            await store.refreshFamilyCloudSync()
        }
    }
}
