import SwiftUI

/// Crowdsourced safety pins and the model refresh that learns from them.
struct CommunityView: View {
    let model: AppModel
    @State private var wide = false

    var body: some View {
        ScreenScroll {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(label: "Community", title: "Safety reports")
                mapCard
                HStack(spacing: 8) {
                    StatTile(value: "\(model.pins.count)", label: "community reports", color: Palette.accent)
                    StatTile(value: "\(model.pendingPins.count)", label: "waiting for tonight's update", color: Palette.amber)
                    StatTile(value: "v\(model.modelVersion)", label: "risk map version", color: Palette.blue)
                }
                Button {
                    model.page = .report
                } label: {
                    Label("Report a spot", systemImage: "plus.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                refreshCard
                feedCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
    }

    // MARK: Map

    private var mapScene: MapScene {
        var scene = MapScene()
        let here = model.userLocation
        if wide {
            scene.viewport = CGRect(x: 0, y: 0, width: CityWorld.size, height: CityWorld.size)
        } else {
            scene.viewport = MapScene.viewport(around: CGPoint(x: Double(here.x) + 150, y: Double(here.y) + 250), span: 2300)
        }
        scene.pins = model.pins
        scene.beacon = here
        scene.beaconColor = Palette.blue
        if let chosen = model.reportPoint {
            scene.markers = [MapMarker(id: -5, point: chosen, symbol: "mappin", title: "Report here", color: Palette.amber)]
        }
        return scene
    }

    private var mapCard: some View {
        ZStack(alignment: .top) {
            CityMapView(model: model, scene: mapScene, animated: true) { point in
                model.reportPoint = point
            }
            .frame(height: 330)
            VStack {
                HStack(spacing: 6) {
                    ForEach(PinType.allCases) { type in
                        HStack(spacing: 4) {
                            Circle().fill(Palette.pin(type)).frame(width: 8, height: 8)
                            Text(type.title).font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.text)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Palette.ink.opacity(0.82), in: Capsule())
                    }
                    Spacer(minLength: 0)
                }
                Spacer()
                HStack {
                    Text(model.reportPoint == nil ? "Tap the map to choose a spot" : "Spot chosen: \(model.describe(model.reportLocation))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Palette.ink.opacity(0.82), in: Capsule())
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.6)) { wide.toggle() }
                    } label: {
                        Label(wide ? "My area" : "Whole city", systemImage: wide ? "scope" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Palette.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
        .frame(height: 330)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
    }

    // MARK: Refresh

    private struct Step: Identifiable {
        let id: Int
        let label: String
        let title: String
        let detail: String
        let symbol: String
    }

    private var steps: [Step] {
        [
            Step(id: 1, label: "Report", title: "Collect new reports", detail: "Poor lighting, deserted stretch, verified safe spot",
                 symbol: "mappin.and.ellipse"),
            Step(id: 2, label: "Store", title: "Save the geotagged reports", detail: "\(model.pins.count) reports on the map",
                 symbol: "externaldrive.fill.badge.icloud"),
            Step(id: 3, label: "Refresh", title: "Recalculate street risk", detail: "Lighting, isolation and incident levels",
                 symbol: "arrow.triangle.2.circlepath"),
            Step(id: 4, label: "Improve", title: "Update route scoring", detail: "Routes use the new scores straight away",
                 symbol: "chart.dots.scatter")
        ]
    }

    private var refreshCard: some View {
        let stage = model.refreshStage
        let pending = model.pendingPins.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel(text: "Nightly map update")
                    Text(stage == 5 ? "The risk map is up to date" : "Reports become safer routes")
                        .font(.display(19))
                        .foregroundStyle(Palette.text)
                }
                Spacer()
                Pill(text: "Runs at 02:00", symbol: "moon.stars.fill", color: Palette.violet)
            }
            ForEach(steps) { step in
                let done = stage > step.id || stage == 5
                let current = stage == step.id
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(done ? Palette.accent.opacity(0.18) : (current ? Palette.amber.opacity(0.18) : Palette.cardHi))
                            .frame(width: 34, height: 34)
                        if current {
                            ProgressView().controlSize(.small).tint(Palette.amber)
                        } else {
                            Image(systemName: done ? "checkmark" : step.symbol)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(done ? Palette.accent : Palette.dim)
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(step.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(done || current ? Palette.text : Palette.sub)
                        Text(step.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.dim)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    SectionLabel(text: step.label, color: done ? Palette.accent : Palette.dim)
                }
            }

            if stage == 5, let result = model.refreshResult {
                resultBlock(result)
            }

            Button {
                model.runRefresh()
            } label: {
                Label(pending > 0 ? "Update the map now (\(pending) new)" : "The map has every report",
                      systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(SoftButtonStyle(color: pending > 0 ? Palette.accent : Palette.dim))
            .disabled(pending == 0 || (stage > 0 && stage < 5))
            .opacity(stage > 0 && stage < 5 ? 0.5 : 1)
        }
        .card(border: stage == 5 ? Palette.accent : nil, padding: 16)
    }

    private func resultBlock(_ result: RefreshResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(result.focusName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(Format.risk(result.focusBefore))
                    .font(.number(18))
                    .foregroundStyle(Palette.risk(result.focusBefore))
                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.dim)
                Text(Format.risk(result.focusAfter))
                    .font(.number(22))
                    .foregroundStyle(Palette.risk(result.focusAfter))
            }
            VStack(spacing: 5) {
                RiskBar(value: result.focusBefore, height: 6)
                RiskBar(value: result.focusAfter, height: 6)
            }
            HStack(spacing: 8) {
                mini("\(result.appliedCount)", "reports used")
                mini("\(result.zonesRetiered)", "areas re-rated")
                mini(String(format: "%.0f ms", result.durationMillis), "update time")
            }
            if let index = result.reroutedCorridor, let old = result.oldSafest, let new = result.newSafest {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Safest route changed")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.safe)
                    Text("\(model.world.corridorTitle(model.world.corridors[index])): \(Format.minutes(old.minutes)), \(Format.km(old.distance)) becomes \(Format.minutes(new.minutes)), \(Format.km(new.distance)), mean risk \(Format.risk(new.meanRisk)).")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sub)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        model.showReroutedCorridor()
                    } label: {
                        Label("See the new route", systemImage: "arrow.up.right")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.accent))
                }
            }
        }
        .padding(12)
        .background(Palette.ink.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func mini(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.number(15)).foregroundStyle(Palette.text)
            Text(label).font(.system(size: 10)).foregroundStyle(Palette.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Feed

    private var feed: [SafetyPin] {
        let fresh = model.pins.filter { $0.status != .baseline }.sorted { $0.hoursAgo < $1.hoursAgo }
        let older = model.pins.filter { $0.status == .baseline }.sorted { $0.hoursAgo < $1.hoursAgo }
        return Array((fresh + older).prefix(6))
    }

    private var feedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Latest reports")
            ForEach(feed) { pin in
                HStack(spacing: 10) {
                    IconBadge(symbol: pin.type.symbol, color: Palette.pin(pin.type), size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pin.isMine ? "\(pin.type.title) (you)" : pin.type.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text("\(model.describe(pin.position)), \(ago(pin.hoursAgo))\(pin.note.isEmpty ? "" : ". \(pin.note)")")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.sub)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    switch pin.status {
                    case .pending: Pill(text: "Pending", color: Palette.amber)
                    case .applied: Pill(text: "Added", color: Palette.safe)
                    case .baseline: Pill(text: "On the map", color: Palette.dim)
                    }
                }
            }
        }
        .card(padding: 16)
    }

    private func ago(_ hours: Double) -> String {
        if hours < 0.02 { return "just now" }
        if hours < 1 { return "\(max(1, Int(hours * 60))) min ago" }
        if hours < 48 { return "\(Int(hours)) h ago" }
        return "\(Int(hours / 24)) days ago"
    }
}

/// Form for a new safety pin.
struct ReportSheet: View {
    let model: AppModel
    @State private var type = PinType.poorLighting
    @State private var severity = 4
    @State private var note = ""

    private let severityWords = ["Minor", "Low", "Moderate", "High", "Severe"]

    var body: some View {
        ZStack {
            AppBackground()
            ScreenScroll {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(label: "New report", title: "Report a spot")
                        .padding(.top, 22)

                    ZStack(alignment: .bottomLeading) {
                        CityMapView(model: model, scene: scene, animated: true)
                            .frame(height: 150)
                            .allowsHitTesting(false)
                        HStack(spacing: 6) {
                            Image(systemName: "location.fill").font(.system(size: 11))
                            Text(model.describe(model.reportLocation)).font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Palette.ink.opacity(0.85), in: Capsule())
                        .padding(10)
                    }
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
                    Text(model.reportPoint == nil ? "Using your current location. Tap the Community map first to report another spot."
                                                 : "Using the spot you chose on the map.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.dim)

                    SectionLabel(text: "What did you see?")
                    VStack(spacing: 8) {
                        ForEach(PinType.allCases) { option in
                            Button {
                                type = option
                            } label: {
                                HStack(spacing: 12) {
                                    IconBadge(symbol: option.symbol, color: Palette.pin(option), size: 36)
                                    Text(option.title)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Palette.text)
                                    Spacer()
                                    Image(systemName: type == option ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(type == option ? Palette.pin(option) : Palette.dim)
                                }
                                .card(border: type == option ? Palette.pin(option) : nil, padding: 12, radius: 16)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack {
                        SectionLabel(text: "Severity")
                        Spacer()
                        Text("\(severity) of 5, \(severityWords[max(0, min(4, severity - 1))])")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.pin(type))
                    }
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { level in
                            Button {
                                severity = level
                            } label: {
                                Text("\(level)")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(level <= severity ? Palette.ink : Palette.sub)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(level <= severity ? Palette.pin(type) : Palette.cardHi,
                                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    TextField("Add a short note (optional)", text: $note)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.text)
                        .padding(14)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))

                    Button {
                        model.submitReport(type: type, severity: severity, note: note)
                    } label: {
                        Label("Submit the report", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Text("Your report joins the risk map at the next nightly update.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
    }

    private var scene: MapScene {
        var scene = MapScene()
        let here = model.reportLocation
        scene.viewport = MapScene.viewport(around: here, span: 1000)
        scene.beacon = here
        scene.beaconColor = Palette.pin(type)
        scene.pins = model.pins.filter { $0.status != .baseline }
        return scene
    }
}
