//
//  Untitled9App.swift
//  Untitled9
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI
import SwiftData

@main
struct Untitled9App: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: Purchase.self)
    }
}
