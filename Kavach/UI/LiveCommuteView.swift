import SwiftUI

/// Live commute: the cab moves along the chosen route while the off route and dwell rules watch it.
struct LiveCommuteView: View {
    let model: AppModel

    var body: some View {
        if let session = model.commute {
            ZStack {
                CityMapView(model: model, scene: scene(session), animated: true)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    hud(session)
                    Spacer(minLength: 0)
                    if session.phase == .arrived {
                        arrivedPanel(session)
                    } else {
                        monitorPanel(session)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 96)
            }
        }
    }

    // MARK: Map

    private func scene(_ session: CommuteSession) -> MapScene {
        var scene = MapScene()
        let span = 1500.0
        scene.viewport = MapScene.viewport(around: CGPoint(x: Double(session.position.x),
                                                           y: Double(session.position.y) + span * 0.36), span: span)
        let off = session.phase == .deviating || session.phase == .holding
        let recalculated = session.path.count != session.plannedPoints.count
        if off {
            scene.routes.append(MapRoute(id: 1, points: session.path, style: .planned))
            scene.routes.append(MapRoute(id: 2, points: session.detour, style: .detour))
        } else {
            if recalculated {
                scene.routes.append(MapRoute(id: 1, points: session.plannedPoints, style: .planned))
            }
            scene.routes.append(MapRoute(id: 3, points: session.path, style: session.kind == .safest ? .safest : .fastest))
        }
        scene.routes.append(MapRoute(id: 4, points: session.trail + [session.position], style: .trail))
        let destination = model.world.nodes[session.destinationNode]
        let placeID = model.world.places.first { $0.node == session.destinationNode }?.id ?? -1
        scene.markers = [MapMarker(id: placeID, point: destination, symbol: "flag.checkered",
                                   title: session.destinationName, color: Palette.accent)]
        scene.vehicle = session.position
        scene.vehicleHeading = session.heading
        scene.vehicleColor = statusColor(session)
        return scene
    }

    private func statusColor(_ session: CommuteSession) -> Color {
        switch session.phase {
        case .enRoute, .arrived: return Palette.safe
        case .stopped: return Palette.amber
        case .deviating, .holding: return session.crossTrack > AppModel.offRouteLimit ? Palette.coral : Palette.amber
        }
    }

    // MARK: Top bar

    private func hud(_ session: CommuteSession) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                IconBadge(symbol: "location.north.line.fill", color: Palette.accent, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("To \(session.destinationName)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                    Text("\(session.kind.title) route, \(Int(AppModel.timeScale))x preview")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.sub)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(session.phase == .arrived ? "Arrived" : Format.minutes(session.remainingMinutes))
                        .font(.number(19))
                        .foregroundStyle(Palette.text)
                    Text(session.phase == .arrived ? Format.clock(session.clock) : "\(Format.km(session.remainingMetres)) left")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.sub)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(LinearGradient(colors: [Palette.accentDeep, Palette.accentBright], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(5, geo.size.width * session.progress))
                }
            }
            .frame(height: 5)
        }
        .padding(14)
        .background(Palette.ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
    }

    // MARK: Monitor panel

    private func statusTitle(_ session: CommuteSession) -> String {
        switch session.phase {
        case .enRoute: return "On the planned route"
        case .stopped: return "Cab is stationary"
        case .deviating, .holding:
            return session.crossTrack > AppModel.offRouteLimit ? "Off route" : "Leaving the planned route"
        case .arrived: return "Arrived"
        }
    }

    private func monitorPanel(_ session: CommuteSession) -> some View {
        let color = statusColor(session)
        let offFraction = min(1, session.crossTrack / AppModel.offRouteLimit)
        let dwellFraction = min(1, session.dwell / AppModel.dwellLimit)
        let risky = session.currentRisk >= Router.riskThreshold
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(statusTitle(session))
                    .font(.display(18))
                    .foregroundStyle(Palette.text)
                Spacer(minLength: 4)
                Pill(text: "\(session.currentTier.title)  \(Format.risk(session.currentRisk))",
                     color: Palette.tier(session.currentTier))
            }

            HStack(alignment: .top, spacing: 10) {
                gauge(title: "Off route", value: "\(Int(session.crossTrack)) m", limit: "limit 350 m",
                      fraction: offFraction,
                      color: offFraction >= 1 ? Palette.coral : (offFraction > 0.5 ? Palette.amber : Palette.safe))
                gauge(title: "Dwell", value: Format.clock(session.dwell), limit: risky ? "limit 3:00, risky zone" : "safe zone, not flagged",
                      fraction: dwellFraction,
                      color: risky ? (dwellFraction >= 1 ? Palette.coral : Palette.amber) : Palette.dim)
            }

            HStack(spacing: 8) {
                Button {
                    model.simulateDeviation()
                } label: {
                    Label("Test detour", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.amber))
                .disabled(session.phase != .enRoute)
                .opacity(session.phase == .enRoute ? 1 : 0.45)

                Button {
                    model.toggleStop()
                } label: {
                    Label(session.phase == .stopped ? "Resume" : "Test stop",
                          systemImage: session.phase == .stopped ? "play.fill" : "pause.fill")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.blue))
                .disabled(!(session.phase == .enRoute || session.phase == .stopped))
                .opacity(session.phase == .enRoute || session.phase == .stopped ? 1 : 0.45)

                Button {
                    model.raiseSOS(.manual)
                } label: {
                    Label("SOS", systemImage: "light.beacon.max.fill")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.coral, fill: Palette.coral.opacity(0.16)))
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(session.events.prefix(2)) { event in
                    HStack(alignment: .top, spacing: 8) {
                        Text(Format.clock(event.clock))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.dim)
                        Text(event.text)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.level(event.level))
                            .lineLimit(1)
                    }
                }
            }

            HStack {
                Text("Location checked every 5 s, \(session.gpsChecks) checks so far")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.dim)
                Spacer()
                Button("End trip") {
                    model.endCommute()
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.sub)
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Palette.ink.opacity(0.93), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(color.opacity(0.5), lineWidth: 1))
    }

    private func gauge(title: String, value: String, limit: String, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(text: title, color: Palette.sub)
                Spacer()
                Text(value)
                    .font(.number(16))
                    .foregroundStyle(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(color).frame(width: max(6, geo.size.width * fraction))
                }
            }
            .frame(height: 6)
            Text(limit)
                .font(.system(size: 10))
                .foregroundStyle(Palette.dim)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Arrival

    private func arrivedPanel(_ session: CommuteSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Palette.safe)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Arrived safely")
                        .font(.display(22))
                        .foregroundStyle(Palette.text)
                    Text(session.destinationName)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.sub)
                }
            }
            HStack(spacing: 8) {
                StatTile(value: Format.minutes(session.clock / 60), label: "trip time", color: Palette.accent)
                StatTile(value: Format.risk(session.meanRiskSoFar), label: "mean risk on the way",
                         color: Palette.risk(session.meanRiskSoFar))
                StatTile(value: "\(session.alertsRaised + session.checkInsAnswered)", label: "check ins and alerts",
                         color: Palette.amber)
            }
            Button {
                model.endCommute()
            } label: {
                Label("Finish", systemImage: "checkmark")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(16)
        .background(Palette.ink.opacity(0.93), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Palette.safe.opacity(0.5), lineWidth: 1))
    }
}
