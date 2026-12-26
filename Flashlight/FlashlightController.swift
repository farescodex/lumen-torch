import AVFoundation
import Combine
import SwiftUI
import UIKit

enum FlashlightMode: String, CaseIterable, Identifiable {
    case torch = "Torch"
    case strobe = "Strobe"
    case sos = "SOS"
    case screen = "Screen"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .torch: return "flashlight.on.fill"
        case .strobe: return "bolt.fill"
        case .sos: return "waveform.path.ecg"
        case .screen: return "iphone.gen3.radiowaves.left.and.right"
        }
    }
}

enum ScreenLightTone: String, CaseIterable, Identifiable {
    case pureWhite = "White"
    case warmAmber = "Warm"
    case nightRed = "Red"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .pureWhite:
            return Color(red: 1.0, green: 1.0, blue: 1.0)
        case .warmAmber:
            return Color(red: 1.0, green: 0.78, blue: 0.45)
        case .nightRed:
            return Color(red: 1.0, green: 0.16, blue: 0.12)
        }
    }

    var accentColor: Color {
        switch self {
        case .pureWhite: return .white
        case .warmAmber: return Color(red: 1.0, green: 0.75, blue: 0.30)
        case .nightRed: return Color(red: 1.0, green: 0.25, blue: 0.20)
        }
    }
}

enum AutoOffDuration: Int, CaseIterable, Identifiable {
    case off = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case tenMinutes = 600
    case thirtyMinutes = 1800

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .off: return "Off"
        case .oneMinute: return "1m"
        case .fiveMinutes: return "5m"
        case .tenMinutes: return "10m"
        case .thirtyMinutes: return "30m"
        }
    }
}

struct SOSStep {
    let symbolIndex: Int // 0..2 = S dots, 3..5 = O dashes, 6..8 = S dots
    let isLit: Bool
    let duration: TimeInterval
}

@MainActor
final class FlashlightController: ObservableObject {
    @Published private(set) var isOn: Bool = false
    @Published var mode: FlashlightMode = .torch
    @Published var brightness: Float = 1.0
    @Published var strobeHz: Double = 6.0
    @Published var screenTone: ScreenLightTone = .pureWhite
    @Published var screenBrightness: CGFloat = 1.0
    @Published var autoOff: AutoOffDuration = .off
    @Published private(set) var remainingSeconds: Int? = nil
    @Published var keepAwake: Bool = true
    @Published var hapticsEnabled: Bool = true

    @Published private(set) var torchAvailable: Bool = false
    @Published private(set) var hardwareTorchOn: Bool = false
    @Published private(set) var visualPulseOn: Bool = false
    @Published private(set) var sosActiveSymbolIndex: Int? = nil
    @Published private(set) var statusBanner: String? = nil
    @Published var isShowingScreenOverlay: Bool = false

    @Published private(set) var batteryLevel: Float = -1
    @Published private(set) var batteryState: UIDevice.BatteryState = .unknown

    private let captureDevice: AVCaptureDevice?
    private var effectTask: Task<Void, Never>?
    private var countdownTask: Task<Void, Never>?
    private var originalScreenBrightness: CGFloat?
    private var cancellables = Set<AnyCancellable>()
    private var torchObservation: NSKeyValueObservation?

    private let sosSequence: [SOSStep] = {
        let unit: TimeInterval = 0.18
        var steps: [SOSStep] = []
        // S: dot, dot, dot
        for i in 0..<3 {
            steps.append(SOSStep(symbolIndex: i, isLit: true, duration: unit))
            steps.append(SOSStep(symbolIndex: i, isLit: false, duration: i == 2 ? unit * 3 : unit))
        }
        // O: dash, dash, dash
        for i in 3..<6 {
            steps.append(SOSStep(symbolIndex: i, isLit: true, duration: unit * 3))
            steps.append(SOSStep(symbolIndex: i, isLit: false, duration: i == 5 ? unit * 3 : unit))
        }
        // S: dot, dot, dot
        for i in 6..<9 {
            steps.append(SOSStep(symbolIndex: i, isLit: true, duration: unit))
            steps.append(SOSStep(symbolIndex: i, isLit: false, duration: i == 8 ? unit * 7 : unit))
        }
        return steps
    }()

    init() {
        let device = AVCaptureDevice.default(for: .video)
        self.captureDevice = device
        self.torchAvailable = (device?.hasTorch == true) && (device?.isTorchAvailable == true)

        if self.torchAvailable == false {
            statusBanner = "No hardware LED flash detected. Screen Light mode still works."
        }

        setupBatteryMonitoring()
        setupLifecycleObservers()
        setupTorchObservation()
    }

    deinit {
        torchObservation?.invalidate()
        effectTask?.cancel()
        countdownTask?.cancel()
    }

    // MARK: - Public Controls

    var activeAccentColor: Color {
        if !isOn { return Color(red: 1.0, green: 0.72, blue: 0.25) }
        switch mode {
        case .torch: return Color(red: 1.0, green: 0.78, blue: 0.28)
        case .strobe: return Color(red: 0.35, green: 0.80, blue: 1.0)
        case .sos: return Color(red: 1.0, green: 0.30, blue: 0.25)
        case .screen: return screenTone.accentColor
        }
    }

    var statusLabel: String {
        if !isOn { return "STANDBY" }
        switch mode {
        case .torch:
            return torchAvailable ? "TORCH \(Int((brightness * 100).rounded()))%" : "SIMULATED ON"
        case .strobe:
            return "STROBE \(String(format: "%.0f", strobeHz)) HZ"
        case .sos:
            return "SOS ACTIVE"
        case .screen:
            return "SCREEN \(screenTone.rawValue.uppercased())"
        }
    }

    var timerProgress: Double {
        guard let remaining = remainingSeconds, autoOff.rawValue > 0 else { return 0 }
        return max(0, min(1, Double(remaining) / Double(autoOff.rawValue)))
    }

    var formattedRemaining: String? {
        guard let s = remainingSeconds else { return nil }
        let mins = s / 60
        let secs = s % 60
        return String(format: "%d:%02d", mins, secs)
    }

    var batteryPercentageText: String {
        if batteryLevel < 0 { return "--" }
        return "\(Int((batteryLevel * 100).rounded()))%"
    }

    var batterySymbolName: String {
        if batteryState == .charging || batteryState == .full {
            return "battery.100.bolt"
        }
        if batteryLevel < 0 { return "battery.100" }
        switch batteryLevel {
        case ..<0.15: return "battery.0"
        case ..<0.40: return "battery.25"
        case ..<0.65: return "battery.50"
        case ..<0.90: return "battery.75"
        default: return "battery.100"
        }
    }

    func togglePower() {
        if isOn {
            turnOff()
        } else {
            turnOn()
        }
    }

    func turnOn() {
        impactFeedback(.heavy)
        isOn = true
        statusBanner = torchAvailable ? nil : "Simulated mode — Screen Light uses full display brightness."

        startCountdownIfNeeded()
        applyActiveMode()
        updateIdleTimer()
    }

    func turnOff() {
        impactFeedback(.medium)
        stopEffectLoop()
        stopCountdown()
        setHardwareTorch(enabled: false, level: brightness)
        restoreScreenBrightnessIfNeeded()

        isOn = false
        visualPulseOn = false
        sosActiveSymbolIndex = nil
        isShowingScreenOverlay = false
        updateIdleTimer()
    }

    func selectMode(_ newMode: FlashlightMode) {
        guard newMode != mode else {
            if newMode == .screen && isOn {
                isShowingScreenOverlay = true
            }
            return
        }
        impactFeedback(.light)
        let wasOn = isOn
        stopEffectLoop()

        if mode == .screen && newMode != .screen {
            restoreScreenBrightnessIfNeeded()
            isShowingScreenOverlay = false
        }

        mode = newMode
        sosActiveSymbolIndex = nil

        if wasOn {
            applyActiveMode()
            updateIdleTimer()
        }
    }

    func updateBrightness(_ newValue: Float) {
        let clamped = max(0.05, min(1.0, newValue))
        brightness = clamped
        if isOn && mode == .torch {
            setHardwareTorch(enabled: true, level: clamped)
        }
    }

    func setBrightnessPreset(_ preset: Float) {
        impactFeedback(.light)
        updateBrightness(preset)
    }

    func updateStrobeHz(_ newValue: Double) {
        strobeHz = max(1.0, min(15.0, newValue))
    }

    func selectScreenTone(_ tone: ScreenLightTone) {
        impactFeedback(.light)
        screenTone = tone
    }

    func updateScreenBrightness(_ newValue: CGFloat) {
        let clamped = max(0.1, min(1.0, newValue))
        screenBrightness = clamped
        if isOn && mode == .screen {
            activeScreen?.brightness = clamped
        }
    }

    func openScreenOverlay() {
        if !isOn {
            mode = .screen
            turnOn()
        } else {
            mode = .screen
            applyActiveMode()
        }
        isShowingScreenOverlay = true
    }

    func closeScreenOverlay() {
        isShowingScreenOverlay = false
        if mode == .screen && isOn {
            turnOff()
        }
    }

    func selectAutoOff(_ duration: AutoOffDuration) {
        impactFeedback(.light)
        autoOff = duration
        if isOn {
            startCountdownIfNeeded()
        } else {
            stopCountdown()
        }
    }

    func toggleKeepAwake() {
        impactFeedback(.light)
        keepAwake.toggle()
        updateIdleTimer()
    }

    func toggleHaptics() {
        hapticsEnabled.toggle()
        if hapticsEnabled {
            impactFeedback(.light)
        }
    }

    // MARK: - Mode Execution

    private func applyActiveMode() {
        stopEffectLoop()

        switch mode {
        case .torch:
            restoreScreenBrightnessIfNeeded()
            isShowingScreenOverlay = false
            sosActiveSymbolIndex = nil
            visualPulseOn = true
            setHardwareTorch(enabled: true, level: brightness)

        case .strobe:
            restoreScreenBrightnessIfNeeded()
            isShowingScreenOverlay = false
            sosActiveSymbolIndex = nil
            startStrobeLoop()

        case .sos:
            restoreScreenBrightnessIfNeeded()
            isShowingScreenOverlay = false
            startSOSLoop()

        case .screen:
            setHardwareTorch(enabled: false, level: brightness)
            sosActiveSymbolIndex = nil
            visualPulseOn = true
            boostScreenBrightness()
            isShowingScreenOverlay = true
        }
    }

    private func startStrobeLoop() {
        effectTask = Task { [weak self] in
            var lit = true
            while !Task.isCancelled {
                guard let self else { break }
                self.visualPulseOn = lit
                self.setHardwareTorch(enabled: lit, level: self.brightness)

                let halfPeriod = 0.5 / max(1.0, min(self.strobeHz, 15.0))
                let nanos = UInt64(halfPeriod * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
                lit.toggle()
            }
        }
    }

    private func startSOSLoop() {
        effectTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                for step in self.sosSequence {
                    if Task.isCancelled { break }
                    self.sosActiveSymbolIndex = step.isLit ? step.symbolIndex : nil
                    self.visualPulseOn = step.isLit
                    self.setHardwareTorch(enabled: step.isLit, level: self.brightness)

                    let nanos = UInt64(step.duration * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: nanos)
                }
            }
        }
    }

    private func stopEffectLoop() {
        effectTask?.cancel()
        effectTask = nil
    }

    private func startCountdownIfNeeded() {
        stopCountdown()
        guard autoOff != .off else { return }
        remainingSeconds = autoOff.rawValue

        countdownTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                guard let self else { break }
                guard let current = self.remainingSeconds else { break }

                if current <= 1 {
                    self.turnOff()
                    break
                } else {
                    self.remainingSeconds = current - 1
                }
            }
        }
    }

    private func stopCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        remainingSeconds = nil
    }

    // MARK: - Hardware Torch

    private func setHardwareTorch(enabled: Bool, level: Float) {
        guard let device = captureDevice, device.hasTorch else {
            torchAvailable = false
            hardwareTorchOn = false
            return
        }

        guard device.isTorchAvailable else {
            torchAvailable = false
            hardwareTorchOn = false
            statusBanner = "Flash is temporarily unavailable (check camera usage or temperature)."
            return
        }

        torchAvailable = true

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if enabled {
                let safeLevel = max(0.01, min(level, AVCaptureDevice.maxAvailableTorchLevel))
                try device.setTorchModeOn(level: safeLevel)
                hardwareTorchOn = true
            } else {
                device.torchMode = .off
                hardwareTorchOn = false
            }
        } catch {
            hardwareTorchOn = false
            statusBanner = "Torch error: \(error.localizedDescription)"
        }
    }

    private func setupTorchObservation() {
        guard let device = captureDevice, device.hasTorch else { return }
        torchObservation = device.observe(\.isTorchAvailable, options: [.new]) { [weak self] observed, _ in
            let isAvailable = observed.isTorchAvailable
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.torchAvailable = isAvailable
                if !isAvailable && self.isOn && self.mode != .screen {
                    self.statusBanner = "Flash became unavailable (camera active or device too warm)."
                }
            }
        }
    }

    // MARK: - Screen Light

    private var activeScreen: UIScreen? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?
            .screen
    }

    private func boostScreenBrightness() {
        guard let screen = activeScreen else { return }
        if originalScreenBrightness == nil {
            originalScreenBrightness = screen.brightness
        }
        screen.brightness = screenBrightness
    }

    private func restoreScreenBrightnessIfNeeded() {
        guard let original = originalScreenBrightness else { return }
        activeScreen?.brightness = original
        originalScreenBrightness = nil
    }

    private func updateIdleTimer() {
        let shouldKeepAwake = isOn && (keepAwake || mode == .screen || mode == .strobe || mode == .sos)
        UIApplication.shared.isIdleTimerDisabled = shouldKeepAwake
    }

    // MARK: - Battery & Lifecycle

    private func setupBatteryMonitoring() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshBattery()

        NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshBattery() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshBattery() }
            .store(in: &cancellables)
    }

    private func refreshBattery() {
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
    }

    private func setupLifecycleObservers() {
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                // Restore screen brightness when leaving foreground.
                if self.mode == .screen {
                    self.restoreScreenBrightnessIfNeeded()
                }
                // Stop pulsing loops because iOS suspends background tasks;
                // steady Torch mode stays ON so the user can lock their phone.
                if self.isOn && (self.mode == .strobe || self.mode == .sos) {
                    self.turnOff()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.refreshBattery()
                if self.isOn && self.mode == .screen {
                    self.boostScreenBrightness()
                }
                // Re-sync steady torch state if user toggled it from Control Center
                if self.isOn && self.mode == .torch, let device = self.captureDevice, device.hasTorch {
                    if !device.isTorchActive && device.isTorchAvailable {
                        self.isOn = false
                        self.hardwareTorchOn = false
                        self.visualPulseOn = false
                        self.stopCountdown()
                        self.updateIdleTimer()
                    }
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.restoreScreenBrightnessIfNeeded()
                UIApplication.shared.isIdleTimerDisabled = false
            }
            .store(in: &cancellables)
    }

    // MARK: - Haptics

    private func impactFeedback(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard hapticsEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
}
