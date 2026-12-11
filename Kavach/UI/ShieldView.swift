import SwiftUI

/// Hands free safety tools: manual SOS, voice wake phrase, shake for a fake call and the check in timer.
struct ShieldView: View {
    @Bindable var model: AppModel
    @State private var holding = false

    var body: some View {
        ScreenScroll {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(label: "Always on protection", title: "Shield")
                sosCard
                voiceCard
                shakeCard
                timerCard
                triggerCard
                if !model.alerts.isEmpty { historyCard }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
    }

    // MARK: Manual SOS

    private var sosCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Palette.red.opacity(0.18)).frame(width: 92, height: 92)
                Circle()
                    .trim(from: 0, to: holding ? 1 : 0)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 86, height: 86)
                Circle()
                    .fill(LinearGradient(colors: [Palette.coral, Palette.red], startPoint: .top, endPoint: .bottom))
                    .frame(width: 72, height: 72)
                    .shadow(color: Palette.red.opacity(0.6), radius: holding ? 22 : 12)
                Text("SOS")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .scaleEffect(holding ? 0.94 : 1)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 1.0) {
                holding = false
                model.raiseSOS(.manual)
            } onPressingChanged: { pressing in
                withAnimation(pressing ? .linear(duration: 1.0) : .easeOut(duration: 0.2)) { holding = pressing }
            }
            .accessibilityLabel("Hold for SOS")

            VStack(alignment: .leading, spacing: 5) {
                Text("Hold for SOS")
                    .font(.display(21))
                    .foregroundStyle(Palette.text)
                Text("Press and hold for one second. Your \(model.contacts.count) trusted contacts get your live location.")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .card(border: Palette.coral, padding: 16)
    }

    // MARK: Voice guard

    private var voiceCard: some View {
        let heard = model.voicePhase == .heard
        let color = heard ? Palette.coral : Palette.accent
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(symbol: "waveform", color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Voice guard")
                        .font(.display(19))
                        .foregroundStyle(Palette.text)
                    Text(model.voiceGuardOn ? (heard ? "Wake phrase detected" : "Listening for the wake phrase") : "Switched off")
                        .font(.system(size: 12))
                        .foregroundStyle(heard ? Palette.coral : Palette.sub)
                }
                Spacer()
                Toggle("Voice guard", isOn: Binding(get: { model.voiceGuardOn }, set: { model.setVoiceGuard($0) }))
                    .labelsHidden()
                    .tint(Palette.accent)
            }
            VoiceWave(active: model.voiceGuardOn, excited: heard, color: color)
                .frame(height: 54)
            HStack(spacing: 8) {
                Image(systemName: "quote.opening").font(.system(size: 12)).foregroundStyle(Palette.dim)
                Text(heard && !model.heardText.isEmpty ? model.heardText : "Code Red Kavach")
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .italic()
                    .foregroundStyle(heard ? Palette.coral : Palette.text)
                Spacer()
                if heard { Pill(text: "Matched", symbol: "checkmark", color: Palette.coral, filled: true) }
            }
            Button {
                model.simulateWakePhrase()
            } label: {
                Label("Test the wake phrase", systemImage: "mic.fill")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.accent))
            .disabled(!model.voiceGuardOn || heard)
            .opacity(model.voiceGuardOn && !heard ? 1 : 0.45)
            Text("The wake phrase is recognised on the phone itself, hands free.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
    }

    // MARK: Shake

    private var shakeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(symbol: "iphone.radiowaves.left.and.right", color: Palette.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Shake for a fake call")
                        .font(.display(19))
                        .foregroundStyle(Palette.text)
                    Text("Three firm shakes within about a second")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sub)
                }
                Spacer()
                Toggle("Shake trigger", isOn: $model.shakeEnabled)
                    .labelsHidden()
                    .tint(Palette.blue)
            }
            ZStack(alignment: .topTrailing) {
                AccelGraph(samples: model.accel)
                    .frame(height: 92)
                Pill(text: "Peaks \(min(3, model.shakePeaks)) of 3", color: model.shakePeaks > 0 ? Palette.amber : Palette.dim)
                    .padding(8)
            }
            .background(Palette.ink.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack(spacing: 8) {
                Text("Caller")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.sub)
                ForEach(["Dad", "Mom", "Office"], id: \.self) { name in
                    Button {
                        model.callerName = name
                    } label: {
                        Text(name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(model.callerName == name ? Palette.ink : Palette.text)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(model.callerName == name ? Palette.blue : Palette.cardHi, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            Button {
                model.simulateShake()
            } label: {
                Label("Test shake detection", systemImage: "hand.wave.fill")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.blue))
            .disabled(!model.shakeEnabled)
            .opacity(model.shakeEnabled ? 1 : 0.45)
            Text("Shake the phone firmly to get an incoming call from any screen.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
    }

    // MARK: Check in timer

    private var timerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(symbol: "timer", color: Palette.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check in timer")
                        .font(.display(19))
                        .foregroundStyle(Palette.text)
                    Text("A missed check in raises an SOS")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sub)
                }
                Spacer()
                if let left = model.checkInTimer {
                    Text(Format.clock(left))
                        .font(.number(24))
                        .foregroundStyle(Palette.amber)
                        .monospacedDigit()
                }
            }
            HStack(spacing: 8) {
                ForEach([10, 15, 30], id: \.self) { minutes in
                    Button {
                        model.checkInMinutes = minutes
                        if model.checkInTimer != nil { model.startCheckInTimer() }
                    } label: {
                        Text("\(minutes) min")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(model.checkInMinutes == minutes ? Palette.ink : Palette.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(model.checkInMinutes == minutes ? Palette.amber : Palette.cardHi,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let left = model.checkInTimer {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule().fill(Palette.amber)
                            .frame(width: max(6, geo.size.width * (1 - left / Double(model.checkInMinutes * 60))))
                    }
                }
                .frame(height: 6)
            }
            Button {
                if model.checkInTimer == nil { model.startCheckInTimer() } else { model.stopCheckInTimer() }
            } label: {
                Label(model.checkInTimer == nil ? "Start the check in timer" : "Stop the timer",
                      systemImage: model.checkInTimer == nil ? "play.fill" : "stop.fill")
            }
            .buttonStyle(SoftButtonStyle(color: Palette.amber))
            Text("You get a 30 second prompt when the timer ends. This preview runs the clock at 60x.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
    }

    // MARK: Trigger summary

    private struct Trigger: Identifiable {
        let id: Int
        let title: String
        let rule: String
        let result: String
        let symbol: String
        let color: Color
    }

    private var triggers: [Trigger] {
        [
            Trigger(id: 1, title: "GPS deviation", rule: "More than 350 m from the planned safe route",
                    result: "Check in prompt", symbol: "arrow.triangle.turn.up.right.diamond.fill", color: Palette.blue),
            Trigger(id: 2, title: "Stationary dwell", rule: "Less than 15 m movement for 180 s in a high risk zone",
                    result: "Check in prompt", symbol: "pause.circle.fill", color: Palette.amber),
            Trigger(id: 3, title: "Voice or check in", rule: "Wake phrase heard, or a scheduled check in missed",
                    result: "SOS and live location", symbol: "waveform", color: Palette.coral),
            Trigger(id: 4, title: "Shake gesture", rule: "3 peaks above 2.4 g within 1.2 seconds",
                    result: "Fake incoming call", symbol: "iphone.radiowaves.left.and.right", color: Palette.accent)
        ]
    }

    private var triggerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "How alerts work")
            ForEach(triggers) { trigger in
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(symbol: trigger.symbol, color: trigger.color, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(trigger.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text(trigger.rule)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.sub)
                            .fixedSize(horizontal: false, vertical: true)
                        Pill(text: trigger.result, symbol: "arrow.right", color: trigger.color)
                    }
                    Spacer(minLength: 0)
                }
            }
            Text("Off route and dwell alerts start a 30 second haptic check in. No answer means automatic escalation.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.amber)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
    }

    // MARK: History

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Recent alerts")
            ForEach(model.alerts.prefix(4)) { alert in
                HStack(spacing: 10) {
                    IconBadge(symbol: alert.trigger.symbol, color: alert.resolved ? Palette.safe : Palette.coral, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(alert.trigger.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text("\(alert.locationName), \(alert.createdAt.formatted(date: .omitted, time: .shortened))")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.sub)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Pill(text: alert.resolved ? "Resolved" : "Active", color: alert.resolved ? Palette.safe : Palette.coral)
                }
            }
        }
        .card(padding: 16)
    }
}

/// Animated bars that stand in for the microphone level.
struct VoiceWave: View {
    let active: Bool
    let excited: Bool
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let count = 34
                let gap = size.width / Double(count)
                for i in 0..<count {
                    let x = gap * (Double(i) + 0.5)
                    let envelope = 0.35 + 0.65 * sin(Double(i) / Double(count - 1) * .pi)
                    let wobble = 0.5 + 0.5 * sin(t * (excited ? 11 : 4.2) + Double(i) * 0.9) * cos(t * 2.3 + Double(i) * 0.37)
                    let level = active ? (excited ? 0.35 + 0.65 * wobble : 0.10 + 0.32 * wobble) : 0.06
                    let h = max(3, size.height * level * envelope)
                    let rect = CGRect(x: x - gap * 0.28, y: (size.height - h) / 2, width: gap * 0.56, height: h)
                    context.fill(Path(roundedRect: rect, cornerRadius: gap * 0.28),
                                 with: .color(color.opacity(active ? 0.9 : 0.3)))
                }
            }
        }
    }
}

/// Acceleration magnitude over the last three seconds with the 2.4 g threshold.
struct AccelGraph: View {
    let samples: [Double]

    var body: some View {
        Canvas { context, size in
            let top = 3.6
            func y(_ g: Double) -> Double { size.height - 8 - (size.height - 16) * min(top, max(0, g)) / top }
            let threshold = y(2.4)
            var dash = Path()
            dash.move(to: CGPoint(x: 0, y: threshold))
            dash.addLine(to: CGPoint(x: size.width, y: threshold))
            context.stroke(dash, with: .color(Palette.amber.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            context.draw(Text("2.4 g").font(.system(size: 9, weight: .bold)).foregroundColor(Palette.amber),
                         at: CGPoint(x: 6, y: threshold - 8), anchor: .leading)
            var base = Path()
            base.move(to: CGPoint(x: 0, y: y(1)))
            base.addLine(to: CGPoint(x: size.width, y: y(1)))
            context.stroke(base, with: .color(Color.white.opacity(0.10)), lineWidth: 1)
            context.draw(Text("1 g").font(.system(size: 9)).foregroundColor(Palette.dim),
                         at: CGPoint(x: 6, y: y(1) + 8), anchor: .leading)
            guard samples.count > 1 else { return }
            var line = Path()
            for (index, value) in samples.enumerated() {
                let p = CGPoint(x: size.width * Double(index) / Double(samples.count - 1), y: y(value))
                if index == 0 { line.move(to: p) } else { line.addLine(to: p) }
            }
            context.stroke(line, with: .color(Palette.blue), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
            for (index, value) in samples.enumerated() where value > 2.4 {
                let isPeak = (index == 0 || samples[index - 1] <= value) && (index == samples.count - 1 || samples[index + 1] < value)
                guard isPeak else { continue }
                let p = CGPoint(x: size.width * Double(index) / Double(samples.count - 1), y: y(value))
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Palette.coral))
            }
        }
    }
}
