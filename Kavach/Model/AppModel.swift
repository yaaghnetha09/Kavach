import Foundation
import CoreGraphics
import Observation

/// App state. The engine (city, K-Means risk model, router) runs on the device; the cloud services of the
/// real system (Firebase, the Node.js API, Vertex AI) are represented by local data and short delays.
@Observable
final class AppModel {
    // MARK: Engine
    let world: CityWorld
    private(set) var risk: RiskModel
    private(set) var router: Router
    private(set) var modelVersion = 12
    private(set) var heat: CGImage?

    // MARK: Session
    var isSignedIn = false
    var isSigningIn = false
    var userName = "Ananya Rao"
    var userPhone = "+919845098450"
    var tab = AppTab.home
    var page: AppPage?
    var toast: Toast?
    var contacts = SeedData.contacts

    // MARK: Route planning
    var corridorIndex = 0
    var alpha = Router.defaultAlpha
    var plan: RoutePlan?
    /// 0 idle, 1 to 5 while the scoring pipeline runs, 6 when the ranked routes are ready.
    var planStage = 0
    var selectedKind = RouteKind.safest

    // MARK: Commute and escalation
    var commute: CommuteSession?
    var checkIn: CheckInPrompt?
    var sos: SOSAlert?
    /// 0 writing the alert, 1 alert stored, 2 notifying contacts, 3 live location shared.
    var sosStage = 0
    var sosDelivered = 0
    var alerts: [SOSAlert] = []

    // MARK: Shield
    var fakeCall: FakeCall?
    var shakeEnabled = true
    var callerName = "Dad"
    /// Last three seconds of acceleration magnitude in g, sampled at 50 Hz.
    var accel = [Double](repeating: 1, count: 150)
    var shakePeaks = 0
    var voiceGuardOn = true
    var voicePhase = VoicePhase.listening
    var heardText = ""
    var checkInMinutes = 15
    /// Seconds left until the next scheduled check in, on the commute clock.
    var checkInTimer: Double?

    // MARK: Community
    var pins: [SafetyPin]
    var reportPoint: CGPoint?
    /// 0 idle, 1 to 4 while the refresh runs, 5 when the new weights are live.
    var refreshStage = 0
    var refreshResult: RefreshResult?

    // MARK: Assistant
    var messages: [ChatMessage]
    var assistantTyping = false

    // MARK: Private simulation state
    @ObservationIgnored private var nextID = 1000
    @ObservationIgnored private var signalClock = 0.0
    @ObservationIgnored private var signalCarry = 0.0
    @ObservationIgnored private var pulseTimes: [Double] = []
    @ObservationIgnored private var peakTimes: [Double] = []
    @ObservationIgnored private var lastPeak = -10.0
    @ObservationIgnored private var noise = SeededRNG(seed: 99)
    @ObservationIgnored private var pendingShakeSource = "Shake gesture"

    init() {
        let world = CityWorld()
        let pins = SeedData.pins(world: world)
        let model = RiskModel(world: world, pins: pins)
        self.world = world
        self.pins = pins
        self.risk = model
        self.router = Router(world: world, model: model)
        self.heat = HeatMap.image(for: model)
        self.messages = [ChatMessage(id: 1, isUser: false, text: Knowledge.greeting)]
    }

    func makeID() -> Int {
        nextID += 1
        return nextID
    }

    func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }

    func showToast(_ text: String, symbol: String = "checkmark.circle.fill") {
        let item = Toast(id: makeID(), text: text, symbol: symbol)
        toast = item
        Task {
            await pause(2.6)
            if toast == item { toast = nil }
        }
    }

    // MARK: Session

    var firstName: String { userName.split(separator: " ").first.map(String.init) ?? userName }

    func signIn() {
        guard !isSigningIn else { return }
        isSigningIn = true
        Task {
            await pause(1.0)
            isSigningIn = false
            isSignedIn = true
        }
    }

    func signOut() {
        commute = nil
        checkIn = nil
        sos = nil
        fakeCall = nil
        page = nil
        tab = .home
        isSignedIn = false
    }

    func addContact(name: String, relation: String, phone: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard contacts.count < 5, !trimmed.isEmpty, Self.isE164(phone) else { return false }
        contacts.append(TrustedContact(id: makeID(), name: trimmed,
                                       relation: relation.isEmpty ? "Contact" : relation, phone: phone))
        return true
    }

    func removeContact(_ id: Int) {
        contacts.removeAll { $0.id == id }
    }

    /// E.164: a plus sign, then 8 to 15 digits, the first one not zero.
    static func isE164(_ phone: String) -> Bool {
        guard phone.hasPrefix("+") else { return false }
        let digits = phone.dropFirst()
        guard digits.count >= 8, digits.count <= 15, digits.first != "0" else { return false }
        return digits.allSatisfy { $0.isASCII && $0.isNumber }
    }

    static func pretty(_ phone: String) -> String {
        guard phone.hasPrefix("+91"), phone.count == 13 else { return phone }
        let digits = Array(phone.dropFirst(3))
        return "+91 " + String(digits[0..<5]) + " " + String(digits[5..<10])
    }

    // MARK: Places

    var corridor: Corridor { world.corridors[max(0, min(world.corridors.count - 1, corridorIndex))] }
    var originPlace: Place { world.places[corridor.origin] }
    var destinationPlace: Place { world.places[corridor.destination] }

    /// Where the phone is when no commute is running: on Station Service Road, behind the metro station.
    var userLocation: CGPoint {
        if let commute { return commute.position }
        return world.serviceRoad.count > 1 ? world.serviceRoad[1] : world.nodes[originPlace.node]
    }

    /// Latitude and longitude text for a point of the demo city, anchored on Bengaluru.
    func coordinates(_ p: CGPoint) -> String {
        let lat = 12.9980 - Double(p.y) / 111_000
        let lon = 77.5600 + Double(p.x) / 108_500
        return String(format: "%.4f N, %.4f E", lat, lon)
    }

    /// A readable name for a point on the map.
    func describe(_ p: CGPoint) -> String {
        if Geo.distToPolyline(p, world.serviceRoad) < 130 { return "Station Service Road" }
        let laneNames = ["Industrial Estate Lane", "Market Yard Lane", "Lake Bund Road", "Campus Back Road"]
        for (index, pocket) in world.pockets.enumerated() where Geo.distToPolyline(p, pocket.lane) < 150 {
            return index < laneNames.count ? laneNames[index] : pocket.name
        }
        var nearest: Place?
        var nearestD = Double.infinity
        for place in world.places {
            let d = Geo.dist(p, world.nodes[place.node])
            if d < nearestD { nearestD = d; nearest = place }
        }
        if let nearest, nearestD < 330 { return "near \(nearest.name)" }
        for (index, col) in CityWorld.arterialCols.enumerated()
        where abs(Double(p.x) - (CityWorld.margin + CityWorld.spacing * Double(col))) < 90 {
            return SeedData.arterialColumnNames[index]
        }
        for (index, row) in CityWorld.arterialRows.enumerated()
        where abs(Double(p.y) - (CityWorld.margin + CityWorld.spacing * Double(row))) < 90 {
            return SeedData.arterialRowNames[index]
        }
        return "Micro zone \(CityWorld.zoneIndex(at: p) + 1)"
    }

    // MARK: Route planning

    func selectCorridor(_ index: Int) {
        guard commute == nil, index != corridorIndex, world.corridors.indices.contains(index) else { return }
        corridorIndex = index
        plan = nil
        planStage = 0
        selectedKind = .safest
    }

    func computePlan() -> RoutePlan? {
        router.plan(from: originPlace.node, to: destinationPlace.node, alpha: alpha, model: risk)
    }

    /// Runs the five step scoring pipeline. The numbers are computed at once; the steps are paced for the eye.
    func findRoutes() {
        guard planStage == 0 || planStage == 6, commute == nil else { return }
        guard let fresh = computePlan() else { return }
        let index = corridorIndex
        plan = fresh
        planStage = 1
        selectedKind = .safest
        Task {
            for step in 2...6 {
                await pause(step == 6 ? 0.5 : 0.55)
                guard corridorIndex == index, planStage == step - 1 else { return }
                planStage = step
            }
        }
    }

    func setAlpha(_ value: Double) {
        alpha = max(0, min(1, value))
        if let plan { self.plan = Router.rank(plan, alpha: alpha) }
    }

    var activeRoute: RouteOption? {
        guard let plan else { return nil }
        return selectedKind == .safest ? plan.safestRoute : plan.fastestRoute
    }

    // MARK: Check in and SOS

    func raiseCheckIn(_ reason: CheckInReason) {
        guard checkIn == nil, sos == nil else { return }
        page = nil
        checkIn = CheckInPrompt(reason: reason, remaining: CheckInPrompt.window)
    }

    func confirmSafe() {
        guard let prompt = checkIn else { return }
        checkIn = nil
        commute?.checkInsAnswered += 1
        resumeAfter(prompt.reason)
        showToast("Check in confirmed. Monitoring continues.")
    }

    private func resumeAfter(_ reason: CheckInReason) {
        switch reason {
        case .offRoute: recalculateRoute()
        case .dwell: resumeFromStop()
        case .timer: startCheckInTimer()
        }
    }

    /// Demo control: jumps the 30 second window to its last three seconds.
    func fastForwardCheckIn() {
        guard var prompt = checkIn, prompt.remaining > 3 else { return }
        prompt.remaining = 3
        checkIn = prompt
    }

    func raiseSOS(_ trigger: SOSTrigger) {
        guard sos == nil else { return }
        let reason = checkIn?.reason
        checkIn = nil
        let position = userLocation
        let alert = SOSAlert(id: makeID(), trigger: trigger, createdAt: Date(), location: position,
                             locationName: describe(position), contactNames: contacts.map(\.name),
                             dispatchMillis: 410, resolved: false)
        page = nil
        sos = alert
        sosStage = 0
        sosDelivered = 0
        alerts.insert(alert, at: 0)
        pendingResume = reason
        if commute != nil {
            commute?.alertsRaised += 1
            logCommute("SOS raised (\(trigger.rawValue)). Live location shared.", .alert)
        }
        let total = contacts.count
        Task {
            await pause(0.45)
            guard sos?.id == alert.id else { return }
            sosStage = 1
            await pause(0.4)
            guard sos?.id == alert.id else { return }
            sosStage = 2
            for index in 0..<total {
                await pause(0.38)
                guard sos?.id == alert.id else { return }
                sosDelivered = index + 1
            }
            await pause(0.35)
            guard sos?.id == alert.id else { return }
            sosStage = 3
        }
    }

    @ObservationIgnored private var pendingResume: CheckInReason?

    func resolveSOS() {
        guard let current = sos else { return }
        if let index = alerts.firstIndex(where: { $0.id == current.id }) { alerts[index].resolved = true }
        sos = nil
        sosStage = 0
        if let reason = pendingResume { resumeAfter(reason) }
        pendingResume = nil
        showToast("Contacts have been told you are safe.")
    }

    // MARK: Fake call and shake detector

    func triggerFakeCall(source: String) {
        guard fakeCall == nil, sos == nil else { return }
        page = nil
        fakeCall = FakeCall(caller: callerName, label: "mobile", phase: .ringing, seconds: 0, source: source)
    }

    func acceptCall() {
        guard var call = fakeCall, call.phase == .ringing else { return }
        call.phase = .active
        call.seconds = 0
        fakeCall = call
    }

    func endCall() {
        fakeCall = nil
    }

    /// Feeds a shake into the accelerometer stream. The detector below then finds the three peaks.
    func simulateShake(source: String = "Shake gesture") {
        guard shakeEnabled, fakeCall == nil else { return }
        pendingShakeSource = source
        pulseTimes = [signalClock + 0.16, signalClock + 0.50, signalClock + 0.84]
    }

    private func tickSignal(_ dt: Double) {
        signalCarry += dt
        var samples = accel
        var changed = false
        while signalCarry >= 0.02 {
            signalCarry -= 0.02
            signalClock += 0.02
            var value = 1 + noise.range(-0.07, 0.07)
            for t in pulseTimes {
                let d = (signalClock - t) / 0.035
                value += 2.25 * exp(-d * d)
            }
            samples.removeFirst()
            samples.append(value)
            changed = true
            // Shake rule: three peaks above 2.4 g within 1.2 s, with a 180 ms debounce.
            if value > 2.4, signalClock - lastPeak > 0.18 {
                lastPeak = signalClock
                peakTimes.append(signalClock)
                peakTimes.removeAll { signalClock - $0 > 1.2 }
                shakePeaks = peakTimes.count
                if peakTimes.count >= 3 {
                    peakTimes.removeAll()
                    pulseTimes.removeAll()
                    triggerFakeCall(source: pendingShakeSource)
                }
            }
        }
        if !peakTimes.isEmpty, signalClock - (peakTimes.last ?? 0) > 1.2 {
            peakTimes.removeAll()
        }
        if peakTimes.isEmpty, shakePeaks != 0, signalClock - lastPeak > 2.0 { shakePeaks = 0 }
        pulseTimes.removeAll { signalClock - $0 > 0.5 }
        if changed { accel = samples }
    }

    // MARK: Voice guard and check in timer

    func setVoiceGuard(_ on: Bool) {
        voiceGuardOn = on
        voicePhase = on ? .listening : .idle
        heardText = ""
    }

    /// Stands in for the microphone: plays the wake phrase into the recogniser.
    func simulateWakePhrase() {
        guard voiceGuardOn, voicePhase == .listening, sos == nil else { return }
        voicePhase = .heard
        heardText = ""
        Task {
            for word in ["Code", "Code Red", "Code Red Kavach"] {
                await pause(0.32)
                heardText = word
            }
            await pause(0.7)
            raiseSOS(.wakeWord)
            voicePhase = voiceGuardOn ? .listening : .idle
            heardText = ""
        }
    }

    func startCheckInTimer() {
        checkInTimer = Double(checkInMinutes) * 60
    }

    func stopCheckInTimer() {
        checkInTimer = nil
    }

    // MARK: Community

    var pendingPins: [SafetyPin] { pins.filter { $0.status == .pending } }
    var reportLocation: CGPoint { reportPoint ?? userLocation }

    func submitReport(type: PinType, severity: Int, note: String) {
        let pin = SafetyPin(id: makeID(), type: type, position: reportLocation,
                            severity: max(1, min(5, severity)), status: .pending, isMine: true,
                            note: note.trimmingCharacters(in: .whitespaces), hoursAgo: 0)
        pins.append(pin)
        reportPoint = nil
        page = nil
        refreshStage = 0
        refreshResult = nil
        showToast("Report submitted. Thank you.", symbol: "mappin.circle.fill")
    }

    /// Rebuilds the zone features and refits K-Means with every pending report. Returns what changed.
    func applyRefresh() -> RefreshResult {
        let old = risk
        let oldRouter = router
        var fresh: [SafetyPin] = []
        for index in pins.indices where pins[index].status == .pending {
            pins[index].status = .applied
            fresh.append(pins[index])
        }
        let started = Date()
        let model = RiskModel(world: world, pins: pins, previous: old.centroids)
        let newRouter = Router(world: world, model: model)
        let duration = Date().timeIntervalSince(started) * 1000

        var retiered = 0
        for z in 0..<(CityWorld.zoneCount * CityWorld.zoneCount) where old.tier(ofZone: z) != model.tier(ofZone: z) {
            retiered += 1
        }

        var focusName = "City average"
        var before = old.zoneRisk.reduce(0, +) / Double(max(1, old.zoneRisk.count))
        var after = model.zoneRisk.reduce(0, +) / Double(max(1, model.zoneRisk.count))
        if fresh.contains(where: { Geo.distToPolyline($0.position, world.serviceRoad) < 260 }) {
            focusName = "Station Service Road"
            before = old.meanRisk(along: world.serviceRoad)
            after = model.meanRisk(along: world.serviceRoad)
        } else if let pin = fresh.last(where: { $0.isMine }) ?? fresh.last {
            focusName = describe(pin.position)
            before = old.risk(at: pin.position)
            after = model.risk(at: pin.position)
        }

        var rerouted: Int?
        var oldSafest: RouteOption?
        var newSafest: RouteOption?
        let order = [corridorIndex] + world.corridors.indices.filter { $0 != corridorIndex }
        for index in order {
            let c = world.corridors[index]
            let a = world.places[c.origin].node, b = world.places[c.destination].node
            guard let was = oldRouter.plan(from: a, to: b, alpha: alpha, model: old),
                  let now = newRouter.plan(from: a, to: b, alpha: alpha, model: model) else { continue }
            if was.safestRoute.nodes != now.safestRoute.nodes {
                rerouted = index
                oldSafest = was.safestRoute
                newSafest = now.safestRoute
                break
            }
        }

        risk = model
        router = newRouter
        modelVersion += 1
        heat = HeatMap.image(for: model)
        if plan != nil, commute == nil {
            plan = computePlan()
        }
        return RefreshResult(appliedCount: fresh.count, totalPins: pins.count, zonesRetiered: retiered,
                             durationMillis: duration, wcss: model.wcss, iterations: model.iterations,
                             focusName: focusName, focusBefore: before, focusAfter: after,
                             reroutedCorridor: rerouted, oldSafest: oldSafest, newSafest: newSafest)
    }

    func runRefresh() {
        guard refreshStage == 0 || refreshStage == 5, !pendingPins.isEmpty else { return }
        refreshStage = 1
        refreshResult = nil
        Task {
            await pause(0.6)
            refreshStage = 2
            await pause(0.6)
            refreshStage = 3
            let result = applyRefresh()
            await pause(0.7)
            refreshStage = 4
            await pause(0.6)
            refreshResult = result
            refreshStage = 5
        }
    }

    /// Opens the route planner on the corridor whose safest route changed after a refresh.
    func showReroutedCorridor() {
        guard let index = refreshResult?.reroutedCorridor, commute == nil else { return }
        corridorIndex = index
        plan = computePlan()
        planStage = plan == nil ? 0 : 6
        selectedKind = .safest
        tab = .route
    }

    // MARK: Assistant

    func ask(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !assistantTyping else { return }
        messages.append(ChatMessage(id: makeID(), isUser: true, text: question))
        assistantTyping = true
        Task {
            await pause(1.15)
            if let entry = Knowledge.match(question) {
                messages.append(ChatMessage(id: makeID(), isUser: false, text: entry.answer,
                                            points: entry.points, source: entry.source, actions: entry.actions))
            } else {
                messages.append(ChatMessage(id: makeID(), isUser: false, text: Knowledge.fallback))
            }
            assistantTyping = false
        }
    }

    func perform(_ action: ChatAction) {
        switch action.id {
        case 1, 2: showToast("Calls are turned off in preview mode", symbol: "phone.fill")
        case 3: triggerFakeCall(source: "Assistant")
        case 4: raiseSOS(.manual)
        default: showToast("Live location link sent to \(contacts.count) trusted contacts", symbol: "location.fill")
        }
    }

    // MARK: Clock

    /// Advances every simulation by `dt` real seconds. Called about 30 times a second while the app is open.
    func tick(_ dt: Double) {
        let dt = max(0, min(0.1, dt))
        guard dt > 0 else { return }
        tickCommute(dt)
        if var prompt = checkIn {
            prompt.remaining -= dt
            if prompt.remaining <= 0 {
                raiseSOS(prompt.reason.trigger)
            } else {
                checkIn = prompt
            }
        }
        if let left = checkInTimer, checkIn == nil, sos == nil {
            let next = left - dt * 60
            if next <= 0 {
                checkInTimer = nil
                raiseCheckIn(.timer(minutes: checkInMinutes))
            } else {
                checkInTimer = next
            }
        }
        if var call = fakeCall {
            call.seconds += dt
            if call.phase == .ringing, call.seconds > 40 {
                fakeCall = nil
            } else {
                fakeCall = call
            }
        }
        tickSignal(dt)
    }
}
