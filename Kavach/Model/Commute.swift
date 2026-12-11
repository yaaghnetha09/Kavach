import Foundation
import CoreGraphics

/// The live commute: movement along the chosen route and the two anomaly rules of the off route monitor.
extension AppModel {
    /// Commute seconds that pass in one real second.
    static let timeScale = 20.0
    static let offRouteLimit = 350.0
    static let dwellLimit = 180.0
    static let dwellRadius = 15.0

    func logCommute(_ text: String, _ level: EventLevel) {
        guard var session = commute else { return }
        session.log(text, level)
        commute = session
    }

    func startCommute() {
        guard commute == nil, let plan, let option = activeRoute, option.points.count > 1 else { return }
        var session = CommuteSession(kind: selectedKind, originName: originPlace.name,
                                     destinationName: destinationPlace.name, destinationNode: plan.destination,
                                     route: option, plannedPoints: option.points, path: option.points,
                                     pathLength: option.distance, position: option.points[0])
        session.currentRisk = risk.risk(at: session.position)
        session.currentTier = risk.tier(at: session.position)
        session.log("Commute started on the \(selectedKind.title.lowercased()) route", .good)
        commute = session
    }

    func endCommute() {
        commute = nil
        if case .offRoute = checkIn?.reason { checkIn = nil }
        if case .dwell = checkIn?.reason { checkIn = nil }
    }

    /// Demo control: the driver leaves the planned route.
    func simulateDeviation() {
        guard var session = commute, session.phase == .enRoute else { return }
        let ahead = Geo.point(on: session.path, at: min(session.pathLength, session.travelled + 120)).point
        let start = world.nearestNode(to: ahead)
        guard let nodes = router.detour(from: start, awayFrom: session.path, offset: 560), nodes.count > 1 else {
            return
        }
        session.detour = [session.position] + nodes.map { world.nodes[$0] }
        session.detourTravelled = 0
        session.phase = .deviating
        session.anomalyRaised = false
        session.log("Driver turned off the planned route", .warn)
        commute = session
    }

    /// Demo control: the cab stops, or moves on again.
    func toggleStop() {
        guard var session = commute else { return }
        if session.phase == .enRoute {
            session.phase = .stopped
            session.dwell = 0
            session.anomalyRaised = false
            session.log("Cab stopped", .warn)
            commute = session
        } else if session.phase == .stopped {
            resumeFromStop()
        }
    }

    func resumeFromStop() {
        guard var session = commute, session.phase == .stopped else { return }
        session.phase = .enRoute
        session.dwell = 0
        session.anomalyRaised = false
        session.log("Moving again", .info)
        commute = session
    }

    /// Plans a fresh route from where the cab is now to the same destination.
    func recalculateRoute() {
        guard var session = commute, session.phase == .deviating || session.phase == .holding else { return }
        let node = world.nearestNode(to: session.position)
        guard let fresh = router.plan(from: node, to: session.destinationNode, alpha: alpha, model: risk) else {
            return
        }
        let option = session.kind == .safest ? fresh.safestRoute : fresh.fastestRoute
        session.route = option
        session.path = [session.position] + option.points
        session.pathLength = Geo.length(session.path)
        session.travelled = 0
        session.detour = []
        session.detourTravelled = 0
        session.crossTrack = 0
        session.phase = .enRoute
        session.anomalyRaised = false
        session.log("Route recalculated from the current location", .good)
        commute = session
    }

    func tickCommute(_ dt: Double) {
        guard var session = commute, session.phase != .arrived else { return }
        let step = dt * Self.timeScale
        session.clock += step
        var moving = false

        switch session.phase {
        case .enRoute:
            session.travelled = min(session.pathLength, session.travelled + session.cruiseSpeed * step)
            let at = Geo.point(on: session.path, at: session.travelled)
            session.position = at.point
            session.heading = at.heading
            session.crossTrack = 0
            moving = true
            if session.travelled >= session.pathLength - 0.5 {
                session.phase = .arrived
                session.log("Arrived at \(session.destinationName)", .good)
            }
        case .deviating:
            let total = Geo.length(session.detour)
            session.detourTravelled = min(total, session.detourTravelled + session.cruiseSpeed * 0.9 * step)
            let at = Geo.point(on: session.detour, at: session.detourTravelled)
            session.position = at.point
            session.heading = at.heading
            session.crossTrack = Geo.distToPolyline(session.position, session.path)
            moving = true
            if session.detourTravelled >= total - 0.5 {
                session.phase = .holding
                session.log("Cab has stopped away from the route", .warn)
            }
        case .holding:
            session.crossTrack = Geo.distToPolyline(session.position, session.path)
        case .stopped:
            session.dwell += step
        case .arrived:
            break
        }

        let here = risk.risk(at: session.position)
        let tier = risk.tier(at: session.position)
        if tier != session.currentTier {
            if tier == .highRisk {
                session.log(String(format: "Entered a high risk zone (risk %.2f)", here), .warn)
            } else if session.currentTier == .highRisk {
                session.log("Left the high risk zone", .info)
            }
            session.currentTier = tier
        }
        session.currentRisk = here
        if moving {
            session.riskSum += here
            session.riskSamples += 1
            if let last = session.trail.last {
                if Geo.dist(last, session.position) > 30 { session.trail.append(session.position) }
            } else {
                session.trail.append(session.position)
            }
            if session.trail.count > 600 { session.trail.removeFirst(session.trail.count - 600) }
        }

        var reason: CheckInReason?
        if !session.anomalyRaised {
            if session.crossTrack > Self.offRouteLimit {
                session.anomalyRaised = true
                session.log("Off route by \(Int(session.crossTrack)) m. The limit is 350 m.", .alert)
                reason = .offRoute(metres: Int(session.crossTrack))
            } else if session.phase == .stopped, session.dwell >= Self.dwellLimit, here >= Router.riskThreshold {
                session.anomalyRaised = true
                session.log("Stationary for 180 s in a high risk zone", .alert)
                reason = .dwell(seconds: Int(Self.dwellLimit))
            }
        }
        commute = session
        if let reason { raiseCheckIn(reason) }
    }
}
