import AppKit

@MainActor struct ProtectionIndicator {
    static let backupKey = "protectionIndicatorRestore"
    private static let agent = "com.apple.accessibility.AXVisualSupportAgent"
    private static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(
            "Library/Group Containers/group.com.apple.controlcenter/Library/Preferences",
            isDirectory: true)

    enum Failure: LocalizedError {
        case access, format, conflict, verification, alreadyHidden, recovery

        var errorDescription: String? {
            switch self {
            case .access: "Select the Control Center Preferences folder to change the icon."
            case .format: "This Mac’s menu bar settings have an unfamiliar format."
            case .conflict: "The menu bar settings changed. Please try again."
            case .verification: "macOS did not confirm the change to menu bar settings."
            case .alreadyHidden: "Both settings are already off outside Limitless."
            case .recovery:
                "Restoration is incomplete. Keep Limitless installed and turn this switch off again."
            }
        }
    }

    enum Setting {
        case activity, icon

        var key: String {
            self == .activity ? "AppAuthorizationRecords" : "trackedApplications"
        }

        @MainActor var domain: String {
            self == .activity
                ? "com.apple.liveactivitiesd"
                : folder.appendingPathComponent("group.com.apple.controlcenter").path
        }

        @MainActor func read() throws -> NSObject? {
            guard
                CFPreferencesSynchronize(
                    domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            else { throw Failure.verification }
            let value =
                CFPreferencesCopyValue(
                    key as CFString, domain as CFString, kCFPreferencesCurrentUser,
                    kCFPreferencesAnyHost
                ) as? NSObject
            let file =
                self == .icon
                ? URL(fileURLWithPath: domain + ".plist")
                : FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/Preferences/\(domain).plist")
            return try verified(value, file: file)
        }

        func verified(_ value: NSObject?, file: URL) throws -> NSObject? {
            do {
                let disk = try NSDictionary(contentsOf: file, error: ())
                guard disk[key] as? NSObject == value else { throw Failure.verification }
                return value
            } catch CocoaError.fileReadNoSuchFile where self == .activity && value == nil {
                return nil
            } catch {
                throw Failure.verification
            }
        }

        @MainActor func write(_ value: NSObject?) {
            CFPreferencesSetValue(
                key as CFString, value, domain as CFString, kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost)
        }
    }

    private struct Backup: Codable {
        enum Activity: Codable { case unchanged, absentKey, absentAgent, enabled, enabledBoolean }
        enum Icon: Codable { case unchanged, inserting, absent, allowed }
        let activity: Activity
        let icon: Icon
    }

    let preferences: UserDefaults
    var read: (Setting) throws -> NSObject? = { try $0.read() }
    var write: (Setting, NSObject?) throws -> Void = { $0.write($1) }

    func apply(restoring: Bool) async throws {
        let folder = Self.folder
        let file = folder.appendingPathComponent("group.com.apple.controlcenter.plist")
        var scope: URL?
        defer { scope?.stopAccessingSecurityScopedResource() }
        if (try? FileHandle(forReadingFrom: file)) == nil {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.directoryURL = folder
            panel.prompt = "Allow"
            panel.message =
                "Select the Preferences folder in group.com.apple.controlcenter to change the Protection Override icon."
            guard panel.runModal() == .OK else { throw CocoaError(.userCancelled) }
            guard let url = panel.url,
                url.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path
            else { throw Failure.access }
            if url.startAccessingSecurityScopedResource() { scope = url }
            guard (try? FileHandle(forReadingFrom: file)) != nil else { throw Failure.access }
        }
        if restoring {
            try await restore()
        } else {
            try await hide()
        }
    }

    private func replace(
        _ setting: Setting, _ original: NSObject?, with value: NSObject?,
        saving backup: Backup? = nil
    ) async throws {
        guard try read(setting) == original else { throw Failure.conflict }
        if let backup {
            let data = try PropertyListEncoder().encode(backup)
            preferences.set(data, forKey: Self.backupKey)
            guard preferences.synchronize(), preferences.data(forKey: Self.backupKey) == data
            else { throw Failure.recovery }
        }
        try write(setting, value)
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        while true {
            let observed: NSObject?
            do {
                observed = try read(setting)
            } catch Failure.verification where ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(200))
                continue
            }
            guard observed == value else { throw Failure.verification }
            return
        }
    }

    private func activities() throws -> [String: Any]? {
        guard let raw = try read(.activity) else { return nil }
        guard let values = raw as? [String: Any] else { throw Failure.format }
        return values
    }

    func hide() async throws {
        guard preferences.object(forKey: Self.backupKey) == nil else { throw Failure.recovery }
        let records = try activities()
        let original: Backup.Activity
        if let value = records?[Self.agent] {
            guard let number = value as? NSNumber, number == 0 || number == 1 else {
                throw Failure.format
            }
            if number == 0 {
                original = .unchanged
            } else {
                original = CFGetTypeID(number) == CFBooleanGetTypeID() ? .enabledBoolean : .enabled
            }
        } else {
            original = records == nil ? .absentKey : .absentAgent
        }
        var list = try IconList(read(.icon))
        let icon: Backup.Icon = list.allowed.map { $0 ? .allowed : .unchanged } ?? .absent
        guard original != .unchanged || icon != .unchanged else { throw Failure.alreadyHidden }
        do {
            if original != .unchanged {
                var updated = records ?? [:]
                updated[Self.agent] = 0
                try await replace(
                    .activity, records as NSDictionary?, with: updated as NSDictionary,
                    saving: Backup(activity: original, icon: .unchanged))
            }
            if icon == .absent {
                try await replace(
                    .icon, list.data, with: list.updating(true),
                    saving: Backup(activity: original, icon: .inserting))
                try await Task.sleep(for: .milliseconds(300))
                list = try IconList(read(.icon))
                guard list.allowed == true else { throw Failure.conflict }
            }
            if icon != .unchanged {
                try await replace(
                    .icon, list.data, with: list.updating(false),
                    saving: Backup(activity: original, icon: icon))
            }
        } catch {
            if preferences.object(forKey: Self.backupKey) != nil {
                do { try await restore() } catch { throw Failure.recovery }
            }
            throw error
        }
    }

    func refreshAfterUnlock() async throws {
        guard let data = preferences.data(forKey: Self.backupKey),
            let backup = try? PropertyListDecoder().decode(Backup.self, from: data),
            backup.icon == .absent || backup.icon == .allowed,
            let activity = try activities()?[Self.agent] as? NSNumber, activity == 0
        else { return }
        let list = try IconList(read(.icon))
        guard list.allowed == false else { return }
        let shown = try list.updating(true)
        try await replace(.icon, list.data, with: shown)
        try? await Task.sleep(for: .milliseconds(300))
        try await replace(.icon, shown, with: list.data)
    }

    func restore() async throws {
        guard let data = preferences.data(forKey: Self.backupKey),
            let backup = try? PropertyListDecoder().decode(Backup.self, from: data)
        else { throw Failure.recovery }
        if backup.activity != .unchanged, let records = try activities(),
            let current = records[Self.agent] as? NSNumber, current == 0,
            CFGetTypeID(current) != CFBooleanGetTypeID()
        {
            var updated = records
            switch backup.activity {
            case .enabled: updated[Self.agent] = 1
            case .enabledBoolean: updated[Self.agent] = true
            case .absentKey, .absentAgent: updated.removeValue(forKey: Self.agent)
            case .unchanged: break
            }
            try await replace(
                .activity, records as NSDictionary,
                with: updated.isEmpty && backup.activity == .absentKey
                    ? nil : updated as NSDictionary)
        }
        if backup.icon != .unchanged {
            var list = try IconList(read(.icon))
            var remove = backup.icon == .inserting
            if !remove, list.allowed == false {
                remove = backup.icon == .absent && list.isCreatedEntry
                try await replace(
                    .icon, list.data, with: list.updating(true),
                    saving: remove ? Backup(activity: .unchanged, icon: .inserting) : nil)
                if remove {
                    try await Task.sleep(for: .milliseconds(300))
                    list = try IconList(read(.icon))
                }
            }
            if remove, list.allowed == true, list.isCreatedEntry {
                try await replace(.icon, list.data, with: list.updating(nil))
            }
        }
        preferences.removeObject(forKey: Self.backupKey)
        guard preferences.synchronize() else { throw Failure.recovery }
    }

    @MainActor private struct IconList {
        static let location = ["bundle": ["_0": agent]]
        let data: NSData
        let entries: [Any]
        let index: Int?
        let allowed: Bool?

        init(_ value: NSObject?) throws {
            guard let data = value as? NSData,
                let entries = try? PropertyListSerialization.propertyList(
                    from: data as Data, format: nil) as? [Any], entries.count.isMultiple(of: 2)
            else { throw Failure.format }
            self.data = data
            self.entries = entries
            var match: Int?
            var flag: Bool?
            for i in stride(from: 0, to: entries.count, by: 2) {
                guard let key = entries[i] as? [String: Any],
                    let record = entries[i + 1] as? [String: Any]
                else { throw Failure.format }
                let id = (key["bundle"] as? [String: Any])?["_0"] as? String
                let location = record["location"] as? NSDictionary
                guard id == agent || location == Self.location as NSDictionary else { continue }
                guard match == nil, key as NSDictionary == Self.location as NSDictionary,
                    record["location"] == nil || location == Self.location as NSDictionary,
                    let allowed = record["isAllowed"] as? NSNumber,
                    CFGetTypeID(allowed) == CFBooleanGetTypeID()
                else { throw Failure.format }
                match = i
                flag = allowed.boolValue
            }
            index = match
            allowed = flag
        }

        private static func record(_ allowed: Bool) -> [String: Any] {
            ["location": location, "menuItemLocations": [location], "isAllowed": allowed]
        }

        var isCreatedEntry: Bool {
            guard let index, let allowed else { return false }
            return entries[index + 1] as? NSDictionary == Self.record(allowed) as NSDictionary
        }

        func updating(_ allowed: Bool?) throws -> NSData {
            var copy = entries
            if let index, var record = entries[index + 1] as? [String: Any] {
                if let allowed {
                    record["isAllowed"] = allowed
                    copy[index + 1] = record
                } else {
                    copy.removeSubrange(index...index + 1)
                }
            } else if let allowed {
                copy.append(Self.location)
                copy.append(Self.record(allowed))
            }
            return try PropertyListSerialization.data(
                fromPropertyList: copy, format: .binary, options: 0) as NSData
        }
    }
}
