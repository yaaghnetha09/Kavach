import SwiftUI

/// Route planner: runs the scoring pipeline and compares the safest route with the fastest one.
struct RouteView: View {
    let model: AppModel
    @State private var drawProgress = 1.0
    @State private var showDetails = false

    var body: some View {
        ScreenScroll {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(label: "Route planner", title: "Plan a safer commute")
                    .padding(.horizontal, 18)
                corridorPicker
                mapCard
                    .padding(.horizontal, 18)
                Group {
                    if model.planStage == 0 {
                        startBlock
                    } else if model.planStage < 6 {
                        pipelineCard
                    } else if let plan = model.plan {
                        results(plan)
                    }
                }
                .padding(.horizontal, 18)
            }
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .onChange(of: model.planStage) { _, stage in
            if stage == 5 {
                drawProgress = 0
                withAnimation(.easeOut(duration: 1.0)) { drawProgress = 1 }
            }
        }
    }

    // MARK: Corridor picker

    private var corridorPicker: some View {
        RowScroll(spacing: 10) {
            ForEach(model.world.corridors) { corridor in
                let selected = corridor.id == model.corridorIndex
                let from = model.world.places[corridor.origin]
                let to = model.world.places[corridor.destination]
                Button {
                    withAnimation(.easeInOut(duration: 0.5)) { model.selectCorridor(corridor.id) }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: from.symbol).font(.system(size: 10))
                            Text(from.name).font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(selected ? Palette.text : Palette.sub)
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .bold))
                            Text(to.name).font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(selected ? Palette.accent : Palette.dim)
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(selected ? Palette.accent.opacity(0.12) : Palette.card,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(selected ? Palette.accent.opacity(0.7) : Palette.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
    }

    // MARK: Map

    private var mapScene: MapScene {
        var scene = MapScene()
        let a = model.world.nodes[model.originPlace.node]
        let b = model.world.nodes[model.destinationPlace.node]
        var fit = [a, b]
        if let plan = model.plan {
            for option in plan.options { fit += option.points }
            let stage = model.planStage
            if stage >= 5 {
                for (index, option) in plan.options.enumerated() where index != plan.fastest && index != plan.safest {
                    scene.routes.append(MapRoute(id: 100 + index, points: option.points, style: .candidate))
                }
                if plan.fastest != plan.safest {
                    scene.routes.append(MapRoute(id: 1, points: plan.fastestRoute.points, style: .fastest))
                }
                scene.routes.append(MapRoute(id: 2, points: plan.safestRoute.points, style: .safest))
            } else if stage >= 1 {
                for (index, option) in plan.options.enumerated() {
                    scene.routes.append(MapRoute(id: 100 + index, points: option.points, style: .candidate))
                    guard stage >= 2 else { continue }
                    for (k, p) in option.waypoints.enumerated() {
                        let color = stage >= 3 ? Palette.risk(option.waypointRisk[k]) : Color.white.opacity(0.85)
                        scene.dots.append(MapDot(point: p, color: color))
                    }
                }
            }
        }
        scene.viewport = MapScene.viewport(fitting: fit, pad: 0.2)
        scene.markers = [
            MapMarker(id: model.originPlace.id, point: a, symbol: model.originPlace.symbol,
                      title: model.originPlace.name, color: Palette.blue),
            MapMarker(id: model.destinationPlace.id, point: b, symbol: model.destinationPlace.symbol,
                      title: model.destinationPlace.name, color: Palette.accent)
        ]
        scene.routeProgress = drawProgress
        return scene
    }

    private var mapCard: some View {
        ZStack(alignment: .topLeading) {
            CityMapView(model: model, scene: mapScene)
                .frame(height: 310)
            HStack(spacing: 8) {
                if model.planStage >= 5 {
                    legend("Safest", Palette.safe)
                    legend("Fastest", Palette.blue)
                } else {
                    legend("High risk", Palette.coral)
                    legend("Safe corridor", Palette.safe)
                }
                Spacer()
                Text("Risk map v\(model.modelVersion)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.sub)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Palette.ink.opacity(0.8), in: Capsule())
            }
            .padding(10)
        }
        .frame(height: 310)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
    }

    private func legend(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 14, height: 4)
            Text(text).font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.text)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Palette.ink.opacity(0.8), in: Capsule())
    }

    // MARK: Pipeline

    private struct Step: Identifiable {
        let id: Int
        let title: String
        let detail: String
    }

    private var steps: [Step] {
        let candidates = model.plan?.options.count ?? 0
        let waypoints = model.plan?.waypointCount ?? 0
        return [
            Step(id: 1, title: "Finding possible routes",
                 detail: candidates > 0 ? "\(candidates) routes between the two places" : "Every sensible way between the two places"),
            Step(id: 2, title: "Checking each route every 50 m",
                 detail: waypoints > 0 ? "\(waypoints) checkpoints" : "No stretch is skipped"),
            Step(id: 3, title: "Scoring each stretch for risk", detail: "Lighting, isolation and past incidents"),
            Step(id: 4, title: "Balancing time against safety", detail: "Your preference sets the weight"),
            Step(id: 5, title: "Picking the safest and the fastest", detail: "You choose which one to take")
        ]
    }

    private var startBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                model.findRoutes()
            } label: {
                Label("Find the safest route", systemImage: "sparkles")
            }
            .buttonStyle(PrimaryButtonStyle())
            pipelineList(active: 0)
        }
    }

    private var pipelineCard: some View {
        pipelineList(active: model.planStage)
    }

    private func pipelineList(active: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: active == 0 ? "How we choose" : "Analysing routes")
            ForEach(steps) { step in
                let done = active > step.id
                let current = active == step.id
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(done ? Palette.accent : (current ? Palette.accent.opacity(0.18) : Palette.cardHi))
                            .frame(width: 26, height: 26)
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                        } else {
                            Text("\(step.id)").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(current ? Palette.accent : Palette.dim)
                        }
                    }
                    .overlay(Circle().strokeBorder(current ? Palette.accent : .clear, lineWidth: 1.5))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(done || current ? Palette.text : Palette.sub)
                        Text(step.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.dim)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if current {
                        ProgressView().controlSize(.small).tint(Palette.accent)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
    }

    // MARK: Results

    @ViewBuilder
    private func results(_ plan: RoutePlan) -> some View {
        let safest = plan.safestRoute
        let fastest = plan.fastestRoute
        let same = plan.safest == plan.fastest

        VStack(alignment: .leading, spacing: 6) {
            if same {
                Text("Fastest route is the pick")
                    .font(.display(20))
                    .foregroundStyle(Palette.text)
                Text("With this preference, time counts for more than safety. Move the slider left to weigh safety more.")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Format.percent(plan.riskReduction))
                        .font(.display(34))
                        .foregroundStyle(Palette.safe)
                    Text("lower risk")
                        .font(.display(20))
                        .foregroundStyle(Palette.text)
                    Spacer(minLength: 0)
                    Text(String(format: "+%.1f min", plan.overheadMinutes))
                        .font(.number(18))
                        .foregroundStyle(Palette.amber)
                }
                Text(avoidText(fastest))
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(border: Palette.safe, padding: 16)

        HStack(alignment: .top, spacing: 10) {
            routeCard(safest, kind: .safest, recommended: true)
            routeCard(fastest, kind: .fastest, recommended: same)
        }

        Button {
            model.startCommute()
        } label: {
            Label("Start commute on the \(model.selectedKind.title.lowercased()) route", systemImage: "location.fill")
        }
        .buttonStyle(PrimaryButtonStyle(colors: model.selectedKind == .safest ? [Palette.safe, Palette.safeLight]
                                                                              : [Palette.blue, Palette.accentDeep],
                                        foreground: model.selectedKind == .safest ? Palette.ink : .white))

        preferenceCard

        Button {
            withAnimation(.easeInOut(duration: 0.25)) { showDetails.toggle() }
        } label: {
            HStack {
                Image(systemName: "info.circle").foregroundStyle(Palette.accent)
                Text("How these routes are scored")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.dim)
            }
            .card(padding: 14, radius: 16)
        }
        .buttonStyle(.plain)

        if showDetails {
            scoreCard(plan)
            candidateCard(plan)
            tierCard
        }
    }

    private func avoidText(_ fastest: RouteOption) -> String {
        if let lane = fastest.streetNames.first {
            return "The safest route stays on lit main roads and avoids \(lane), which the fastest route cuts through."
        }
        return "The safest route stays on lit main roads."
    }

    private func routeCard(_ route: RouteOption, kind: RouteKind, recommended: Bool) -> some View {
        let color = kind == .safest ? Palette.safe : Palette.blue
        let selected = model.selectedKind == kind
        return Button {
            model.selectedKind = kind
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionLabel(text: kind.title, color: color)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? color : Palette.dim)
                }
                Text(Format.minutes(route.minutes))
                    .font(.display(26))
                    .foregroundStyle(Palette.text)
                Text(Format.km(route.distance))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.sub)
                HStack {
                    Text("Risk score")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sub)
                    Spacer()
                    Text(Format.risk(route.meanRisk))
                        .font(.number(15))
                        .foregroundStyle(Palette.risk(route.meanRisk))
                }
                RiskBar(value: route.meanRisk)
                TierBar(shares: route.tierShare, height: 6)
                Text(route.exposure > 0 ? "\(Format.km(route.exposure)) in high risk zones" : "No stretch above risk 0.60")
                    .font(.system(size: 11))
                    .foregroundStyle(route.exposure > 0 ? Palette.coral : Palette.safe)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if recommended {
                    Pill(text: "Recommended", symbol: "star.fill", color: color, filled: true)
                } else {
                    Pill(text: "Shortest time", symbol: "bolt.fill", color: color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(border: selected ? color : nil, padding: 14, radius: 20,
                  fill: selected ? Palette.cardHi : Palette.card)
        }
        .buttonStyle(.plain)
    }

    private var preferenceText: String {
        if model.alpha < 0.2 { return "Safety first" }
        if model.alpha < 0.5 { return "Leaning to safety" }
        if model.alpha < 0.7 { return "Balanced" }
        return "Time first"
    }

    private var preferenceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: "Your preference")
                Spacer()
                Text(preferenceText)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.accent)
            }
            Slider(value: Binding(get: { model.alpha }, set: { model.setAlpha($0) }), in: 0...1, step: 0.05)
                .tint(Palette.accent)
            HStack {
                Label("Safety first", systemImage: "shield.fill").font(.system(size: 11)).foregroundStyle(Palette.dim)
                Spacer()
                Label("Time first", systemImage: "bolt.fill").font(.system(size: 11)).foregroundStyle(Palette.dim)
            }
            if abs(model.alpha - Router.defaultAlpha) < 0.01 {
                Text("After midnight the app leans toward safety by default.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.sub)
            }
        }
        .card(padding: 16)
    }

    private func scoreCard(_ plan: RoutePlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Route score")
            Text("J = α × time ÷ longest time + (1 − α) × mean risk")
                .font(.system(size: 14, weight: .semibold, design: .serif))
                .italic()
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(String(format: "Time weight α is %.2f. The route with the lowest J is recommended.", model.alpha))
                .font(.system(size: 12))
                .foregroundStyle(Palette.sub)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                scoreChip("J safest", plan.safestRoute.score, Palette.safe)
                scoreChip("J fastest", plan.fastestRoute.score, Palette.blue)
            }
        }
        .card(padding: 16)
    }

    private func scoreChip(_ label: String, _ value: Double, _ color: Color) -> some View {
        HStack {
            Text(label).font(.system(size: 12)).foregroundStyle(Palette.sub)
            Spacer()
            Text(String(format: "%.3f", value)).font(.number(15)).foregroundStyle(color)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(Palette.cardHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func candidateCard(_ plan: RoutePlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: "Routes compared")
                Spacer()
                Text(String(format: "%d checkpoints in %.1f ms", plan.waypointCount, plan.scoringMillis))
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.dim)
            }
            ForEach(Array(plan.options.enumerated()), id: \.offset) { index, option in
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 22, height: 22)
                        .background(index == plan.safest ? Palette.safe : (index == plan.fastest ? Palette.blue : Palette.dim),
                                    in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("\(Format.minutes(option.minutes)), \(Format.km(option.distance))")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            if index == plan.safest { Pill(text: "Safest", color: Palette.safe) }
                            if index == plan.fastest { Pill(text: "Fastest", color: Palette.blue) }
                        }
                        RiskBar(value: option.meanRisk, height: 5)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("risk \(Format.risk(option.meanRisk))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.risk(option.meanRisk))
                        Text(String(format: "J %.3f", option.score))
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.sub)
                    }
                }
            }
        }
        .card(padding: 16)
    }

    private var tierCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Risk levels on the map")
            ForEach(RiskTier.allCases, id: \.rawValue) { tier in
                let cluster = model.risk.tierOfCluster.firstIndex(of: tier) ?? 0
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 4).fill(Palette.tier(tier)).frame(width: 14, height: 14)
                    Text(tier.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Spacer()
                    Text("\(model.risk.zoneCount(in: tier)) zones")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sub)
                    Text(String(format: "risk %.2f", model.risk.hazards[cluster]))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.tier(tier))
                        .frame(width: 84, alignment: .trailing)
                }
            }
        }
        .card(padding: 16)
    }
}
