//
//  ContentView.swift
//  Untitled9
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI
import SwiftData

/// The tabs of the app, kept in the settings store so a screen elsewhere can send the user to one.
enum AppTab: Int {
    case purchases
    case insights
    case search
    case settings

    static let defaultsKey = "returnClockSelectedTab"

    /// Moves the app to this tab, from a screen that opens something belonging to it.
    static func select(_ tab: AppTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: defaultsKey)
    }
}

struct ContentView: View {
    private typealias Tab = AppTab

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(AppTab.defaultsKey) private var selection: Tab = .purchases

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem {
                    Label("Purchases", systemImage: "alarm")
                }
                .tag(Tab.purchases)

            InsightsView()
                .tabItem {
                    Label("Insights", systemImage: "chart.pie")
                }
                .tag(Tab.insights)

            SearchView()
                .tabItem {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .tag(Tab.search)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(Tab.settings)
        }
        // The Home Screen widget opens "returnclock://home", so a tap on it lands on the deadlines.
        .onOpenURL { url in
            guard url.scheme == "returnclock", url.host == "home" else { return }
            selection = .purchases
        }
        // The digest counts the deadlines of the week it lands in, so it is scheduled again from the
        // purchases as they are now each time the app comes back to the front.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refreshWeeklyDigest()
        }
    }

    /// Reschedules the digest from the stored purchases, so its counts follow what the user added, edited
    /// or deleted since it was last scheduled. Nothing happens while the digest is off.
    private func refreshWeeklyDigest() {
        guard WeeklyDigestSetting.isEnabled else { return }
        let purchases = (try? modelContext.fetch(FetchDescriptor<Purchase>())) ?? []
        Task {
            await NotificationManager.scheduleWeeklyDigest(for: purchases)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Purchase.self, inMemory: true)
}
