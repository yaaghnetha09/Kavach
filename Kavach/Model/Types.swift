import Foundation
import CoreGraphics

enum AppTab: Int, CaseIterable, Identifiable {
    case home, route, shield, community, assist

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .route: return "Route"
        case .shield: return "Shield"
        case .community: return "Community"
        case .assist: return "Assist"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .route: return "point.topleft.down.to.point.bottomright.curvepath.fill"
        case .shield: return "shield.lefthalf.filled"
        case .community: return "mappin.and.ellipse"
        case .assist: return "bubble.left.and.text.bubble.right.fill"
        }
    }
}

/// Pages presented above the tabs.
enum AppPage: Int, Identifiable {
    case profile, report

    var id: Int { rawValue }
}

struct TrustedContact: Identifiable, Equatable {
    let id: Int
    var name: String
    var relation: String
    /// E.164 number, as stored in users/{uid}/trusted_contacts.
    var phone: String

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.map { String($0.prefix(1)).uppercased() }.joined()
    }
}

/// Values of sos_alerts.triggerSource.
enum SOSTrigger: String {
    case wakeWord = "Wake Word"
    case offRoute = "Off Route"
    case checkInTimeout = "Check In Timeout"
    case manual = "Manual"

    var symbol: String {
        switch self {
        case .wakeWord: return "waveform"
        case .offRoute: return "arrow.triangle.turn.up.right.diamond.fill"
        case .checkInTimeout: return "timer"
        case .manual: return "hand.tap.fill"
        }
    }
}

struct SOSAlert: Identifiable {
    let id: Int
    let trigger: SOSTrigger
    let createdAt: Date
    let location: CGPoint
    let locationName: String
    let contactNames: [String]
    let dispatchMillis: Int
    var resolved: Bool
}

enum CheckInReason: Equatable {
    case offRoute(metres: Int)
    case dwell(seconds: Int)
    case timer(minutes: Int)

    var title: String {
        switch self {
        case .offRoute: return "You are off your planned route"
        case .dwell: return "You have stopped in a high risk zone"
        case .timer: return "Scheduled check in"
        }
    }

    var detail: String {
        switch self {
        case .offRoute(let metres):
            return "The cab is \(metres) m away from the safe route. The limit is 350 m."
        case .dwell(let seconds):
            return "No movement beyond 15 m for \(seconds) s in a zone above the 0.60 risk threshold."
        case .timer(let minutes):
            return "Your \(minutes) minute check in is due."
        }
    }

    var trigger: SOSTrigger {
        switch self {
        case .offRoute: return .offRoute
        case .dwell, .timer: return .checkInTimeout
        }
    }
}

struct CheckInPrompt: Equatable {
    static let window = 30.0

    let reason: CheckInReason
    var remaining: Double
}

enum RouteKind: String {
    case safest, fastest

    var title: String { self == .safest ? "Safest" : "Fastest" }
}

enum CommutePhase {
    case enRoute, deviating, holding, stopped, arrived
}

enum EventLevel {
    case info, good, warn, alert
}

struct CommuteEvent: Identifiable {
    let id: Int
    let clock: Double
    let text: String
    let level: EventLevel
}

struct CommuteSession {
    let kind: RouteKind
    let originName: String
    let destinationName: String
    let destinationNode: Int
    var route: RouteOption
    /// The route as planned at the start, kept for the map after a recalculation.
    let plannedPoints: [CGPoint]
    /// The polyline the cab is following now.
    var path: [CGPoint]
    var pathLength: Double
    var travelled = 0.0
    var position: CGPoint
    var heading = 0.0
    var phase = CommutePhase.enRoute
    var detour: [CGPoint] = []
    var detourTravelled = 0.0
    var crossTrack = 0.0
    var dwell = 0.0
    /// Seconds on the commute clock (the simulation runs faster than real time).
    var clock = 0.0
    var trail: [CGPoint] = []
    var events: [CommuteEvent] = []
    var anomalyRaised = false
    var riskSum = 0.0
    var riskSamples = 0
    var currentRisk = 0.0
    var currentTier = RiskTier.highSafety
    var alertsRaised = 0
    var checkInsAnswered = 0
    var eventCount = 0

    var cruiseSpeed: Double {
        let moving = max(1, route.time - Router.boardingSeconds)
        return max(3, route.distance / moving)
    }

    var remainingMetres: Double { max(0, pathLength - travelled) }
    var remainingMinutes: Double { remainingMetres / cruiseSpeed / 60 }
    var progress: Double { pathLength > 0 ? min(1, travelled / pathLength) : 0 }

    mutating func log(_ text: String, _ level: EventLevel) {
        eventCount += 1
        events.insert(CommuteEvent(id: eventCount, clock: clock, text: text, level: level), at: 0)
        if events.count > 40 { events.removeLast() }
    }
    var meanRiskSoFar: Double { riskSamples > 0 ? riskSum / Double(riskSamples) : 0 }
    var gpsChecks: Int { Int(clock / 5) }
}

enum CallPhase: Equatable {
    case ringing, active, ended
}

struct FakeCall: Equatable {
    let caller: String
    let label: String
    var phase: CallPhase
    var seconds: Double
    let source: String
}

enum VoicePhase: Equatable {
    case idle, listening, heard
}

struct RefreshResult {
    let appliedCount: Int
    let totalPins: Int
    let zonesRetiered: Int
    let durationMillis: Double
    let wcss: Double
    let iterations: Int
    let focusName: String
    let focusBefore: Double
    let focusAfter: Double
    let reroutedCorridor: Int?
    let oldSafest: RouteOption?
    let newSafest: RouteOption?
}

struct ChatAction: Identifiable {
    let id: Int
    let title: String
    let symbol: String
}

struct ChatMessage: Identifiable {
    let id: Int
    let isUser: Bool
    let text: String
    var points: [String] = []
    var source: String? = nil
    var actions: [ChatAction] = []
}

struct Toast: Equatable {
    let id: Int
    let text: String
    let symbol: String
}
