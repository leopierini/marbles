import ServiceManagement

/// Whether the app opens at login, as registered with the system for this app bundle.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ on: Bool) throws {
        if requiresApproval { return }
        if on {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static var requiresApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
