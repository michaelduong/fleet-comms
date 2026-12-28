//  LoginItems.swift
//  NotchVoice
//
//  Created by Michael Duong on 12/28/26.

@preconcurrency import CoreServices
import Foundation
import ServiceManagement

/// One entry in the user's list of apps to open at login.
struct LoginItem {
    /// Where the entry leads now, or nil when it leads nowhere.
    let url: URL?
    let remove: () throws -> Void
}

/// This app's own login registration, and every login item macOS keeps for the user.
@MainActor
protocol LoginItems {
    var mainAppIsEnabled: Bool { get }
    func registerMainApp() throws
    func unregisterMainApp() throws
    func all() -> [LoginItem]
}

/// `SMAppService` reaches only an item registered under the running app's bundle id. The deprecated shared
/// file list is the only API that also shows, and removes, an item an earlier bundle id left behind.
struct SystemLoginItems: LoginItems {
    var mainAppIsEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func registerMainApp() throws {
        try SMAppService.mainApp.register()
    }

    func unregisterMainApp() throws {
        try SMAppService.mainApp.unregister()
    }

    func all() -> [LoginItem] {
        let session = kLSSharedFileListSessionLoginItems.takeUnretainedValue()
        guard let list = LSSharedFileListCreate(nil, session, nil)?.takeRetainedValue(),
              let items = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem]
        else {
            // The switch then falls back to what SMAppService reports for this bundle id.
            Log.app.error("The login item list could not be read")
            return []
        }
        let quietly = LSSharedFileListResolutionFlags(
            kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes
        )
        return items.map { item in
            LoginItem(url: LSSharedFileListItemCopyResolvedURL(item, quietly, nil)?.takeRetainedValue() as URL?) {
                let status = LSSharedFileListItemRemove(list, item)
                if status != noErr {
                    throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
                }
            }
        }
    }
}
