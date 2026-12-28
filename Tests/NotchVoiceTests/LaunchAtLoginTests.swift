//  LaunchAtLoginTests.swift
//  NotchVoice
//
//  Created by Michael Duong on 12/28/26.

import AppKit
@testable import NotchVoice
import Testing

/// Bug: with Launch at login off, the app still opened at login, through an item an earlier bundle id
/// had registered for the same path.
@MainActor
struct LaunchAtLoginTests {
    private let app = URL(fileURLWithPath: "/Users/someone/Applications/Fleet Comms.app", isDirectory: true)
    private let otherCopy = URL(fileURLWithPath: "/Applications/Fleet Comms.app", isDirectory: true)

    @Test func leftoverItemForThisAppShowsAsOnAndTurningOffRemovesOnlyIt() {
        let items = LeftoverLoginItems([app, nil, otherCopy])
        let launchAtLogin = LaunchAtLogin(items: items, appURL: app)
        #expect(launchAtLogin.isEnabled)
        #expect(items.urls == [app, nil, otherCopy], "Reading the setting must not change login items")

        launchAtLogin.set(false)
        #expect(!launchAtLogin.isEnabled)
        #expect(items.urls == [nil, otherCopy])
    }

    @Test func settingsFollowItemsChangedOutsideTheApp() async throws {
        let name = "NotchVoice.launchAtLogin.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("", forKey: AppSettings.Key.firstmateHome)
        let settings = AppSettings(defaults: defaults)
        let model = AppModel(settings: settings)
        let items = LeftoverLoginItems([])
        let launchAtLogin = LaunchAtLogin(items: items, appURL: app)
        let controller = SettingsWindowController(dependencies: SettingsDependencies(
            settings: settings, model: model, library: ModelLibrary(root: FileManager.default.temporaryDirectory),
            launchAtLogin: launchAtLogin, developer: DeveloperActions(model: model), showOnboarding: {}
        ))
        items.urls = [app]
        controller.show(.general)
        defer { controller.window?.close() }
        #expect(launchAtLogin.isEnabled)

        // The window stays open on another section while the item is removed in System Settings, then the app is active
        // again.
        controller.navigation.section = .about
        try await Task.sleep(for: .milliseconds(100))
        items.urls = []
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        #expect(!launchAtLogin.isEnabled)
    }
}

/// What macOS reports after the app at a path was replaced by one with a new bundle id: the running app has
/// no registration of its own, so unregistering fails, while the old item stays in the list.
private final class LeftoverLoginItems: LoginItems {
    var urls: [URL?]
    let mainAppIsEnabled = false

    init(_ urls: [URL?]) {
        self.urls = urls
    }

    func registerMainApp() throws {}

    func unregisterMainApp() throws {
        // As recorded from SMAppService on macOS 27.2.
        throw NSError(domain: "SMAppServiceErrorDomain", code: 1)
    }

    func all() -> [LoginItem] {
        urls.map { url in
            LoginItem(url: url) { self.urls.removeAll { $0 == url } }
        }
    }
}
