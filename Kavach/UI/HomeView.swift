import SwiftUI

struct HomeView: View {
    let model: AppModel

    var body: some View {
        ScreenScroll {
            VStack(alignment: .leading, spacing: 18) {
                header
                protectionCard
                planCard
                quickActions
                contactsCard
                nearbyCard
                tools
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
    }

    // MARK: Header

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 5 { return "Late night" }
        if hour < 12 { return "Good morning" }
        if hour < 17 { return "Good afternoon" }
        return "Good evening"
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: greeting)
                Text(model.firstName)
                    .font(.display(32))
                    .foregroundStyle(Palette.text)
            }
            Spacer()
            Button {
                model.page = .profile
            } label: {
                Text(String(model.firstName.prefix(1)))
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(LinearGradient(colors: [Palette.accentDeep, Palette.accentBright], startPoint: .topLeading,
                                               endPoint: .bottomTrailing), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile and trusted contacts")
        }
    }

    // MARK: Protection status

    private var protectionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let commute = model.commute {
                HStack(spacing: 12) {
                    IconBadge(symbol: "location.north.line.fill", color: Palette.accent, size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Commute in progress")
                            .font(.display(19))
                            .foregroundStyle(Palette.text)
                        Text("To \(commute.destinationName), \(Format.minutes(commute.remainingMinutes)) left")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.sub)
                    }
                    Spacer()
                }
                ProgressView(value: commute.progress)
                    .tint(Palette.accent)
                Button {
                    model.tab = .route
                } label: {
                    Label("Open live view", systemImage: "arrow.up.right")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.accent))
            } else {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Palette.accent.opacity(0.14)).frame(width: 58, height: 58)
                        Circle().strokeBorder(Palette.accent.opacity(0.5), lineWidth: 1.5).frame(width: 58, height: 58)
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(Palette.accent)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("You are protected")
                            .font(.display(21))
                            .foregroundStyle(Palette.text)
                        Text("\(armedCount) safeguards on, \(model.contacts.count) trusted contacts")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.sub)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    Pill(text: model.voiceGuardOn ? "Voice guard on" : "Voice guard off", symbol: "waveform",
                         color: model.voiceGuardOn ? Palette.accent : Palette.dim)
                    Pill(text: model.shakeEnabled ? "Shake on" : "Shake off", symbol: "iphone.radiowaves.left.and.right",
                         color: model.shakeEnabled ? Palette.blue : Palette.dim)
                    Pill(text: model.checkInTimer == nil ? "Check in off" : "Check in \(model.checkInMinutes) min",
                         symbol: "timer", color: model.checkInTimer == nil ? Palette.dim : Palette.amber)
                }
            }
        }
        .card(border: Palette.accent, padding: 16)
    }

    private var armedCount: Int {
        (model.voiceGuardOn ? 1 : 0) + (model.shakeEnabled ? 1 : 0) + (model.checkInTimer == nil ? 0 : 1) + 1
    }

    // MARK: Plan

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                CityMapView(model: model, scene: overview)
                    .frame(height: 176)
                    .allowsHitTesting(false)
                LinearGradient(colors: [.clear, Palette.card.opacity(0.95)], startPoint: .center, endPoint: .bottom)
                HStack(spacing: 8) {
                    Pill(text: "Live risk map", symbol: "map.fill", color: Palette.accent)
                    Pill(text: "\(model.pins.count) community reports", symbol: "mappin", color: Palette.amber)
                }
                .padding(12)
            }
            .frame(height: 176)
            .clipped()

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(text: "Before you leave")
                Text("Plan a safer commute")
                    .font(.display(22))
                    .foregroundStyle(Palette.text)
                HStack(spacing: 10) {
                    Image(systemName: model.originPlace.symbol).foregroundStyle(Palette.blue)
                    Text(model.originPlace.name)
                    Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.dim)
                    Image(systemName: model.destinationPlace.symbol).foregroundStyle(Palette.accent)
                    Text(model.destinationPlace.name)
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.sub)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Button {
                    model.tab = .route
                    if model.commute == nil, model.planStage == 0 { model.findRoutes() }
                } label: {
                    Label("Find the safest route", systemImage: "sparkles")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(16)
        }
        .background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
    }

    private var overview: MapScene {
        var scene = MapScene()
        scene.viewport = CGRect(x: 250, y: 150, width: 5500, height: 2500)
        scene.showLabels = false
        return scene
    }

    // MARK: Quick actions

    private var quickActions: some View {
        HStack(spacing: 10) {
            quick("Fake call", "phone.arrow.down.left.fill", Palette.blue) {
                model.triggerFakeCall(source: "Home")
            }
            quick("SOS", "light.beacon.max.fill", Palette.coral) {
                model.tab = .shield
            }
            quick("Report", "mappin.and.ellipse", Palette.amber) {
                model.tab = .community
                model.page = .report
            }
            quick("Ask", "bubble.left.and.text.bubble.right.fill", Palette.accent) {
                model.tab = .assist
            }
        }
    }

    private func quick(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(height: 24)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(color.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: Trusted contacts

    private var contactsCard: some View {
        Button {
            model.page = .profile
        } label: {
            HStack(spacing: 12) {
                HStack(spacing: -10) {
                    ForEach(model.contacts.prefix(4)) { contact in
                        Text(contact.initials)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(LinearGradient(colors: [Palette.accentDeep, Palette.accentBright],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                            .overlay(Circle().strokeBorder(Palette.card, lineWidth: 2))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Trusted contacts")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text(model.contacts.isEmpty ? "Add someone who should be alerted"
                                                : model.contacts.map { $0.name.split(separator: " ").first.map(String.init) ?? $0.name }.joined(separator: ", "))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.dim)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: Around you

    private struct Spot: Identifiable {
        let id: Int
        let title: String
        let place: String
        let metres: Double
    }

    private var nearbySpots: [Spot] {
        let here = model.userLocation
        return model.pins
            .filter { $0.type == .safeSpot }
            .map { Spot(id: $0.id, title: $0.note.isEmpty ? "Verified safe spot" : $0.note,
                        place: model.describe($0.position), metres: Geo.dist($0.position, here)) }
            .sorted { $0.metres < $1.metres }
            .prefix(3)
            .map { $0 }
    }

    private var nearbyCard: some View {
        let here = model.userLocation
        let risk = model.risk.risk(at: here)
        let waiting = model.pendingPins.filter { Geo.dist($0.position, here) < 600 }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel(text: "Around you")
                    Text(model.describe(here))
                        .font(.display(19))
                        .foregroundStyle(Palette.text)
                }
                Spacer()
                Pill(text: "\(model.risk.tier(at: here).title)  \(Format.risk(risk))", color: Palette.risk(risk))
            }
            ForEach(nearbySpots) { spot in
                HStack(spacing: 12) {
                    IconBadge(symbol: "checkmark.shield.fill", color: Palette.safe, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(spot.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                        Text(spot.place)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.sub)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Format.km(spot.metres))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.text)
                        Text("\(max(1, Int((spot.metres / 80).rounded()))) min walk")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.dim)
                    }
                }
            }
            if waiting > 0 {
                Button {
                    model.tab = .community
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.amber)
                        Text("\(waiting) new \(waiting == 1 ? "report" : "reports") near you")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.dim)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Palette.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .card(padding: 16)
    }

    // MARK: Safety tools

    private struct Tool: Identifiable {
        let id: Int
        let title: String
        let detail: String
        let symbol: String
        let color: Color
        let tab: AppTab
    }

    private var toolList: [Tool] {
        [
            Tool(id: 1, title: "Safest route", detail: "Avoids dark and deserted stretches",
                 symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", color: Palette.accent, tab: .route),
            Tool(id: 2, title: "Trip monitoring", detail: "Alerts if the cab leaves the route or stops too long",
                 symbol: "arrow.triangle.turn.up.right.diamond.fill", color: Palette.blue, tab: .route),
            Tool(id: 3, title: "Fake call", detail: "Shake the phone to get an incoming call",
                 symbol: "iphone.radiowaves.left.and.right", color: Palette.amber, tab: .shield),
            Tool(id: 4, title: "Voice SOS and check ins", detail: "Say \"Code Red Kavach\" to alert your contacts",
                 symbol: "waveform", color: Palette.coral, tab: .shield),
            Tool(id: 5, title: "Community reports", detail: "See and report unsafe spots near you",
                 symbol: "mappin.and.ellipse", color: Palette.safe, tab: .community),
            Tool(id: 6, title: "Safety assistant", detail: "Your rights, helplines and first aid",
                 symbol: "bubble.left.and.text.bubble.right.fill", color: Palette.accentSoft, tab: .assist)
        ]
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Safety tools")
            VStack(spacing: 0) {
                ForEach(toolList) { item in
                    Button {
                        model.tab = item.tab
                    } label: {
                        HStack(spacing: 12) {
                            IconBadge(symbol: item.symbol, color: item.color, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.text)
                                Text(item.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Palette.sub)
                            }
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Palette.dim)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if item.id != 6 {
                        Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 50)
                    }
                }
            }
            .card(padding: 14)
        }
    }
}
