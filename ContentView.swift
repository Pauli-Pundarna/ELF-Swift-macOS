//
//  ContentView.swift
//  ELF Voice Changer macOS
//
//  Created by Felix Ode on 2026-11-19.
//

import CoreAudio
import SwiftUI

struct ContentView: View {
    @State private var engine = VoiceEngine()
    @State private var sidebarExpanded: Bool = true
    @State private var settingsExpanded: Bool = false
    @State private var selectedSection: SidebarSection = .home
    @State private var didInitialLayout: Bool = false

    private let sidebarAutoCollapseWidth: CGFloat = 680
    private let sidebarAutoExpandWidth: CGFloat = 820

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                Sidebar(
                    expanded: $sidebarExpanded,
                    selection: $selectedSection
                )

                Divider().background(Color.white.opacity(0.06))

                MainArea(
                    engine: engine,
                    section: selectedSection,
                    settingsExpanded: $settingsExpanded
                )

                if settingsExpanded && engine.activePresetID != nil {
                    Divider().background(Color.white.opacity(0.06))
                    VoiceSettingsPanel(engine: engine)
                        .frame(width: 280)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .onChange(of: geo.size.width, initial: true) { _, newWidth in
                if !didInitialLayout {
                    sidebarExpanded = newWidth >= sidebarAutoExpandWidth
                    didInitialLayout = true
                } else if newWidth < sidebarAutoCollapseWidth && sidebarExpanded {
                    sidebarExpanded = false
                }
            }
            .onChange(of: engine.activePresetID) { oldID, newID in
                if oldID == nil && newID != nil {
                    settingsExpanded = true
                }
            }
        }
        .frame(minWidth: 820, minHeight: 600)
        .background(backgroundGradient.ignoresSafeArea())
        .task { await engine.requestPermission() }
        .animation(.easeInOut(duration: 0.25), value: sidebarExpanded)
        .animation(.easeInOut(duration: 0.25), value: settingsExpanded)
    }

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color(red: 0.07, green: 0.09, blue: 0.12),
                Color(red: 0.09, green: 0.12, blue: 0.16)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Palette

enum Palette {
    static let accent        = Color(red: 0.45, green: 0.62, blue: 0.85)
    static let accentMuted   = Color(red: 0.35, green: 0.48, blue: 0.68)
    static let surface       = Color.white.opacity(0.04)
    static let surfaceHi     = Color.white.opacity(0.08)
    static let border        = Color.white.opacity(0.07)
    static let textPrimary   = Color.white.opacity(0.92)
    static let textSecondary = Color.white.opacity(0.55)
    static let textTertiary  = Color.white.opacity(0.35)
}

// MARK: - Sidebar

enum SidebarSection: Hashable {
    case home, custom, settings
}

private struct Sidebar: View {
    @Binding var expanded: Bool
    @Binding var selection: SidebarSection

    var body: some View {
        VStack(spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                Image(systemName: expanded ? "sidebar.left" : "sidebar.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 14)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: expanded ? .trailing : .center)
            .padding(.trailing, expanded ? 10 : 0)

            SidebarItem(
                icon: "house",
                label: "Home",
                expanded: expanded,
                isSelected: selection == .home
            ) {
                selection = .home
            }

            SidebarItem(
                icon: "plus",
                label: "Custom",
                expanded: expanded,
                isSelected: selection == .custom
            ) {
                selection = .custom
            }

            Spacer()

            SidebarItem(
                icon: "gearshape",
                label: "Settings",
                expanded: expanded,
                isSelected: selection == .settings
            ) {
                selection = .settings
            }
            .padding(.bottom, 14)
        }
        .frame(width: expanded ? 180 : 56)
        .padding(.horizontal, 8)
    }
}

private struct SidebarItem: View {
    let icon: String
    let label: String
    let expanded: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 20)
                if expanded {
                    Text(label)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(isSelected ? Palette.textPrimary : Palette.textSecondary)
            .padding(.horizontal, expanded ? 12 : 0)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Palette.accent.opacity(0.18) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isSelected ? Palette.accent.opacity(0.35) : Color.clear,
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 2)
    }
}

// MARK: - Main area

private struct MainArea: View {
    let engine: VoiceEngine
    let section: SidebarSection
    @Binding var settingsExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header

            switch section {
            case .home:
                HomeContent(engine: engine)
            case .custom:
                CustomContent()
            case .settings:
                SettingsContent(engine: engine)
            }

            if let message = engine.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Color.red.opacity(0.85))
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: 0)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("ELF")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.textPrimary)
                    .tracking(4)
                Text(sectionTitle)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
                    .tracking(2)
                    .textCase(.uppercase)
            }

            Spacer()

            if engine.activePresetID != nil {
                Button {
                    settingsExpanded.toggle()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(
                            settingsExpanded ? Palette.accent : Palette.textSecondary
                        )
                        .frame(width: 34, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(
                                    settingsExpanded ? Palette.accent.opacity(0.4) : Palette.border,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var sectionTitle: String {
        switch section {
        case .home:     return "Voice Changer"
        case .custom:   return "Custom Voices"
        case .settings: return "Settings"
        }
    }
}

// MARK: - Home

private struct HomeContent: View {
    let engine: VoiceEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                ModeButton(
                    title: "Listen",
                    systemImage: "ear",
                    isActive: engine.mode == .monitor
                ) { engine.start(mode: .monitor) }

                ModeButton(
                    title: "Effect",
                    systemImage: "waveform",
                    isActive: engine.mode == .effect
                ) { engine.start(mode: .effect) }

                ModeButton(
                    title: "Stop",
                    systemImage: "stop.fill",
                    isActive: engine.mode == .off
                ) { engine.stop() }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Presets")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
                    .tracking(1.6)
                    .textCase(.uppercase)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                    spacing: 10
                ) {
                    ForEach(VoiceEngine.presets) { preset in
                        PresetCard(
                            preset: preset,
                            isActive: engine.activePresetID == preset.id
                        ) {
                            engine.apply(preset: preset)
                            if engine.mode != .effect {
                                engine.start(mode: .effect)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Custom (placeholder)

private struct CustomContent: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "plus.circle")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(Palette.textTertiary)
            Text("Custom voices coming soon")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 40)
    }
}

// MARK: - Settings

private struct SettingsContent: View {
    let engine: VoiceEngine
    @State private var devices: [AudioDevice] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Audio Devices")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.textTertiary)
                .tracking(1.6)
                .textCase(.uppercase)

            DeviceRow(
                label: "Input",
                icon: "mic",
                devices: devices.filter { $0.hasInput },
                selectedID: engine.selectedInputDeviceID
            ) { id in
                engine.setInputDevice(id: id)
            }

            DeviceRow(
                label: "Output",
                icon: "speaker.wave.2",
                devices: devices.filter { $0.hasOutput },
                selectedID: engine.selectedOutputDeviceID
            ) { id in
                engine.setOutputDevice(id: id)
            }

            Button {
                refresh()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                    Text("Refresh devices")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .foregroundStyle(Palette.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .onAppear { refresh() }
    }

    private func refresh() {
        devices = AudioDevices.all()
    }
}

private struct DeviceRow: View {
    let label: String
    let icon: String
    let devices: [AudioDevice]
    let selectedID: AudioDeviceID?
    let onSelect: (AudioDeviceID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                Text(label)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.textPrimary)
            }

            Menu {
                ForEach(devices) { device in
                    Button {
                        onSelect(device.id)
                    } label: {
                        if device.id == selectedID {
                            Label(device.name, systemImage: "checkmark")
                        } else {
                            Text(device.name)
                        }
                    }
                }
            } label: {
                HStack {
                    Text(currentName)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Palette.border, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
    }

    private var currentName: String {
        if let id = selectedID, let device = devices.first(where: { $0.id == id }) {
            return device.name
        }
        return devices.isEmpty ? "No devices available" : "System default"
    }
}

// MARK: - Right voice settings panel

private struct VoiceSettingsPanel: View {
    let engine: VoiceEngine

    private var activePreset: VoiceEngine.Preset? {
        VoiceEngine.presets.first { $0.id == engine.activePresetID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Palette.surfaceHi)
                        .frame(width: 90, height: 90)
                    Image(systemName: activePreset?.symbol ?? "person.wave.2")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(Palette.accent)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Palette.border, lineWidth: 1)
                )

                Text(activePreset?.name ?? "No Voice")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.textPrimary)
                Text("Selected Voice")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
                    .tracking(1.6)
                    .textCase(.uppercase)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24)

            Divider().background(Palette.border)

            Text("Fine Tune")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.textTertiary)
                .tracking(1.6)
                .textCase(.uppercase)

            SliderRow(
                label: "Pitch",
                value: Binding(
                    get: { Double(engine.pitchCents) },
                    set: { engine.pitchCents = Float($0) }
                ),
                range: -2400...2400,
                suffix: "c"
            )

            SliderRow(
                label: "Rate",
                value: Binding(
                    get: { Double(engine.rate) },
                    set: { engine.rate = Float($0) }
                ),
                range: 0.5...2.0,
                suffix: "x",
                format: "%.2f"
            )

            SliderRow(
                label: "Reverb",
                value: Binding(
                    get: { Double(engine.reverbMix) },
                    set: { engine.reverbMix = Float($0) }
                ),
                range: 0...100,
                suffix: "%"
            )

            SliderRow(
                label: "Output",
                value: Binding(
                    get: { Double(engine.outputVolume) },
                    set: { engine.outputVolume = Float($0) }
                ),
                range: 0...1,
                suffix: "",
                format: "%.2f"
            )

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.white.opacity(0.02))
    }
}

// MARK: - Shared controls

private struct ModeButton: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .foregroundStyle(isActive ? Palette.textPrimary : Palette.textSecondary)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? Palette.accent.opacity(0.22) : Palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isActive ? Palette.accent.opacity(0.5) : Palette.border,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PresetCard: View {
    let preset: VoiceEngine.Preset
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 20, weight: .light))
                    .frame(height: 24)
                Text(preset.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(isActive ? Palette.textPrimary : Palette.textSecondary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isActive ? Palette.accent.opacity(0.18) : Palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isActive ? Palette.accent.opacity(0.45) : Palette.border,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct SliderRow: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let suffix: String
    var format: String = "%.0f"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text("\(String(format: format, value))\(suffix.isEmpty ? "" : " \(suffix)")")
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(Palette.textTertiary)
            }
            Slider(value: $value, in: range)
                .tint(Palette.accent)
        }
    }
}

#Preview {
    ContentView()
}
