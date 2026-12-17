import LimitlessCore
import LimitlessSystem
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    private var batteryInput = SwiftUI.State<String>(wrappedValue: "")
    private var hotspotName = SwiftUI.State<String>(wrappedValue: "")
    private var hotspotPassword = SwiftUI.State<String>(wrappedValue: "")
    private var hotspotExpanded = SwiftUI.State<Bool>(wrappedValue: false)
    private var confirmingCLIMigration = SwiftUI.State<Bool>(wrappedValue: false)
    private var confirmingIndicator = SwiftUI.State<Bool>(wrappedValue: false)
    @FocusState private var batteryFocused: Bool

    private static let batteryFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.allowsFloats = false
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    init(model: AppModel) {
        self.model = model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.showsPowerControls {
                Text("Session").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Picker("Menu bar", selection: $model.menuBarStyle) {
                    ForEach(MenuBarStyle.allCases, id: \.self) { style in
                        Text(style.label).tag(style)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Picker("Favorite duration", selection: $model.favoriteMinutes) {
                        ForEach(SessionEnd.presetMinutes, id: \.self) { minutes in
                            Text(minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h").tag(minutes)
                        }
                    }
                    Text("⌘-click to start or add 15 min.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Toggle(
                    "Session notifications",
                    isOn: Binding(
                        get: { model.sessionNotifications },
                        set: { enabled in Task { await model.setSessionNotifications(enabled) } }))
                Divider()
                Text("Power").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Group {
                    if model.showsPowerSource {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Power source")
                            Picker("", selection: $model.draft.mode) {
                                ForEach(PowerMode.allCases, id: \.self) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("Power source")
                        }
                    }
                    Toggle("Keep display awake", isOn: $model.draft.keepsDisplayAwake)
                        .help("Keep the screen available for work that needs the desktop.")
                    Toggle("Mute audio when the display sleeps", isOn: $model.muteWhenScreenSleeps)
                    if model.showsBatteryLimit {
                        HStack {
                            Text("Battery reserved limit")
                            Spacer()
                            HStack(spacing: 2) {
                                TextField("Percent", text: batteryInput.projectedValue)
                                    .textFieldStyle(.roundedBorder)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 44)
                                    .accessibilityLabel("Battery reserved limit, percent")
                                    .focused($batteryFocused)
                                    .onSubmit { applyBatteryInput() }
                                    .onChange(of: batteryInput.wrappedValue) { previous, input in
                                        guard !input.isEmpty else { return }
                                        batteryInput.wrappedValue =
                                            Self.batteryFloor(from: input)
                                            .flatMap {
                                                Self.batteryFormatter.string(
                                                    from: NSNumber(value: $0))
                                            }
                                            ?? previous
                                    }
                                    .onChange(of: batteryFocused) {
                                        if !batteryFocused { applyBatteryInput() }
                                    }
                                    .onChange(of: model.draft.batteryFloor, initial: true) {
                                        batteryInput.wrappedValue =
                                            Self.batteryFormatter.string(
                                                from: NSNumber(value: model.draft.batteryFloor))
                                            ?? ""
                                    }
                                    .onDisappear { applyBatteryInput() }
                                Stepper(
                                    "Battery reserved limit", value: $model.draft.batteryFloor,
                                    in: UserPolicy.batteryFloorRange, step: 1
                                )
                                .labelsHidden().fixedSize()
                                .accessibilityValue("\(model.draft.batteryFloor)%")
                            }
                            Text("%")
                        }
                        .monospacedDigit()
                        if model.draft.batteryFloor == 0 {
                            Label(
                                "Battery protection is off", systemImage: "exclamationmark.triangle"
                            )
                            .font(.caption)
                        }
                    }
                    if model.stopChoice == .process {
                        Toggle("Session time limit", isOn: $model.draft.limitsDuration)
                        if model.draft.limitsDuration {
                            HStack {
                                Text("Maximum minutes")
                                TextField(
                                    "Minutes", value: $model.draft.maximumMinutes, format: .number
                                )
                                .textFieldStyle(.roundedBorder).accessibilityLabel(
                                    "Maximum minutes"
                                )
                                .frame(width: 90)
                            }
                        }
                    }
                }.disabled(!model.canEditPowerPolicy)
                if model.showsLidControls {
                    Divider()
                    Text("Closed lid").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Toggle("Mute audio with the lid closed", isOn: $model.muteWithClosedLid)
                        .help("Applies only when no external display is connected.")
                }
                Divider()
                Text("Network").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Button {
                    hotspotExpanded.wrappedValue.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(
                            systemName: hotspotExpanded.wrappedValue
                                ? "chevron.down" : "chevron.right"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                        .accessibilityHidden(true)
                        Text("iPhone hotspot")
                    }
                    .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(hotspotExpanded.wrappedValue ? "Expanded" : "Collapsed")
                if hotspotExpanded.wrappedValue {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(
                            "Join if the network drops",
                            isOn: Binding(
                                get: { model.hotspotEnabled },
                                set: { enabled in Task { await model.setHotspotEnabled(enabled) } })
                        )
                        .disabled(
                            !model.hotspotConfigured || model.hotspotChanging || model.isPreview)
                        if model.hotspotWithdrawalPending {
                            Text(
                                model.hotspotChanging
                                    ? "Finishing the last hotspot attempt…"
                                    : "Hotspot fallback is paused. Unlock Keychain to finish."
                            )
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(
                            "Connect to your iPhone hotspot to save it. Fallback starts after 30 seconds offline during a session."
                        )
                        .font(.caption).foregroundStyle(.secondary)
                        TextField("Hotspot name", text: hotspotName.projectedValue)
                        SecureField("Hotspot password", text: hotspotPassword.projectedValue)
                        HStack {
                            Button("Save hotspot") {
                                if model.saveHotspot(
                                    name: hotspotName.wrappedValue,
                                    password: hotspotPassword.wrappedValue)
                                {
                                    hotspotName.wrappedValue = ""
                                    hotspotPassword.wrappedValue = ""
                                }
                            }
                            .disabled(
                                model.isPreview || model.hotspotChanging
                                    || hotspotName.wrappedValue.isEmpty
                                    || hotspotPassword.wrappedValue.isEmpty)
                            Button("Forget hotspot") { Task { await model.forgetHotspot() } }
                                .disabled(model.isPreview || model.hotspotChanging)
                        }
                    }
                    .onDisappear { hotspotPassword.wrappedValue = "" }
                }
                Divider()
                Text("Terminal & agents").font(.caption.weight(.semibold)).foregroundStyle(
                    .secondary)
                HStack {
                    Toggle(
                        "Allow CLI & AI tasks",
                        isOn: Binding(
                            get: { model.status?.policy.allowsAutomation ?? false },
                            set: { enabled in Task { await model.setAutomation(enabled) } })
                    )
                    .disabled(
                        !model.canEditPowerPolicy || model.busy
                            || (model.cliMigrationRequired
                                && model.status?.policy.allowsAutomation != true)
                    )
                    Link(
                        destination: URL(
                            string:
                                "https://github.com/leboonducoin/Limitless/blob/main/docs/cli.md#ai-agent-setup"
                        )!
                    ) {
                        Image(systemName: "questionmark.circle")
                    }
                    .accessibilityLabel("Set up CLI and AI integration")
                    .help("Set up CLI and AI integration")
                }
                if model.cliMigrationRequired {
                    Button("Migrate CLI & agent hooks…") {
                        confirmingCLIMigration.wrappedValue = true
                    }
                    .disabled(!model.canEditPowerPolicy || model.busy)
                    .alert(
                        "Migrate CLI & agent hooks?",
                        isPresented: confirmingCLIMigration.projectedValue
                    ) {
                        Button("Cancel", role: .cancel) {}
                        Button("Migrate and enable") {
                            Task { await model.setAutomation(true, migrateLegacy: true) }
                        }
                    } message: {
                        Text(
                            "Quit your agents and pause scripts that use Limitless. Keep them stopped until migration finishes in this account. Repeat in each account that uses the integration."
                        )
                    }
                }
            }
            if model.showsSudoTouchID || model.showsIndicator {
                Divider()
                Text("Administration").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            if model.showsSudoTouchID {
                Toggle(
                    "Touch ID for sudo",
                    isOn: Binding(
                        get: {
                            model.status?.sudoTouchID == .enabled
                                || model.status?.sudoTouchID == .external
                        },
                        set: { enabled in
                            if enabled || model.status?.sudoTouchID == .external {
                                model.pendingSudoTouchID = enabled
                            } else {
                                Task { await model.setSudoTouchID(false) }
                            }
                        })
                )
                .disabled(
                    (!model.canControl && !model.isPreview) || model.busy || model.sudoTouchIDBusy
                        || model.status?.sudoTouchID == .unavailable
                )
                .help("Use Touch ID for sudo commands on this Mac.")
                .alert(
                    model.pendingSudoTouchID == false
                        ? "Disable Touch ID for sudo?" : "Enable Touch ID for sudo?",
                    isPresented: Binding(
                        get: { model.pendingSudoTouchID != nil },
                        set: { if !$0 { model.pendingSudoTouchID = nil } }),
                    presenting: model.pendingSudoTouchID
                ) { enabled in
                    Button(enabled ? "Enable" : "Disable", role: enabled ? nil : .destructive) {
                        Task { await model.setSudoTouchID(enabled) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { enabled in
                    Text(
                        enabled
                            ? "Applies to sudo commands across this Mac. Your password remains available."
                            : "This setting was enabled outside Limitless. Sudo commands across this Mac will require your password instead."
                    )
                }
            }
            if let message = model.sudoTouchIDMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Label {
                        Text(message).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                    if model.sudoTouchIDNeedsPermission {
                        Button("Open Full Disk Access") { model.openPrivacySettings() }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.72, green: 0.32, blue: 0))
                            .disabled(model.busy)
                    }
                }
            }
            if model.showsIndicator { indicatorControls }
            if model.showsPowerControls || model.showsIndicator { Divider() }
            Text("App").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Toggle(
                "Launch at login",
                isOn: Binding(
                    get: { model.loginStatus == .enabled },
                    set: { enabled in Task { await model.setLaunchAtLogin(enabled) } })
            )
            .disabled(
                (!model.trustedBuild && !model.isPreview) || model.busy || model.removalComplete)
            if model.loginStatus == .requiresApproval {
                Button("Approve in System Settings") { model.openLoginSettings() }.disabled(
                    model.isPreview)
            }
            if model.showsPowerControls {
                HStack {
                    Toggle(
                        "Automatic updates",
                        isOn: Binding(
                            get: { model.automaticUpdates },
                            set: { model.setAutomaticUpdates($0) })
                    )
                    .disabled((!model.trustedBuild && !model.isPreview) || model.updating)
                    if let update = model.availableUpdate, model.showsUpdateButton {
                        Button("Update") { model.requestUpdate() }
                            .help("Install Limitless \(update.version)")
                            .disabled(!model.canInstallAvailableUpdate())
                    }
                }
            }
            if model.needsManualUpdate {
                Link("Download update", destination: GitHubUpdate.releasesPage)
            }
            if let message = model.updateMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            Button("Copy diagnostic") { model.copyDiagnostic() }
                .disabled(model.isPreview)
        }
        .font(.callout).toggleStyle(.switch).controlSize(.small)
    }

    private var indicatorControls: some View {
        Toggle(
            "Hide Protection Override icon",
            isOn: Binding(
                get: {
                    model.indicatorBusy ? !model.canRestoreIndicator : model.canRestoreIndicator
                },
                set: { hide in
                    if hide {
                        confirmingIndicator.wrappedValue = true
                    } else {
                        Task { await model.changeIndicator(restoring: true) }
                    }
                })
        )
        .disabled(!model.canChangeIndicator)
        .alert(
            "Hide the Protection Override indicator?",
            isPresented: confirmingIndicator.projectedValue
        ) {
            Button("Cancel", role: .cancel) {}
            Button("Hide", role: .destructive) {
                Task { await model.changeIndicator(restoring: false) }
            }
        } message: {
            Text(
                "You’ll lose the menu bar warning when apps control this Mac, even after quitting Limitless. This changes two undocumented display settings for your account. App permissions stay the same. Restore the indicator here at any time."
            )
        }
        .alert(
            "Protection Override icon",
            isPresented: Binding(
                get: { model.indicatorMessage != nil },
                set: { if !$0 { model.indicatorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.indicatorMessage ?? "")
        }
    }

    private func applyBatteryInput() {
        if let value = Self.batteryFloor(from: batteryInput.wrappedValue) {
            model.draft.batteryFloor = value
        }
        batteryInput.wrappedValue =
            Self.batteryFormatter.string(
                from: NSNumber(value: model.draft.batteryFloor)) ?? ""
    }

    static func batteryFloor(from text: String) -> Int? {
        guard !text.isEmpty,
            text.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) })
        else { return nil }
        var value = 0
        for digit in text {
            guard let number = digit.wholeNumberValue else { return nil }
            value = min(UserPolicy.batteryFloorRange.upperBound, value * 10 + number)
        }
        return value
    }
}
