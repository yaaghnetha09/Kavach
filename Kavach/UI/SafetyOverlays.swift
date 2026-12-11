import SwiftUI

// MARK: 30 second check in

/// The haptic check in prompt. If it is not answered in 30 seconds the app escalates to SOS.
struct CheckInOverlay: View {
    let model: AppModel
    let prompt: CheckInPrompt

    var body: some View {
        let fraction = max(0, min(1, prompt.remaining / CheckInPrompt.window))
        let urgent = prompt.remaining <= 10
        let color = urgent ? Palette.coral : Palette.amber
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 16) {
                SectionLabel(text: "Safety check in", color: color)
                ZStack {
                    Circle().stroke(Color.white.opacity(0.10), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(Int(prompt.remaining.rounded(.up)))")
                            .font(.number(64))
                            .foregroundStyle(Palette.text)
                            .contentTransition(.numericText())
                        Text("seconds")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.sub)
                    }
                }
                .frame(width: 176, height: 176)
                .contentShape(Circle())
                .onTapGesture { model.fastForwardCheckIn() }
                .padding(.vertical, 6)

                Text("Are you okay?")
                    .font(.display(32))
                    .foregroundStyle(Palette.text)
                VStack(spacing: 6) {
                    Text(prompt.reason.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(color)
                    Text(prompt.reason.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.sub)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                Button {
                    model.confirmSafe()
                } label: {
                    Label("I am safe", systemImage: "checkmark.shield.fill")
                }
                .buttonStyle(PrimaryButtonStyle(colors: [Palette.safe, Palette.safeLight], foreground: Palette.ink))
                .padding(.top, 8)

                Button {
                    model.raiseSOS(prompt.reason.trigger)
                } label: {
                    Label("Send SOS now", systemImage: "light.beacon.max.fill")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.coral, fill: Palette.coral.opacity(0.14)))

                Text("No answer in 30 seconds raises an SOS and shares your live location with your trusted contacts.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.dim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(color.opacity(0.6), lineWidth: 1.5))
            .padding(.horizontal, 20)
        }
        .sensoryFeedback(.warning, trigger: Int(prompt.remaining))
    }
}

// MARK: SOS

struct SOSOverlay: View {
    let model: AppModel
    let alert: SOSAlert

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.42, green: 0.05, blue: 0.10), Color(red: 0.13, green: 0.03, blue: 0.07), Palette.ink],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Palette.red.opacity(0.25)).frame(width: 54, height: 54)
                        Image(systemName: "sos")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        SectionLabel(text: "SOS active", color: Palette.coral)
                        Text("Help is being alerted")
                            .font(.display(25))
                            .foregroundStyle(.white)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    Pill(text: "Trigger: \(alert.trigger.rawValue)", symbol: alert.trigger.symbol, color: Palette.coral)
                    Pill(text: alert.createdAt.formatted(date: .omitted, time: .shortened), symbol: "clock", color: Palette.sub)
                }

                ZStack(alignment: .bottomLeading) {
                    CityMapView(model: model, scene: scene, animated: true)
                        .frame(height: 168)
                        .allowsHitTesting(false)
                    HStack(spacing: 6) {
                        Image(systemName: "location.fill").font(.system(size: 11))
                        Text(alert.locationName).font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Palette.ink.opacity(0.85), in: Capsule())
                    .padding(10)
                }
                .frame(height: 168)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.coral.opacity(0.5), lineWidth: 1))

                VStack(alignment: .leading, spacing: 12) {
                    step(done: model.sosStage >= 1, active: model.sosStage == 0, title: "SOS alert created",
                         detail: "Trigger: \(alert.trigger.rawValue)")
                    step(done: model.sosStage >= 3, active: model.sosStage == 2,
                         title: "Trusted contacts notified",
                         detail: "\(min(model.sosDelivered, alert.contactNames.count)) of \(alert.contactNames.count) delivered")
                    if !alert.contactNames.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(Array(alert.contactNames.enumerated()), id: \.offset) { index, name in
                                let delivered = model.sosDelivered > index
                                HStack(spacing: 4) {
                                    Image(systemName: delivered ? "checkmark.circle.fill" : "circle.dotted")
                                        .font(.system(size: 11))
                                    Text(name.split(separator: " ").first.map(String.init) ?? name)
                                        .font(.system(size: 11, weight: .semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(delivered ? Palette.safe : Palette.dim)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.06), in: Capsule())
                            }
                        }
                        .padding(.leading, 34)
                    }
                    step(done: model.sosStage >= 3, active: false, title: "Live location link is active",
                         detail: model.sosStage >= 3 ? "Dispatched in \(alert.dispatchMillis) ms" : "Waiting for delivery")
                }
                .padding(14)
                .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel(text: "Message to contacts", color: Palette.sub)
                    Text("Kavach SOS: \(model.firstName) may need help \(alert.locationName.hasPrefix("near") ? "" : "at ")\(alert.locationName). Live location \(model.coordinates(alert.location)), updating every 5 s.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Spacer(minLength: 0)

                Button {
                    model.showToast("Calls are turned off in preview mode", symbol: "phone.fill")
                } label: {
                    Label("Call 112", systemImage: "phone.fill")
                }
                .buttonStyle(PrimaryButtonStyle(colors: [.white, Color(white: 0.88)], foreground: Palette.ink))

                Button {
                    model.resolveSOS()
                } label: {
                    Label("I am safe, stand down", systemImage: "hand.raised.fill")
                }
                .buttonStyle(SoftButtonStyle(color: .white, fill: Color.white.opacity(0.10)))
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .sensoryFeedback(.error, trigger: alert.id)
    }

    private var scene: MapScene {
        var scene = MapScene()
        let here = model.userLocation
        scene.viewport = MapScene.viewport(around: here, span: 1300)
        scene.beacon = here
        scene.beaconColor = Palette.coral
        scene.showLabels = false
        if let session = model.commute {
            scene.routes = [MapRoute(id: 1, points: session.path, style: .planned),
                            MapRoute(id: 2, points: session.trail + [session.position], style: .trail)]
        }
        return scene
    }

    private func step(done: Bool, active: Bool, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                if done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.safe)
                } else if active {
                    ProgressView().controlSize(.small).tint(.white)
                } else {
                    Image(systemName: "circle").foregroundStyle(Palette.dim)
                }
            }
            .font(.system(size: 18))
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.sub)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: Fake incoming call

/// A discreet way out: an incoming call screen started by a shake.
struct FakeCallOverlay: View {
    let model: AppModel
    let call: FakeCall

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.20, green: 0.17, blue: 0.33), Color(red: 0.06, green: 0.05, blue: 0.12)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                Text(call.phase == .active ? Format.clock(call.seconds) : "incoming call")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .monospacedDigit()
                    .padding(.top, 36)
                Text(call.caller)
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.top, 6)
                Text(call.label)
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 2)

                ZStack {
                    Circle().fill(Color.white.opacity(0.06)).frame(width: 170, height: 170)
                    Circle().fill(LinearGradient(colors: [Palette.blue, Palette.violet], startPoint: .topLeading,
                                                 endPoint: .bottomTrailing))
                        .frame(width: 128, height: 128)
                    Text(String(call.caller.prefix(1)))
                        .font(.system(size: 60, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(.top, 34)

                Spacer(minLength: 20)

                if call.phase == .active {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 22) {
                        control("mic.slash.fill", "Mute")
                        control("circle.grid.3x3.fill", "Keypad")
                        control("speaker.wave.3.fill", "Speaker")
                        control("plus", "Add call")
                        control("video.fill", "Video")
                        control("person.crop.circle", "Contacts")
                    }
                    .padding(.horizontal, 18)
                    callButton("phone.down.fill", Palette.red, "End") {
                        model.endCall()
                    }
                    .padding(.top, 30)
                } else {
                    HStack {
                        callButton("phone.down.fill", Palette.red, "Decline") {
                            model.endCall()
                        }
                        Spacer()
                        callButton("phone.fill", Palette.green, "Accept") {
                            model.acceptCall()
                        }
                    }
                    .padding(.horizontal, 44)
                }

                Text("Simulated call, started by: \(call.source)")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.35))
                    .padding(.top, 26)
                    .padding(.bottom, 14)
            }
            .padding(.horizontal, 20)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: Int(call.seconds * 1.4))
    }

    private func control(_ symbol: String, _ title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 24))
                .foregroundStyle(.white)
                .frame(width: 70, height: 70)
                .background(Color.white.opacity(0.13), in: Circle())
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private func callButton(_ symbol: String, _ color: Color, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(color, in: Circle())
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .buttonStyle(.plain)
    }
}
