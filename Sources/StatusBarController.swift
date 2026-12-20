import AppKit
import Observation
import SwiftUI
import ServiceManagement

// MARK: - Brand colors & extensions

enum AppColors {
    static let brand = Color(red: 0xa0/255.0, green: 0x18/255.0, blue: 0x18/255.0)
    /// Brandbook 6.1: the tint over the panel's own material.
    ///
    /// This was an opaque `white: 0.06` body for a day, painted to imitate the
    /// popover imperator-widget-clock was still getting from an old SDK stamp.
    /// Every Imperator menu bar app draws a MenuBarPanel now, which lays down
    /// the system's `.popover` material, so the tint is what goes over it and
    /// the opaque fill would hide the material the match depends on.
    static let popoverBackground = Color.black.opacity(0.15)
}

// MARK: - Observable wrapper for CRTSettings

class CRTSettingsViewModel: ObservableObject {
    @Published var isActive: Bool
    @Published var intensity: Float
    @Published var scanlineIntensity: Float
    @Published var vignetteIntensity: Float
    @Published var flickerAmount: Float
    @Published var noiseAmount: Float
    @Published var curvatureAmount: Float
    @Published var rgbDarkness: Float
    @Published var rgbColor: Float
    @Published var vhsAmount: Float
    @Published var staticJump: Float
    @Published var sizeScale: Float
    @Published var activePresetName: String?
    @Published var basePresetName: String?
    @Published var basePresetModified = false
    @Published var enabledScreens: Set<UInt32>
    @Published var screens: [(UInt32, String)]
    @Published var userPresets: [PresetData]

    private var suppressSync = false

    init() {
        let s = CRTSettings.shared
        isActive = s.isActive
        intensity = s.intensity
        scanlineIntensity = s.scanlineIntensity
        vignetteIntensity = s.vignetteIntensity
        flickerAmount = s.flickerAmount
        noiseAmount = s.noiseAmount
        curvatureAmount = s.curvatureAmount
        rgbDarkness = s.rgbDarkness
        rgbColor = s.rgbColor
        vhsAmount = s.vhsAmount
        staticJump = s.staticJump
        sizeScale = s.sizeScale
        activePresetName = s.activePresetName
        basePresetName = s.basePresetName
        basePresetModified = s.isBasePresetModified
        enabledScreens = s.enabledScreens
        userPresets = s.userPresets
        screens = NSScreen.screens.map { (CRTSettings.displayID(for: $0), $0.localizedName) }

        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .crtSettingsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(presetsChanged), name: .crtPresetsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func syncToSettings() {
        guard !suppressSync else { return }
        // Each CRTSettings setter posts .crtSettingsChanged synchronously, which would
        // re-enter settingsChanged() and copy stale values back over the edit in flight.
        suppressSync = true
        defer { suppressSync = false }
        let s = CRTSettings.shared
        // Only what changed. Every setter saves and notifies, and each preset
        // value's setter also clears the active preset, so writing all twelve
        // meant the header switch dropped the preset, and one slider event cost
        // twelve notifications and 252 UserDefaults writes.
        func write<T: Equatable>(_ key: ReferenceWritableKeyPath<CRTSettings, T>, _ value: T) {
            if s[keyPath: key] != value { s[keyPath: key] = value }
        }
        write(\.isActive, isActive)
        write(\.intensity, intensity)
        write(\.scanlineIntensity, scanlineIntensity)
        write(\.vignetteIntensity, vignetteIntensity)
        write(\.flickerAmount, flickerAmount)
        write(\.noiseAmount, noiseAmount)
        write(\.curvatureAmount, curvatureAmount)
        write(\.rgbDarkness, rgbDarkness)
        write(\.rgbColor, rgbColor)
        write(\.vhsAmount, vhsAmount)
        write(\.staticJump, staticJump)
        write(\.sizeScale, sizeScale)
        // The notifications suppressed above are also how the presets list
        // learns that an edit took the values off a preset.
        refreshPresetState()
    }

    /// The preset the list marks as current: the exact match, or else the user
    /// preset whose values are being edited.
    var currentPresetName: String? { activePresetName ?? basePresetName }

    private func refreshPresetState() {
        let s = CRTSettings.shared
        activePresetName = s.activePresetName
        basePresetName = s.basePresetName
        basePresetModified = s.isBasePresetModified
    }

    func updateBasePreset() {
        CRTSettings.shared.updateBasePreset()
    }

    func toggleScreen(_ displayID: UInt32) {
        CRTSettings.shared.toggleScreen(displayID)
    }

    func applyPreset(_ preset: PresetData) {
        CRTSettings.shared.applyPreset(preset)
    }

    func savePreset(name: String) {
        CRTSettings.shared.saveCurrentAsPreset(name: name)
    }

    func renamePreset(from old: String, to new: String) -> Bool {
        CRTSettings.shared.renameUserPreset(from: old, to: new)
    }

    func deletePreset(name: String) {
        CRTSettings.shared.deleteUserPreset(name: name)
    }

    func reorderPresets(to names: [String]) {
        CRTSettings.shared.reorderUserPresets(to: names)
    }

    @objc private func settingsChanged() {
        guard !suppressSync else { return }
        let s = CRTSettings.shared
        suppressSync = true
        isActive = s.isActive
        intensity = s.intensity
        scanlineIntensity = s.scanlineIntensity
        vignetteIntensity = s.vignetteIntensity
        flickerAmount = s.flickerAmount
        noiseAmount = s.noiseAmount
        curvatureAmount = s.curvatureAmount
        rgbDarkness = s.rgbDarkness
        rgbColor = s.rgbColor
        vhsAmount = s.vhsAmount
        staticJump = s.staticJump
        sizeScale = s.sizeScale
        enabledScreens = s.enabledScreens
        userPresets = s.userPresets
        refreshPresetState()
        suppressSync = false
    }

    @objc private func presetsChanged() {
        userPresets = CRTSettings.shared.userPresets
        refreshPresetState()
    }

    @objc private func screensChanged() {
        screens = NSScreen.screens.map { (CRTSettings.displayID(for: $0), $0.localizedName) }
        enabledScreens = CRTSettings.shared.enabledScreens
    }
}

// MARK: - SwiftUI Popover Content

struct PopoverContentView: View {
    @EnvironmentObject var vm: CRTSettingsViewModel
    let quitAction: () -> Void
    let aboutAction: () -> Void

    private static let offOpacity = 0.3

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()
            activateRow
            Divider()
            // The panel body: with the switch off, everything between the
            // Activate row and the footer fades as one, at imperator-eq's
            // level. It stays usable, so a look can be set up before the
            // overlay is turned on.
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    toggleSection
                    Divider().padding(.horizontal, 16)
                    slidersSection
                    Divider().padding(.horizontal, 16)
                    screensSection
                    Divider().padding(.horizontal, 16)
                    presetsSection
                }
                Divider()
                UpdatesSection()
            }
            .opacity(vm.isActive ? 1 : Self.offOpacity)
            Divider()
            footerView
        }
        .frame(width: 340)
        .background(AppColors.popoverBackground)
    }

    // MARK: - Header

    /// Drawn once. The header is rebuilt on every settings change and the glyph
    /// never varies.
    private static let headerIcon: NSImage? = {
        guard let path = Bundle.main.pathForImageResource("menubar-icon"),
              let image = NSImage(byReferencingFile: path) else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: 16, height: 16)
        return image
    }()

    private var headerView: some View {
        HStack(spacing: 8) {
            // The app's own menu bar glyph, left of the name, as the other
            // Imperator popover apps do it.
            if let icon = PopoverContentView.headerIcon {
                Image(nsImage: icon)
                    .renderingMode(.template)
                    .foregroundStyle(.white)
                    // Brand book 9.1: the glyph is drawn 1pt inside its 16pt image on each side (measured on a capture);
                    // pulled out so it sits 16pt from the panel edge and 8pt from the
                    // name as drawn.
                    .padding(.horizontal, -1)
            }
            Text("Imperator CRT Overlay")
                .font(.headline)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    /// The on/off switch on its own row under the header, as in imperator-eq:
    /// ACTIVATE at the left, the switch at the right edge.
    private var activateRow: some View {
        HStack {
            Text("ACTIVATE")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Toggle("", isOn: $vm.isActive)
                .toggleStyle(.switch)
                .tint(AppColors.brand)
                // Anchored trailing, not centred. `scaleEffect` shrinks what is
                // drawn but keeps the switch's full layout width, so a centred
                // 0.55 scale leaves empty space between the switch and the
                // padding.
                .scaleEffect(0.55, anchor: .trailing)
                .labelsHidden()
                .onChange(of: vm.isActive) { _ in vm.syncToSettings() }
        }
        // Brandbook 7.2: the scaled switch keeps a 24pt layout height; the row
        // is held to 16pt so the band has the same 12pt gaps as every other.
        .frame(height: 16)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Intensity

    private var toggleSection: some View {
        VStack(spacing: 6) {
            SettingsSlider(label: "Intensity", value: $vm.intensity) { vm.syncToSettings() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Screens

    @State private var screensExpanded = false

    private var screensSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            // No animation, as in imperator-eq: the panel window resizes at once,
            // so animated content slid against it and the whole panel jumped.
            CollapsibleHeader(title: "SCREENS", isExpanded: $screensExpanded)

            if screensExpanded {
                ForEach(vm.screens, id: \.0) { displayID, name in
                    HStack {
                        Text(name)
                            .font(.system(size: 13))   // brandbook 3.2: labels in rows are 13pt
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { vm.enabledScreens.contains(displayID) },
                            set: { _ in vm.toggleScreen(displayID) }
                        ))
                        .toggleStyle(.switch)
                        .tint(AppColors.brand)
                        .scaleEffect(0.55, anchor: .trailing)
                        .labelsHidden()
                    }
                    .frame(height: 16)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Sliders

    private var slidersSection: some View {
        VStack(spacing: 4) {
            SettingsSlider(label: "Scanlines", value: $vm.scanlineIntensity) { vm.syncToSettings() }
            SettingsSlider(label: "Vignette", value: $vm.vignetteIntensity) { vm.syncToSettings() }
            SettingsSlider(label: "Flicker", value: $vm.flickerAmount) { vm.syncToSettings() }
            SettingsSlider(label: "Noise", value: $vm.noiseAmount) { vm.syncToSettings() }
            SettingsSlider(label: "Curvature", value: $vm.curvatureAmount) { vm.syncToSettings() }
            SettingsSlider(label: "RGB Dark", value: $vm.rgbDarkness) { vm.syncToSettings() }
            SettingsSlider(label: "RGB Color", value: $vm.rgbColor) { vm.syncToSettings() }
            SettingsSlider(label: "VHS", value: $vm.vhsAmount) { vm.syncToSettings() }
            SettingsSlider(label: "Static", value: $vm.staticJump) { vm.syncToSettings() }
            SettingsSlider(label: "Size", value: $vm.sizeScale) { vm.syncToSettings() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Presets

    @State private var presetsExpanded = false

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            CollapsibleHeader(title: "PRESETS", detail: vm.currentPresetName, isExpanded: $presetsExpanded)

            if presetsExpanded {
                // Plain rows, no ScrollView, as in imperator-eq. A ScrollView's
                // minimum height is zero, and the panel sizes to its content's
                // minimum, so the list opened with no height at all.
                // The save button is right-aligned above the list, as in
                // imperator-eq. The user's own presets come first, the
                // built-in looks after them.
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Spacer()
                        Button(action: { showSavePresetAlert() }) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10))
                                Text("Save current as new preset")
                                    .font(.caption)
                            }
                        }
                        .buttonStyle(PressedButtonStyle())
                    }

                    // Inset 8pt from the panel edge, so with the row's own 8pt padding
                    // the grip lines up with every other band at 16pt (proposal,
                    // 2026-12-19). The section's 16pt padding would leave it at 24.
                    PresetListView(onRename: { showEditPresetAlert($0) })
                        .padding(.horizontal, -8)
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func showEditPresetAlert(_ current: String) {
        let alert = NSAlert()
        alert.messageText = "Edit Preset"
        alert.informativeText = "Enter a new name for the preset:"
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        textField.stringValue = current
        textField.placeholderString = "Preset name"
        alert.accessoryView = textField
        alert.window.initialFirstResponder = textField

        guard let panel = NSApp.windows.first(where: { $0 is MenuBarPanel && $0.isVisible }) else { return }
        alert.beginSheetModal(for: panel) { response in
            guard response == .alertFirstButtonReturn else { return }
            let name = textField.stringValue.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, name != current else { return }
            if !vm.renamePreset(from: current, to: name) {
                let warn = NSAlert()
                warn.messageText = "Name Taken"
                warn.informativeText = "'\(name)' is already a preset. Choose a different name."
                warn.beginSheetModal(for: panel)
            }
        }
    }

    private func showSavePresetAlert() {
        let alert = NSAlert()
        alert.messageText = "Save Preset"
        alert.informativeText = "Enter a name for the preset:"
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        textField.placeholderString = "Preset name"
        alert.accessoryView = textField
        alert.window.initialFirstResponder = textField

        // A sheet on the panel, not runModal(). The panel floats at .popUpMenu,
        // above the level of an app-modal alert, so a modal alert opened
        // underneath it. A sheet belongs to the panel and shows on top of it,
        // and MenuBarPanel holds back its click-outside and Escape handling
        // while a sheet is attached.
        guard let panel = NSApp.windows.first(where: { $0 is MenuBarPanel && $0.isVisible }) else { return }
        alert.beginSheetModal(for: panel) { response in
            guard response == .alertFirstButtonReturn else { return }
            let name = textField.stringValue.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return }
            if CRTSettings.shared.isBuiltIn(name) {
                let warn = NSAlert()
                warn.messageText = "Reserved Name"
                warn.informativeText = "'\(name)' is a built-in preset. Choose a different name."
                warn.beginSheetModal(for: panel)
                return
            }
            // A user preset with the same name is overwritten.
            vm.savePreset(name: name)
        }
    }

    // MARK: - Footer

    private var footerView: some View {
        HStack {
            LaunchAtLoginToggle()
            Spacer()
            Button(action: aboutAction) {
                Text("About")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
            Button(action: quitAction) {
                Text("Quit")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Preset list with drag to reorder

/// Preset rows you can reorder by dragging, as in imperator-eq: the row you
/// grab lifts and follows the pointer while the others slide out of its way.
/// Only your own presets move, among your own slots; the built-in looks stay
/// where they are below them.
///
/// Positioned rows rather than a List or a drop target, and no ScrollView: the
/// panel sizes to its content's minimum height, so the list states its own.
struct PresetListView: View {
    @EnvironmentObject var vm: CRTSettingsViewModel
    let onRename: (String) -> Void

    /// Display order as preset names. Follows the settings, except while a row
    /// is lifted, when it is the live order the other rows slide into.
    @State private var order: [String] = []
    @State private var lifted: LiftedRow?
    /// Height of one row, measured off a rendered one.
    @State private var rowHeight: CGFloat = 25

    private struct LiftedRow {
        let name: String
        /// Pointer position in the list's coordinate space.
        var pointerY: CGFloat
        /// Pointer minus row centre when lifted, so the row stays where it was
        /// grabbed instead of jumping to centre on the pointer.
        let grab: CGFloat
        let startOrder: [String]
    }

    private struct RowHeightKey: PreferenceKey {
        static var defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = max(value, nextValue())
        }
    }

    private static let space = "presetList"
    private static let rowSpacing: CGFloat = 4
    /// The same settle imperator-eq, imperator-menu-bar-folders and
    /// imperator-dock-folder use, so they all reorder alike.
    private static let settle = Animation.spring(response: 0.32, dampingFraction: 0.8)

    private var pitch: CGFloat { rowHeight + Self.rowSpacing }

    private var storeOrder: [String] {
        vm.userPresets.map(\.name) + CRTSettings.builtInPresets.map(\.name)
    }

    private var rowCount: Int { vm.userPresets.count + CRTSettings.builtInPresets.count }

    private var listHeight: CGFloat {
        max(CGFloat(rowCount) * pitch - Self.rowSpacing, 0)
    }

    private func isBuiltIn(_ name: String) -> Bool { CRTSettings.shared.isBuiltIn(name) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(orderedPresets, id: \.name) { preset in
                    row(preset)
                        .frame(width: geo.size.width)
                        .background(GeometryReader { g in
                            Color.clear.preference(key: RowHeightKey.self, value: g.size.height)
                        })
                        .scaleEffect(lifted?.name == preset.name ? 1.03 : 1)
                        .shadow(
                            color: .black.opacity(lifted?.name == preset.name ? 0.45 : 0),
                            radius: lifted?.name == preset.name ? 12 : 0,
                            y: lifted?.name == preset.name ? 6 : 0
                        )
                        .position(x: geo.size.width / 2, y: centerY(of: preset.name))
                        .zIndex(lifted?.name == preset.name ? 1 : 0)
                        .animation(Self.settle, value: lifted?.name == preset.name)
                }
            }
            .frame(width: geo.size.width, height: listHeight, alignment: .topLeading)
            .coordinateSpace(name: Self.space)
            .onPreferenceChange(RowHeightKey.self) { height in
                if height > 0 && abs(height - rowHeight) > 0.5 { rowHeight = height }
            }
        }
        .frame(height: listHeight)
        .onAppear { order = storeOrder }
        .onChange(of: storeOrder) { names in
            // Saving, deleting, renaming and a committed reorder all land here.
            guard lifted == nil, names != order else { return }
            withAnimation(Self.settle) { order = names }
        }
    }

    private var orderedPresets: [PresetData] {
        let all = vm.userPresets + CRTSettings.builtInPresets
        let byName = Dictionary(all.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var result: [PresetData] = []
        for name in order {
            if let preset = byName[name], seen.insert(name).inserted { result.append(preset) }
        }
        for preset in all where seen.insert(preset.name).inserted { result.append(preset) }
        return result
    }

    @ViewBuilder
    private func row(_ preset: PresetData) -> some View {
        if isBuiltIn(preset.name) {
            PresetRow(preset: preset, isActive: vm.currentPresetName == preset.name) {
                vm.applyPreset(preset)
            }
        } else {
            PresetRow(
                preset: preset,
                isActive: vm.currentPresetName == preset.name,
                onUpdate: preset.name == vm.basePresetName && vm.basePresetModified
                    ? { vm.updateBasePreset() } : nil,
                onRename: { onRename(preset.name) },
                onDelete: { vm.deletePreset(name: preset.name) },
                isReorderable: true
            ) {
                vm.applyPreset(preset)
            }
            // minimumDistance 3, so a click that does not move still reaches the
            // row's own tap and its buttons.
            .simultaneousGesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
                    .onChanged { value in drag(preset.name, value) }
                    .onEnded { _ in drop() }
            )
            .accessibilityAction(named: "Move Up") { move(preset.name, by: -1) }
            .accessibilityAction(named: "Move Down") { move(preset.name, by: 1) }
        }
    }

    private func centerY(of name: String) -> CGFloat {
        if let lifted, lifted.name == name {
            // Follows the pointer, but stays among your own presets: it never
            // rides over the built-in rows, which it cannot be dropped on.
            let centre = lifted.pointerY - lifted.grab
            guard let range = movableRange else { return centre }
            return min(max(centre, CGFloat(range.lowerBound) * pitch + rowHeight / 2),
                       CGFloat(range.upperBound) * pitch + rowHeight / 2)
        }
        let index = order.firstIndex(of: name) ?? order.count
        return CGFloat(index) * pitch + rowHeight / 2
    }

    /// The slots your own presets may take: the built-in ones stay where they are.
    private var movableRange: ClosedRange<Int>? {
        let slots = order.indices.filter { !isBuiltIn(order[$0]) }
        guard let first = slots.first, let last = slots.last else { return nil }
        return first...last
    }

    private func drag(_ name: String, _ value: DragGesture.Value) {
        if lifted == nil {
            lifted = LiftedRow(
                name: name,
                pointerY: value.startLocation.y,
                grab: value.startLocation.y - centerY(of: name),
                startOrder: order
            )
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        guard var current = lifted, current.name == name, let range = movableRange else { return }
        current.pointerY = value.location.y
        lifted = current

        let rowCenter = current.pointerY - current.grab
        let target = min(max(Int((rowCenter / pitch).rounded(.down)), range.lowerBound), range.upperBound)
        if let from = order.firstIndex(of: name), from != target {
            withAnimation(Self.settle) {
                order.remove(at: from)
                order.insert(name, at: target)
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func drop() {
        guard let current = lifted else { return }
        withAnimation(Self.settle) { lifted = nil }
        if order != current.startOrder { vm.reorderPresets(to: order) }
    }

    /// The keyboard and VoiceOver path: a row only a pointer can move is half a control.
    private func move(_ name: String, by step: Int) {
        guard let from = order.firstIndex(of: name), let range = movableRange else { return }
        let to = min(max(from + step, range.lowerBound), range.upperBound)
        guard to != from else { return }
        withAnimation(Self.settle) {
            order.remove(at: from)
            order.insert(name, at: to)
        }
        vm.reorderPresets(to: order)
    }
}

// MARK: - Reusable components

struct SettingsSlider: View {
    let label: String
    @Binding var value: Float
    var onChange: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 13))   // brandbook 3.2: labels in rows are 13pt
                .frame(width: 72, alignment: .leading)
            CustomSlider(value: $value, onChange: onChange)
            Text(String(format: "%.0f%%", value * 100))
                .font(.system(.caption, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
    }
}

struct CustomSlider: View {
    @Binding var value: Float
    var onChange: () -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let knobSize: CGFloat = 14
            let trackH: CGFloat = 4
            let fillW = CGFloat(value) * w

            ZStack(alignment: .leading) {
                // Track background
                Capsule()
                    .fill(Color.gray.opacity(0.3))
                    .frame(height: trackH)

                // Track fill
                Capsule()
                    .fill(AppColors.brand)
                    .frame(width: fillW, height: trackH)

                // Knob
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .frame(width: knobSize, height: knobSize)
                    .offset(x: fillW - knobSize / 2)
            }
            .frame(height: h)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let newVal = Float(min(max(drag.location.x / w, 0), 1))
                        // Past either end the value stays pinned; that is not a change.
                        guard newVal != value else { return }
                        value = newVal
                        onChange()
                    }
            )
        }
        .frame(height: 20)
    }
}

struct PresetRow: View {
    let preset: PresetData
    let isActive: Bool
    /// Set only on the user preset being edited, once its values have changed.
    var onUpdate: (() -> Void)? = nil
    /// Set only on the user's own presets: the pencil and trash, always shown on
    /// those rows (Goran, 2026-12-19). No hover state: nothing on a row changes
    /// under the pointer (brandbook 7.5).
    var onRename: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    /// Your own presets can be dragged, and show a grip for it; the built-in
    /// ones keep an empty slot of the same width, so the names line up.
    var isReorderable = false
    let action: () -> Void

    @State private var showConfirmDelete = false

    var body: some View {
        HStack {
            // 8pt between grip, mark and name, the one gap a row uses.
            HStack(spacing: 8) {
                if isReorderable {
                    // The band label's grey (PRESETS), .secondary (Goran, 2026-12-19).
                    DragGrip()
                        .foregroundStyle(.secondary)
                        .help("Drag to reorder")
                } else {
                    Color.clear.frame(width: DragGrip.width, height: 1)
                }
                ActiveDot(isActive: isActive)
                // Brandbook 3.2: names in a row are 13pt, one weight.
                Text(preset.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
            }

            Spacer()

            // Pill, pencil and trash in one trailing group, 8pt apart, the last
            // of them on the row's margin.
            HStack(spacing: 8) {
                if let onUpdate {
                    // Its own button inside the tappable row: a click on the pill
                    // updates the preset and does not also re-apply it.
                    Button(action: onUpdate) {
                        Text("Update")
                            // Brandbook 3.2: every red button label is 12pt semibold.
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(AppColors.brand))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressedButtonStyle())
                    .help("Save the current values into this preset")
                }

                if let onRename, let onDelete {
                    Button(action: onRename) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(PressedButtonStyle())
                    .help("Rename")

                    Button(action: { showConfirmDelete = true }) {
                        // The text colour, not red: system red at 0.7 barely
                        // showed on the panel (Goran, 2026-12-19).
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(PressedButtonStyle())
                    .help("Delete")
                    .alert("Delete preset?", isPresented: $showConfirmDelete) {
                        Button("Cancel", role: .cancel) {}
                        Button("Delete", role: .destructive, action: onDelete)
                    } message: {
                        Text("Delete \"\(preset.name)\"? This cannot be undone.")
                    }
                }
            }
        }
        .listRow(onTap: action)
        .accessibilityAddTraits(.isButton)
    }
}

/// Six dots in two columns of three, the grip of a row that can be dragged.
/// Carries no colour of its own: the caller sets `foregroundStyle`. The same
/// grip as imperator-eq.
struct DragGrip: View {
    private static let dot: CGFloat = 3.5
    private static let columnGap: CGFloat = 1.5
    private static let rowGap: CGFloat = 2.5

    /// Two dots and the gap between them.
    static let width: CGFloat = dot * 2 + columnGap

    var body: some View {
        VStack(spacing: Self.rowGap) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: Self.columnGap) {
                    Circle().frame(width: Self.dot, height: Self.dot)
                    Circle().frame(width: Self.dot, height: Self.dot)
                }
            }
        }
    }
}

/// A section title that opens and closes the rows under it, as in imperator-eq:
/// the title, the active choice after it, and the chevron at the trailing edge.
struct CollapsibleHeader: View {
    let title: String
    /// Shown after the title on the same row, regular where the title is bold,
    /// behind a brand red dot: PRESETS names the active preset.
    var detail: String?
    @Binding var isExpanded: Bool

    var body: some View {
        Button(action: { isExpanded.toggle() }) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                if let detail {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AppColors.brand)
                            .frame(width: 8, height: 8)
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The radio mark of a preset row: a ring with a brand red dot in it when
/// active, an empty `.secondary` ring otherwise.
struct ActiveDot: View {
    let isActive: Bool

    var body: some View {
        Image(systemName: isActive ? "largecircle.fill.circle" : "circle")
            .font(.system(size: 13))
            .foregroundStyle(isActive ? AppColors.brand : Color.secondary)
    }
}

extension View {
    /// A row in a preset list: its padding and a tap anywhere on it. No hover
    /// state (brandbook 7.5): the row does not change under the pointer.
    func listRow(onTap: @escaping () -> Void) -> some View {
        padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
    }
}

/// Brandbook 7.2: the login item behind the Open at Login switch, one shared value.
@MainActor
@Observable
final class LaunchAtLogin {
    static let shared = LaunchAtLogin()

    private(set) var isEnabled = SMAppService.mainApp.status == .enabled

    func refresh() {
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    /// The click, and the only path that writes.
    func set(_ enabled: Bool) {
        isEnabled = enabled   // the switch follows the click at once
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {}
        // A login item switched off in System Settings needs the user's approval there.
        if enabled, service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        refresh()   // what macOS did, not what was asked
    }
}

struct LaunchAtLoginToggle: View {
    private let login = LaunchAtLogin.shared

    var body: some View {
        let isOn = login.isEnabled
        // Brand book 7.2: 8pt from the label to the drawn switch, scaled from the
        // label's side.
        HStack(spacing: 8) {
            Text("Open at Login")
                .font(.caption)
            // A binding with an action, never onChange: the click is the only write.
            Toggle("", isOn: Binding(get: { isOn }, set: { login.set($0) }))
                .toggleStyle(.switch)
                .tint(AppColors.brand)
                .scaleEffect(0.55, anchor: .leading)
                .labelsHidden()
        }
        // Brandbook 7.2: held to 16pt so the footer has the same gaps as the header.
        .frame(height: 16)
        .foregroundStyle(.primary)
        // Login Items can change in System Settings: read macOS again whenever it shows.
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
    }
}

/// The update checker's two rows behind an UPDATES accordion (brandbook 7.4):
/// collapsed, the last band of the panel body above the footer divider. It opens
/// itself the first time an update shows, once per launch, because this row is
/// the only place an available update appears for a user who denied the
/// notification permission.
///
/// No animation, on purpose: the panel resizes its window instantly, and an
/// animated reveal would open the panel around an empty gap. Rigid rows only,
/// the panel sizes to them.
struct UpdatesSection: View {
    @ObservedObject private var checker = UpdateChecker.shared
    @AppStorage(UpdateChecker.enabledKey) private var checkForUpdates: Bool = true
    @State private var updatesExpanded = false
    @State private var autoExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Title stays .secondary even while an update waits, as brandbook 7.4
            // now requires: red text measures about 1.7:1 on this panel, under
            // the 4.5:1 WCAG AA asks for. The accordion opening carries the news.
            CollapsibleHeader(title: "UPDATES", isExpanded: $updatesExpanded)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, updatesExpanded ? 0 : 12)

            if updatesExpanded {
                updateRows
                    .padding(.top, 12)
                    .padding(.bottom, 12)
            }
        }
        .onAppear { expandOnce(for: checker.status) }
        .onChange(of: checker.status) { status in expandOnce(for: status) }
    }

    private func expandOnce(for status: UpdateChecker.Status) {
        if case .available = status, !autoExpanded {
            autoExpanded = true
            updatesExpanded = true
        }
    }

    private var updateRows: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text("Check for updates")
                    .font(.caption)
                Spacer()
                Toggle("", isOn: $checkForUpdates)
                    .toggleStyle(.switch)
                    .tint(AppColors.brand)
                    .scaleEffect(0.55, anchor: .trailing)
                    .labelsHidden()
                    .onChange(of: checkForUpdates) { on in
                        if on { checker.checkIfDue() }
                    }
            }
            .frame(height: 16)
            HStack(spacing: 8) {
                Text(statusText)
                    .font(.caption)
                    // Not brand red: it measures about 1.7:1 on this panel, far
                    // below the 4.5:1 that small text needs.
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if let update = checker.available {
                    Button(action: { UpdateChecker.open(update.page) }) {
                        Text("Download")
                            .font(.caption)
                    }
                    .buttonStyle(PressedButtonStyle())
                }
                Button(action: { Task { await checker.check() } }) {
                    Text("Check Now")
                        .font(.caption)
                }
                .buttonStyle(PressedButtonStyle())
                .disabled(checker.status == .checking)
            }
        }
        .padding(.horizontal, 16)
    }

    /// A 340pt panel row has no room for both versions, so the panel drops the
    /// "you have" half.
    private var statusText: String {
        let current = UpdateChecker.currentVersion
        switch checker.status {
        case .idle: return "Version \(current)"
        case .checking: return "Checking\u{2026}"
        case .upToDate: return "Up to date, version \(current)"
        case .failed: return "Could not reach GitHub"
        case .available(let release): return "Version \(release.version) is available"
        }
    }
}

/// Brandbook 7.1: a button has no hover state. Full opacity at all times; the
/// only feedback is 0.7 while the mouse button is held down.
struct PressedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}

// MARK: - About Panel

struct AboutView: View {
    /// Loaded by name, as in Imperator AirDrop: `NSApp.applicationIconImage` can
    /// come back empty in an LSUIElement app, and an empty image takes no space.
    private static var iconImage: NSImage? {
        if let named = NSImage(named: "icon") { return named }
        if let url = Bundle.main.url(forResource: "icon", withExtension: "icns"),
           let fromFile = NSImage(contentsOf: url) {
            return fromFile
        }
        return NSApp.applicationIconImage
    }

    var body: some View {
        VStack(alignment: .center, spacing: 12) {
            if let icon = AboutView.iconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 64, height: 64)
            }
            Text("Imperator CRT Overlay")
                .font(.headline)
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0") (Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"))")
                .font(.caption)
                .foregroundStyle(.secondary)
            // Brandbook 10.3: 1986 to the current year, never a hard-coded end year.
            Text("\u{00A9} 1986-\(Calendar.current.component(.year, from: Date())) Goran Imperator")
                .font(.caption)
                .foregroundStyle(.tertiary)
            // Brandbook 10.3: the version line's colour, never red, never underlined.
            // A Button, so the link is reachable by keyboard as well as the mouse.
            Button {
                if let url = URL(string: "https://www.goranimperator.com") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Text("www.goranimperator.com")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(PressedButtonStyle())
            .help("Open www.goranimperator.com")
        }
        .padding(24)
        .frame(width: 300, height: 260)
        .background(AppColors.popoverBackground)
    }
}

class AboutPanelController {
    static let shared = AboutPanelController()
    private var panel: NSPanel?

    func show() {
        if let existing = panel, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 260),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        // NSPanel defaults to true: About hid whenever the app deactivated, then
        // came back uninvited each time the menu bar panel activated the app.
        panel.hidesOnDeactivate = false
        panel.center()

        let hostingView = NSHostingView(rootView: AboutView())
        panel.contentView = hostingView
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }
}

// MARK: - StatusBarController

class StatusBarController: NSObject {
    private var statusItem: NSStatusItem!
    private var panel: MenuBarPanel!
    private var viewModel: CRTSettingsViewModel!

    override init() {
        super.init()
        viewModel = CRTSettingsViewModel()

        setupStatusItem()
        setupPopover()

        // Click-outside dismissal lives in MenuBarPanel, which owns the same
        // monitor plus the exception for the status item's own click.
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }

        if let iconPath = Bundle.main.pathForImageResource("menubar-icon"),
           let img = NSImage(byReferencingFile: iconPath) {
            img.isTemplate = true
            // A 13pt glyph, drawn on whole pixels at 1x and 2x so its 1pt lines
            // stay sharp. Imperator AirDrop's glyph is 13.1pt tall. The canvas
            // is 16pt with the spare points below the glyph: an even height
            // centres without a half-pixel round down, and the glyph then spans
            // the same rows as AirDrop's in a 30pt menu bar.
            img.size = NSSize(width: 16, height: 16)
            button.image = img
        } else {
            button.image = NSImage(systemSymbolName: "tv", accessibilityDescription: "Imperator CRT Overlay")
        }
        button.action = #selector(togglePopover)
        button.target = self
    }

    private func setupPopover() {
        let quitAction = {
            NSApplication.shared.terminate(nil)
        }

        // The panel floats at .popUpMenu, above a normal window, so About opened
        // underneath it. Close the panel first.
        let aboutAction = { [weak self] in
            self?.closePopover()
            AboutPanelController.shared.show()
        }

        // A MenuBarPanel rather than an NSPopover. macOS 27 draws its own menu
        // bar panels as plain rounded rectangles: a 16.75 pt continuous corner, no arrow
        // and no animation, measured off Control Centre's Wi-Fi panel. An
        // NSPopover draws none of that and exposes none of it for adjustment.
        panel = MenuBarPanel(
            content: PopoverContentView(quitAction: quitAction, aboutAction: aboutAction)
                .environmentObject(viewModel),
            width: 340
        )
    }

    @objc private func togglePopover() {
        if panel.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    /// `make readme-screenshot`: shows the panel with Activate on or off without
    /// saving anything (`CRTSettings.isEphemeral`), and prints its window number
    /// so the Makefile can capture exactly that window with `screencapture -l`.
    func openPanelForScreenshot(active: Bool) {
        CRTSettings.isEphemeral = true
        viewModel.isActive = active
        viewModel.syncToSettings()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.showPopover()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                print("panel-window \(self.panel.windowNumber)")
                fflush(stdout)
            }
        }
    }

    /// Opens the panel unless it is already open.
    func openPanel() {
        if !panel.isShown { showPopover() }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        // AppKit runs this on the main thread; the app builds in Swift 5 mode.
        MainActor.assumeIsolated { LaunchAtLogin.shared.refresh() }
        panel.show(from: button)
        // Active and key, or AppKit draws the switches in their inactive grey and
        // Escape goes to the app in front (brandbook 6.1).
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
    }

    private func closePopover() {
        guard panel.isShown else { return }
        panel.close()
    }
}
