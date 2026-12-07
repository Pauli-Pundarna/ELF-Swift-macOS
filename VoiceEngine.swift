//
//  VoiceEngine.swift
//  ELF Voice Changer macOS
//

import AVFoundation
import CoreAudio
import Observation

@MainActor
@Observable
final class VoiceEngine {

    enum Mode: String, CaseIterable, Identifiable {
        case off          = "Off"
        case monitor      = "Monitor"
        case effect       = "Effect"
        var id: String { rawValue }
    }

    struct Preset: Identifiable, Hashable {
        let id: String
        let name: String
        let symbol: String
        let pitchCents: Float    // -2400 ... 2400
        let rate: Float          // 0.5 ... 2.0 (varispeed-style)
        let reverbMix: Float     // 0 ... 100
        let reverbPreset: AVAudioUnitReverbPreset
    }

    static let presets: [Preset] = [
        .init(id: "normal",   name: "Normal",   symbol: "person.wave.2",
              pitchCents: 0,     rate: 1.0,  reverbMix: 0,  reverbPreset: .smallRoom),
        .init(id: "chipmunk", name: "Chipmunk", symbol: "hare",
              pitchCents: 1000,  rate: 1.0,  reverbMix: 0,  reverbPreset: .smallRoom),
        .init(id: "deep",     name: "Deep",    symbol: "waveform.path.ecg",
              pitchCents: -700,  rate: 1.0,  reverbMix: 10, reverbPreset: .mediumRoom),
        .init(id: "robot",    name: "Robot",   symbol: "gearshape.2",
              pitchCents: -300,  rate: 1.0,  reverbMix: 25, reverbPreset: .plate),
        .init(id: "alien",    name: "Alien",   symbol: "sparkles",
              pitchCents: 1500,  rate: 0.85, reverbMix: 40, reverbPreset: .largeHall),
        .init(id: "cave",     name: "Cave",    symbol: "mountain.2",
              pitchCents: -200,  rate: 1.0,  reverbMix: 70, reverbPreset: .cathedral)
    ]

    // MARK: - Observable state

    var mode: Mode = .off
    private(set) var isRunning: Bool = false
    private(set) var permissionGranted: Bool = false
    private(set) var errorMessage: String?

    var activePresetID: String?

    var pitchCents: Float = 0 {
        didSet { timePitch.pitch = pitchCents }
    }

    var rate: Float = 1.0 {
        didSet { varispeed.rate = rate }
    }

    var reverbMix: Float = 0 {
        didSet { reverb.wetDryMix = reverbMix }
    }

    var outputVolume: Float = 0.8 {
        didSet { engine.mainMixerNode.outputVolume = outputVolume }
    }

    private(set) var selectedInputDeviceID: AudioDeviceID?
    private(set) var selectedOutputDeviceID: AudioDeviceID?

    // MARK: - Audio graph

    private let engine = AVAudioEngine()
    private let timePitch = AVAudioUnitTimePitch()
    private let varispeed = AVAudioUnitVarispeed()
    private let reverb = AVAudioUnitReverb()
    private var isGraphBuilt = false

    init() {
        timePitch.pitch = pitchCents
        varispeed.rate = rate
        reverb.wetDryMix = reverbMix
        reverb.loadFactoryPreset(.smallRoom)
        selectedInputDeviceID = AudioDevices.defaultInputDeviceID()
        selectedOutputDeviceID = AudioDevices.defaultOutputDeviceID()
    }

    // MARK: - Lifecycle

    func requestPermission() async {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            permissionGranted = true
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            permissionGranted = granted
            if !granted {
                errorMessage = "Microphone access denied. Enable it in System Settings → Privacy & Security → Microphone."
            }
        case .denied, .restricted:
            permissionGranted = false
            errorMessage = "Microphone access denied. Enable it in System Settings → Privacy & Security → Microphone."
        @unknown default:
            permissionGranted = false
        }
    }

    func start(mode newMode: Mode) {
        guard newMode != .off else { stop(); return }
        guard permissionGranted else {
            errorMessage = "Microphone permission required."
            return
        }

        do {
            if !isGraphBuilt {
                try buildGraph()
            }
            applyMode(newMode)
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            mode = newMode
            isRunning = true
            errorMessage = nil
        } catch {
            errorMessage = "Failed to start audio: \(error.localizedDescription)"
            isRunning = false
        }
    }

    func stop() {
        if engine.isRunning {
            engine.stop()
        }
        mode = .off
        isRunning = false
    }

    func apply(preset: Preset) {
        activePresetID = preset.id
        pitchCents = preset.pitchCents
        rate = preset.rate
        reverb.loadFactoryPreset(preset.reverbPreset)
        reverbMix = preset.reverbMix
    }

    // MARK: - Device selection

    func setInputDevice(id: AudioDeviceID) {
        let previousMode = mode
        let wasRunning = engine.isRunning
        if wasRunning { engine.stop() }

        do {
            try engine.inputNode.auAudioUnit.setDeviceID(id)
            selectedInputDeviceID = id
            try reconnectGraph()
            if previousMode != .off {
                try engine.start()
                mode = previousMode
                isRunning = true
            }
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't switch input device: \(error.localizedDescription)"
        }
    }

    func setOutputDevice(id: AudioDeviceID) {
        let previousMode = mode
        let wasRunning = engine.isRunning
        if wasRunning { engine.stop() }

        do {
            try engine.outputNode.auAudioUnit.setDeviceID(id)
            selectedOutputDeviceID = id
            try reconnectGraph()
            if previousMode != .off {
                try engine.start()
                mode = previousMode
                isRunning = true
            }
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't switch output device: \(error.localizedDescription)"
        }
    }

    // MARK: - Private

    private func buildGraph() throws {
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)

        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(
                domain: "VoiceEngine", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "No input device available."]
            )
        }

        if timePitch.engine == nil { engine.attach(timePitch) }
        if varispeed.engine == nil { engine.attach(varispeed) }
        if reverb.engine    == nil { engine.attach(reverb) }

        engine.connect(input,     to: timePitch, format: format)
        engine.connect(timePitch, to: varispeed, format: format)
        engine.connect(varispeed, to: reverb,    format: format)
        engine.connect(reverb,    to: engine.mainMixerNode, format: format)

        engine.mainMixerNode.outputVolume = outputVolume
        isGraphBuilt = true
    }

    private func reconnectGraph() throws {
        engine.disconnectNodeOutput(engine.inputNode)
        engine.disconnectNodeOutput(timePitch)
        engine.disconnectNodeOutput(varispeed)
        engine.disconnectNodeOutput(reverb)
        isGraphBuilt = false
        try buildGraph()
    }

    private func applyMode(_ newMode: Mode) {
        switch newMode {
        case .monitor:
            timePitch.pitch = 0
            varispeed.rate = 1.0
            reverb.wetDryMix = 0
        case .effect:
            timePitch.pitch = pitchCents
            varispeed.rate = rate
            reverb.wetDryMix = reverbMix
        case .off:
            break
        }
    }
}
