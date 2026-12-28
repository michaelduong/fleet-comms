//  LaunchAtLogin.swift
//  NotchVoice
//
//  Created by Michael Duong on 10/28/26.

import Foundation
import Observation

@MainActor
@Observable
final class LaunchAtLogin {
    private(set) var isEnabled = false
    private let items: any LoginItems

    init(items: any LoginItems = SystemLoginItems(), appURL: URL = Bundle.main.bundleURL) {
        self.items = items
        refresh()
    }

    func refresh() {
        isEnabled = items.mainAppIsEnabled
    }

    func set(_ enabled: Bool) {
        do {
            if enabled {
                try items.registerMainApp()
            } else {
                try items.unregisterMainApp()
            }
        } catch {
            Log.app.error("Launch at login change failed: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
    }
}
