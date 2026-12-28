//  LaunchAtLogin.swift
//  NotchVoice
//
//  Created by Michael Duong on 10/28/26.

import Foundation
import Observation

/// The Launch at login switch. It covers every login item that opens this app's own path, not only the one
/// `SMAppService` knows: replacing the app in place under a new bundle id leaves the old id's item opening it.
@MainActor
@Observable
final class LaunchAtLogin {
    private(set) var isEnabled = false
    private let items: any LoginItems
    private let appPath: String

    init(items: any LoginItems = SystemLoginItems(), appURL: URL = Bundle.main.bundleURL) {
        self.items = items
        appPath = Self.path(of: appURL)
        refresh()
    }

    /// Reads the current state and changes nothing: a leftover item can be a login start someone still wants.
    func refresh() {
        isEnabled = items.mainAppIsEnabled || !itemsOpeningThisApp.isEmpty
    }

    func set(_ enabled: Bool) {
        if enabled {
            attempt(items.registerMainApp)
        } else {
            // Fails when only an earlier bundle id is registered; its item still has to go.
            attempt(items.unregisterMainApp)
            itemsOpeningThisApp.forEach { attempt($0.remove) }
        }
        refresh()
    }

    private var itemsOpeningThisApp: [LoginItem] {
        items.all().filter { $0.url.map(Self.path) == appPath }
    }

    private func attempt(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            Log.app.error("Launch at login change failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func path(of url: URL) -> String {
        url.resolvingSymlinksInPath().path
    }
}
