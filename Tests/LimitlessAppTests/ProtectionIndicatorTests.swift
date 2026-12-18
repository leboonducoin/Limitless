import Foundation
import Testing

@testable import LimitlessApp

@MainActor private final class IndicatorFixture {
    let suite = "Limitless-indicator-\(UUID().uuidString)"
    let agent = "com.apple.accessibility.AXVisualSupportAgent"
    lazy var key = ["bundle": ["_0": agent]]
    lazy var preferences = UserDefaults(suiteName: suite)!
    var values: [ProtectionIndicator.Setting: NSObject] = [:]
    var writes: [ProtectionIndicator.Setting] = []

    var indicator: ProtectionIndicator {
        ProtectionIndicator(
            preferences: preferences, read: { self.values[$0] },
            write: { key, value in
                self.writes.append(key)
                self.values[key] = value
            })
    }

    func setList(_ list: [Any]) throws {
        values[.icon] =
            try PropertyListSerialization.data(
                fromPropertyList: list, format: .binary, options: 0) as NSData
    }

    func list() throws -> [Any] {
        let data = try #require(values[.icon] as? Data)
        return try #require(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [Any])
    }

    var hasBackup: Bool { preferences.data(forKey: ProtectionIndicator.backupKey) != nil }

    func cleanUp() { preferences.removePersistentDomain(forName: suite) }
}

@MainActor @Test func indicatorPreservesUnrelatedRecordsAndRestoresAfterRelaunch() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    let other: [Any] = [["bundle": ["_0": "other"]], ["isAllowed": true, "custom": 9]]
    try f.setList(other)
    try await f.indicator.hide()
    #expect(f.hasBackup)
    #expect(f.values[.activity] == [f.agent: 0] as NSDictionary)
    #expect(f.writes == [.activity, .icon, .icon])
    let list = try f.list()
    #expect(Array(list.prefix(2)) as NSArray == other as NSArray)
    #expect(list[2] as? NSDictionary == f.key as NSDictionary)
    #expect((list[3] as? NSDictionary)?["isAllowed"] as? Bool == false)
    f.values[.activity] = [f.agent: 0, "music": 1] as NSDictionary
    let later: [Any] = [["bundle": ["_0": "new"]], ["isAllowed": false]]
    try f.setList(list + later)
    try await f.indicator.restore()
    #expect(!f.hasBackup)
    #expect(f.values[.activity] == ["music": 1] as NSDictionary)
    #expect(try f.list() as NSArray == (other + later) as NSArray)
}

@MainActor @Test func indicatorRestoresOnlyOwnedChanges() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    f.values[.activity] = [f.agent: 0] as NSDictionary
    try f.setList([f.key, ["isAllowed": true, "custom": 5]])
    try await f.indicator.hide()
    #expect(f.writes == [.icon])
    #expect(try f.list() as NSArray == [f.key, ["isAllowed": false, "custom": 5]] as NSArray)
    try f.setList([f.key, ["isAllowed": false, "custom": 7]])
    try await f.indicator.restore()
    #expect(try f.list() as NSArray == [f.key, ["isAllowed": true, "custom": 7]] as NSArray)
    #expect(f.values[.activity] == [f.agent: 0] as NSDictionary)
    f.values[.activity] = [f.agent: true] as NSDictionary
    try f.setList([f.key, ["isAllowed": false]])
    try await f.indicator.hide()
    try await f.indicator.restore()
    #expect(f.writes == [.icon, .icon, .activity, .activity])
    let restored = try #require((f.values[.activity] as? NSDictionary)?[f.agent] as? NSNumber)
    #expect(CFGetTypeID(restored) == CFBooleanGetTypeID() && restored.boolValue)
}

@MainActor @Test func indicatorRejectsUnknownOrAmbiguousPreferencesBeforeWriting() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    let entry: [Any] = [f.key, ["isAllowed": true]]
    for invalid in [[f.key] as [Any], entry + entry, [f.key, ["isAllowed": "no"]]] {
        try f.setList(invalid)
        await #expect(throws: ProtectionIndicator.Failure.format) { try await f.indicator.hide() }
    }
    try f.setList(entry)
    f.values[.activity] = [f.agent: "bad"] as NSDictionary
    await #expect(throws: ProtectionIndicator.Failure.format) { try await f.indicator.hide() }
    f.values[.activity] = [f.agent: 0] as NSDictionary
    try f.setList([f.key, ["isAllowed": false]])
    await #expect(throws: ProtectionIndicator.Failure.alreadyHidden) {
        try await f.indicator.hide()
    }
    #expect(f.writes.isEmpty && !f.hasBackup)
}

@MainActor @Test func indicatorDetectsSilentRejectionAndRetainsFailedRecovery() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    try f.setList([f.key, ["isAllowed": true]])
    var blocked = f.indicator
    blocked.write = { key, value in
        if key == .activity { f.values[key] = value }
    }
    await #expect(throws: ProtectionIndicator.Failure.verification) { try await blocked.hide() }
    #expect(f.values[.activity] == nil && !f.hasBackup)
    try await f.indicator.hide()
    await #expect(throws: ProtectionIndicator.Failure.verification) { try await blocked.restore() }
    #expect(f.hasBackup)
    try await f.indicator.restore()
    #expect(!f.hasBackup)
    #expect(try f.list() as NSArray == [f.key, ["isAllowed": true]] as NSArray)
}

@MainActor @Test func indicatorWaitsForDiskWithoutRepeatingWrites() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    try f.setList([f.key, ["isAllowed": true]])
    var delayed = f.indicator
    var pending: ProtectionIndicator.Setting?
    delayed.write = { key, value in
        f.writes.append(key)
        f.values[key] = value
        pending = key
    }
    delayed.read = { key in
        if pending == key {
            pending = nil
            throw ProtectionIndicator.Failure.verification
        }
        return f.values[key]
    }
    try await delayed.hide()
    #expect(f.hasBackup)
    try await delayed.restore()
    #expect(!f.hasBackup)
    #expect(f.writes == [.activity, .icon, .activity, .icon])
}

@MainActor @Test func indicatorDoesNotTakeOwnershipOfAConcurrentChange() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    try f.setList([f.key, ["isAllowed": true]])
    var racing = f.indicator
    var reads = 0
    racing.read = { setting in
        if setting == .activity {
            reads += 1
            if reads == 2 { f.values[.activity] = [f.agent: 0] as NSDictionary }
        }
        return f.values[setting]
    }
    await #expect(throws: ProtectionIndicator.Failure.conflict) { try await racing.hide() }
    #expect(f.values[.activity] == [f.agent: 0] as NSDictionary)
    #expect(f.writes.isEmpty && !f.hasBackup)
}

@MainActor @Test func indicatorLeavesLaterUserChoicesAlone() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    try f.setList([])
    try await f.indicator.hide()
    var changed = try f.list()
    var record = try #require(changed[1] as? [String: Any])
    record["isAllowed"] = true
    changed[1] = record
    try f.setList(changed)
    f.values[.activity] = [f.agent: 1] as NSDictionary
    f.writes = []
    try await f.indicator.restore()
    #expect(f.writes.isEmpty && !f.hasBackup)
    #expect(try f.list() as NSArray == changed as NSArray)
    #expect(f.values[.activity] == [f.agent: 1] as NSDictionary)
}

@MainActor @Test func unlockRefreshesTheOwnedIconWithoutReplacingItsBackup() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    let other: [Any] = [["bundle": ["_0": "other"]], ["isAllowed": true, "custom": 9]]
    try f.setList(other)
    try await f.indicator.hide()
    let saved = f.preferences.data(forKey: ProtectionIndicator.backupKey)
    let hidden = f.values[.icon]
    var visible = true
    var refresh = f.indicator
    f.writes = []
    refresh.write = { key, value in
        let changed = value != f.values[key]
        f.values[key] = value
        f.writes.append(key)
        if changed, key == .icon {
            let record = try #require(f.list().last as? [String: Any])
            visible = try #require(record["isAllowed"] as? Bool)
        }
    }
    try await refresh.refreshAfterUnlock()
    #expect(!visible)
    #expect(f.values[.icon] == hidden)
    #expect(f.writes == [.icon, .icon])
    #expect(f.preferences.data(forKey: ProtectionIndicator.backupKey) == saved)
    try await f.indicator.restore()
    #expect(try f.list() as NSArray == other as NSArray)
    #expect(!f.hasBackup)
}

@MainActor @Test func unlockSkipsUnownedOrExternallyChangedSettings() async throws {
    let f = IndicatorFixture()
    defer { f.cleanUp() }
    try f.setList([f.key, ["isAllowed": false]])
    try await f.indicator.refreshAfterUnlock()
    #expect(f.writes.isEmpty)
    try await f.indicator.hide()
    f.writes = []
    try await f.indicator.refreshAfterUnlock()
    #expect(f.writes.isEmpty)
    try await f.indicator.restore()
    try f.setList([f.key, ["isAllowed": true]])
    try await f.indicator.hide()
    f.writes = []
    try f.setList([f.key, ["isAllowed": true]])
    try await f.indicator.refreshAfterUnlock()
    try f.setList([f.key, ["isAllowed": false]])
    f.values[.activity] = [f.agent: 1] as NSDictionary
    try await f.indicator.refreshAfterUnlock()
    #expect(f.writes.isEmpty && f.hasBackup)
}

@Test func indicatorChecksDiskIndependentlyOfCachedPreferences() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let activity = ProtectionIndicator.Setting.activity
    let icon = ProtectionIndicator.Setting.icon
    #expect(try activity.verified(nil, file: file) == nil)
    #expect(throws: ProtectionIndicator.Failure.verification) { try icon.verified(nil, file: file) }
    let bytes = Data([1, 2, 3]) as NSData
    try (["trackedApplications": bytes] as NSDictionary).write(to: file)
    #expect(try icon.verified(bytes, file: file) == bytes)
    #expect(throws: ProtectionIndicator.Failure.verification) {
        try icon.verified(Data([3, 2]) as NSData, file: file)
    }
}
