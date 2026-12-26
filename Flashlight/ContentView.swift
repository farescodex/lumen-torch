import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: FlashlightController

    var body: some View {
        ZStack {
            // OLED-black base with subtle radial glow behind the hero button
            Color.black.ignoresSafeArea()

            if controller.isOn {
                RadialGradient(
                    colors: [
                        controller.activeAccentColor.opacity(controller.visualPulseOn ? 0.24 : 0.06),
                        Color.black.opacity(0.0)
                    ],
                    center: UnitPoint(x: 0.5, y: 0.36),
                    startRadius: 20,
                    endRadius: 340
                )
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.18), value: controller.visualPulseOn)
            }

            VStack(spacing: 18) {
                headerBar
                    .padding(.top, 8)

                if let banner = controller.statusBanner {
                    statusBannerView(banner)
                }

                Spacer(minLength: 8)

                powerButtonSection

                Spacer(minLength: 8)

                modeSelector

                contextualControlCard

                bottomUtilityBar
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 20)
        }
        .fullScreenCover(isPresented: $controller.isShowingScreenOverlay) {
            ScreenLightOverlay()
                .environmentObject(controller)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("LUMEN TORCH")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(2.2)
                    .foregroundColor(.white.opacity(0.92))

                HStack(spacing: 6) {
                    Circle()
                        .fill(controller.isOn ? controller.activeAccentColor : Color.white.opacity(0.28))
                        .frame(width: 7, height: 7)
                        .shadow(color: controller.isOn ? controller.activeAccentColor.opacity(0.9) : .clear, radius: 5)

                    Text(controller.statusLabel)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(controller.isOn ? controller.activeAccentColor : .white.opacity(0.55))
                }
            }

            Spacer()

            // Haptics quick toggle
            Button(action: controller.toggleHaptics) {
                Image(systemName: controller.hapticsEnabled ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(controller.hapticsEnabled ? .white.opacity(0.85) : .white.opacity(0.4))
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Toggle Haptics")

            // Battery pill
            HStack(spacing: 5) {
                Image(systemName: controller.batterySymbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(batteryTint)
                Text(controller.batteryPercentageText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Color.white.opacity(0.08))
            .clipShape(Capsule())
        }
    }

    private var batteryTint: Color {
        if controller.batteryState == .charging || controller.batteryState == .full {
            return .green
        }
        if controller.batteryLevel >= 0 && controller.batteryLevel < 0.2 {
            return .red
        }
        return .white.opacity(0.8)
    }

    private func statusBannerView(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 13))
                .foregroundColor(.orange)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.78))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.orange.opacity(0.12))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.orange.opacity(0.28), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Power Button

    private var powerButtonSection: some View {
        VStack(spacing: 16) {
            Button(action: controller.togglePower) {
                ZStack {
                    // Outer subtle ring
                    Circle()
                        .stroke(Color.white.opacity(0.09), lineWidth: 2)
                        .frame(width: 224, height: 224)

                    // Timer countdown ring
                    if controller.isOn && controller.autoOff != .off {
                        Circle()
                            .trim(from: 0, to: controller.timerProgress)
                            .stroke(
                                controller.activeAccentColor,
                                style: StrokeStyle(lineWidth: 4, lineCap: .round)
                            )
                            .frame(width: 224, height: 224)
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.9), value: controller.timerProgress)
                    }

                    // Active glow halo
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    controller.activeAccentColor.opacity(controller.isOn && controller.visualPulseOn ? 0.38 : 0.0),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 50,
                                endRadius: 112
                            )
                        )
                        .frame(width: 224, height: 224)

                    // Main tactile disc
                    Circle()
                        .fill(
                            controller.isOn
                            ? LinearGradient(
                                colors: [controller.activeAccentColor, controller.activeAccentColor.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [Color(white: 0.16), Color(white: 0.09)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 176, height: 176)
                        .overlay(
                            Circle()
                                .stroke(
                                    controller.isOn ? Color.white.opacity(0.45) : Color.white.opacity(0.14),
                                    lineWidth: 1.5
                                )
                        )
                        .shadow(
                            color: controller.isOn && controller.visualPulseOn
                                ? controller.activeAccentColor.opacity(0.55)
                                : .black.opacity(0.8),
                            radius: controller.isOn && controller.visualPulseOn ? 28 : 16,
                            y: 6
                        )

                    VStack(spacing: 8) {
                        Image(systemName: "power")
                            .font(.system(size: 52, weight: .semibold))
                            .foregroundColor(controller.isOn ? .black.opacity(0.88) : .white.opacity(0.88))

                        Text(controller.isOn ? "TAP TO OFF" : "TAP TO ON")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(1.6)
                            .foregroundColor(controller.isOn ? .black.opacity(0.65) : .white.opacity(0.45))
                    }
                }
            }
            .buttonStyle(ScalePressButtonStyle())
            .accessibilityLabel(controller.isOn ? "Turn Flashlight Off" : "Turn Flashlight On")

            if let countdown = controller.formattedRemaining, controller.isOn {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Auto-off in \(countdown)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                }
                .foregroundColor(controller.activeAccentColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(controller.activeAccentColor.opacity(0.14))
                .clipShape(Capsule())
            } else {
                Text(" ")
                    .font(.system(size: 12))
                    .padding(.vertical, 5)
            }
        }
    }

    // MARK: - Mode Selector

    private var modeSelector: some View {
        HStack(spacing: 8) {
            ForEach(FlashlightMode.allCases) { item in
                let selected = controller.mode == item
                Button {
                    controller.selectMode(item)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: item.symbolName)
                            .font(.system(size: 16, weight: .semibold))
                        Text(item.rawValue)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(selected ? .black : .white.opacity(0.68))
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(selected ? controller.activeAccentColor : Color.white.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(selected ? Color.clear : Color.white.opacity(0.08), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Contextual Control Card

    private var contextualControlCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch controller.mode {
            case .torch:
                torchControls
            case .strobe:
                strobeControls
            case .sos:
                sosControls
            case .screen:
                screenControls
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .center)
        .background(Color(white: 0.08))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var torchControls: some View {
        VStack(spacing: 12) {
            HStack {
                Label("BRIGHTNESS", systemImage: "sun.max.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Text("\(Int((controller.brightness * 100).rounded()))%")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(controller.activeAccentColor)
            }

            Slider(
                value: Binding(
                    get: { Double(controller.brightness) },
                    set: { controller.updateBrightness(Float($0)) }
                ),
                in: 0.05...1.0
            )
            .tint(controller.activeAccentColor)

            HStack(spacing: 8) {
                ForEach([0.25, 0.5, 0.75, 1.0] as [Float], id: \.self) { level in
                    let isSelected = abs(controller.brightness - level) < 0.03
                    Button {
                        controller.setBrightnessPreset(level)
                    } label: {
                        Text("\(Int(level * 100))%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(isSelected ? .black : .white.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(isSelected ? controller.activeAccentColor : Color.white.opacity(0.07))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var strobeControls: some View {
        VStack(spacing: 12) {
            HStack {
                Label("STROBE RATE", systemImage: "bolt.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Text("\(String(format: "%.0f", controller.strobeHz)) Hz")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(controller.activeAccentColor)
            }

            Slider(
                value: Binding(
                    get: { controller.strobeHz },
                    set: { controller.updateStrobeHz($0) }
                ),
                in: 1.0...15.0,
                step: 1.0
            )
            .tint(controller.activeAccentColor)

            HStack(spacing: 8) {
                let presets: [(String, Double)] = [("Slow", 2), ("Med", 6), ("Fast", 10), ("Max", 15)]
                ForEach(presets, id: \.0) { label, hz in
                    let isSelected = abs(controller.strobeHz - hz) < 0.5
                    Button {
                        controller.updateStrobeHz(hz)
                    } label: {
                        Text(label)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(isSelected ? .black : .white.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(isSelected ? controller.activeAccentColor : Color.white.opacity(0.07))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sosControls: some View {
        VStack(spacing: 14) {
            HStack {
                Label("DISTRESS BEACON (ITU MORSE)", systemImage: "waveform.path.ecg")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1.3)
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Text("SOS")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(controller.activeAccentColor)
            }

            HStack(spacing: 7) {
                // S (0,1,2)
                ForEach(0..<3, id: \.self) { idx in
                    sosSymbolView(isDash: false, active: controller.sosActiveSymbolIndex == idx)
                }
                Spacer().frame(width: 8)
                // O (3,4,5)
                ForEach(3..<6, id: \.self) { idx in
                    sosSymbolView(isDash: true, active: controller.sosActiveSymbolIndex == idx)
                }
                Spacer().frame(width: 8)
                // S (6,7,8)
                ForEach(6..<9, id: \.self) { idx in
                    sosSymbolView(isDash: false, active: controller.sosActiveSymbolIndex == idx)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 28)

            Text("Automatically loops · · · — — — · · · using hardware flash.")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.55))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sosSymbolView(isDash: Bool, active: Bool) -> some View {
        Capsule()
            .fill(active ? Color(red: 1.0, green: 0.30, blue: 0.25) : Color.white.opacity(0.18))
            .frame(width: isDash ? 30 : 12, height: 12)
            .shadow(color: active ? Color(red: 1.0, green: 0.30, blue: 0.25).opacity(0.9) : .clear, radius: 8)
            .scaleEffect(active ? 1.15 : 1.0)
            .animation(.easeOut(duration: 0.08), value: active)
    }

    private var screenControls: some View {
        VStack(spacing: 12) {
            HStack {
                Label("SCREEN LIGHT TONE", systemImage: "display")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Button(action: controller.openScreenOverlay) {
                    Text("Launch Full Screen")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(controller.screenTone.accentColor)
                        .clipShape(Capsule())
                }
            }

            HStack(spacing: 10) {
                ForEach(ScreenLightTone.allCases) { tone in
                    let selected = controller.screenTone == tone
                    Button {
                        controller.selectScreenTone(tone)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(tone.color)
                                .frame(width: 12, height: 12)
                                .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 1))
                            Text(tone.rawValue)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(selected ? .black : .white.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(selected ? tone.accentColor : Color.white.opacity(0.08))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Bottom Bar

    private var bottomUtilityBar: some View {
        HStack(spacing: 10) {
            // Auto-off selector chips
            HStack(spacing: 4) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.5))
                    .padding(.leading, 8)
                    .padding(.trailing, 2)

                ForEach(AutoOffDuration.allCases) { option in
                    let selected = controller.autoOff == option
                    Button {
                        controller.selectAutoOff(option)
                    } label: {
                        Text(option.label)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(selected ? .black : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(selected ? Color.white : Color.clear)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.white.opacity(0.07))
            .clipShape(Capsule())

            // Keep awake toggle
            Button(action: controller.toggleKeepAwake) {
                Image(systemName: controller.keepAwake ? "sun.min.fill" : "moon.zzz.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(controller.keepAwake ? controller.activeAccentColor : .white.opacity(0.45))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.07))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Keep Screen Awake")
        }
    }
}

// MARK: - Full-Screen Display Light Overlay

struct ScreenLightOverlay: View {
    @EnvironmentObject private var controller: FlashlightController
    @State private var showControls = true

    var body: some View {
        ZStack {
            controller.screenTone.color
                .opacity(Double(max(0.25, controller.screenBrightness)))
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls.toggle()
                    }
                }

            if showControls {
                VStack {
                    HStack {
                        Spacer()
                        Button(action: controller.closeScreenOverlay) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.black.opacity(0.45))
                                .clipShape(Circle())
                        }
                    }
                    .padding()

                    Spacer()

                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            ForEach(ScreenLightTone.allCases) { tone in
                                Button {
                                    controller.selectScreenTone(tone)
                                } label: {
                                    Text(tone.rawValue)
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                        .foregroundColor(controller.screenTone == tone ? .black : .white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(controller.screenTone == tone ? Color.white : Color.white.opacity(0.22))
                                        .clipShape(Capsule())
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Image(systemName: "sun.min.fill")
                                .foregroundColor(.white.opacity(0.8))
                            Slider(
                                value: Binding(
                                    get: { Double(controller.screenBrightness) },
                                    set: { controller.updateScreenBrightness(CGFloat($0)) }
                                ),
                                in: 0.1...1.0
                            )
                            .tint(.white)
                            Image(systemName: "sun.max.fill")
                                .foregroundColor(.white)
                        }
                    }
                    .padding(16)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .transition(.opacity)
            }
        }
        .statusBarHidden(true)
    }
}

struct ScalePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

#Preview {
    ContentView()
        .environmentObject(FlashlightController())
        .preferredColorScheme(.dark)
}
