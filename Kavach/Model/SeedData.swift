import Foundation
import CoreGraphics

/// Demo data that stands in for the Firestore collections.
enum SeedData {
    static let contacts: [TrustedContact] = [
        TrustedContact(id: 1, name: "Amma", relation: "Mother", phone: "+919876543210"),
        TrustedContact(id: 2, name: "Rohan Rao", relation: "Brother", phone: "+919876501234"),
        TrustedContact(id: 3, name: "Kavya Menon", relation: "Friend", phone: "+919123456780")
    ]

    static let hazardNotes = [
        "Street lights not working", "No shops open after 10 pm", "Long compound wall, no houses",
        "Lamp posts broken", "Empty plots on both sides", "Poorly lit underpass",
        "Very few vehicles after 11 pm", "Construction site, no watchman"
    ]

    static let safeNotes = [
        "24 hour pharmacy", "Police outpost", "Fuel station with CCTV", "Security desk at the gate",
        "All night eatery", "Well lit bus bay", "Guards on duty"
    ]

    /// crowdsourced_pins: 117 older reports the stored zone features already reflect,
    /// plus two fresh reports on Station Service Road that wait for the next refresh.
    static func pins(world: CityWorld) -> [SafetyPin] {
        var rng = SeededRNG(seed: 41)
        var out: [SafetyPin] = []
        func add(_ type: PinType, _ p: CGPoint, _ severity: Int, _ status: PinStatus, _ note: String, _ hours: Double) {
            out.append(SafetyPin(id: out.count + 1, type: type, position: p, severity: severity,
                                 status: status, isMine: false, note: note, hoursAgo: hours))
        }

        // Hazard reports along the four dark lanes.
        for pocket in world.pockets {
            let length = Geo.length(pocket.lane)
            for k in 0..<15 {
                let s = length * (0.08 + 0.84 * (Double(k) + rng.unit()) / 15)
                let base = Geo.point(on: pocket.lane, at: s).point
                let p = CGPoint(x: Double(base.x) + rng.range(-95, 95), y: Double(base.y) + rng.range(-95, 95))
                let type: PinType = rng.unit() < 0.6 ? .poorLighting : .deserted
                add(type, p, 3 + Int(rng.unit() * 3), .baseline,
                    hazardNotes[Int(rng.unit() * Double(hazardNotes.count))], rng.range(30, 900))
            }
        }

        // Scattered hazard reports in the darker interior blocks.
        var placed = 0
        var guardCount = 0
        while placed < 22 && guardCount < 4000 {
            guardCount += 1
            let z = Int(rng.unit() * Double(CityWorld.zoneCount * CityWorld.zoneCount))
            let hazard = RiskModel.hazard(world.baseIncident[z], world.baseLighting[z], world.baseIsolation[z])
            guard hazard > 0.47 else { continue }
            let c = CityWorld.zoneCenter(z)
            let p = CGPoint(x: Double(c.x) + rng.range(-40, 40), y: Double(c.y) + rng.range(-40, 40))
            add(rng.unit() < 0.5 ? .poorLighting : .deserted, p, 2 + Int(rng.unit() * 3), .baseline,
                hazardNotes[Int(rng.unit() * Double(hazardNotes.count))], rng.range(40, 1200))
            placed += 1
        }

        // Verified safe spots at the main junctions and at the named places.
        for col in CityWorld.arterialCols {
            for row in CityWorld.arterialRows {
                let base = world.nodes[CityWorld.node(col, row)]
                let p = CGPoint(x: Double(base.x) + rng.range(-45, 45), y: Double(base.y) + rng.range(-45, 45))
                add(.safeSpot, p, 4 + Int(rng.unit() * 2), .baseline,
                    safeNotes[Int(rng.unit() * Double(safeNotes.count))], rng.range(60, 1500))
            }
        }
        for place in world.places {
            let base = world.nodes[place.node]
            let p = CGPoint(x: Double(base.x) + rng.range(-70, 70), y: Double(base.y) + rng.range(-70, 70))
            add(.safeSpot, p, 5, .baseline, "Security desk at \(place.name)", rng.range(60, 1500))
        }
        var extra = 0
        while extra < 9 {
            let col = CityWorld.arterialCols[Int(rng.unit() * 4)]
            let row = Double(Int(rng.unit() * 24)) + 0.5
            let p = CityWorld.gridPoint(Double(col), row)
            add(.safeSpot, CGPoint(x: Double(p.x) + rng.range(-30, 30), y: Double(p.y)), 4, .baseline,
                safeNotes[Int(rng.unit() * Double(safeNotes.count))], rng.range(60, 1500))
            extra += 1
        }

        // Two fresh reports from other commuters, not yet used by the model.
        let road = world.serviceRoad
        let roadLength = Geo.length(road)
        add(.poorLighting, Geo.point(on: road, at: roadLength * 0.2).point, 4, .pending,
            "Street lights out since last week", 3)
        add(.poorLighting, Geo.point(on: road, at: roadLength * 0.8).point, 5, .pending,
            "Dark stretch behind the station wall", 9)
        return out
    }

    static let arterialColumnNames = ["Ring Road West", "Tech Corridor Road", "Metro Avenue", "Ring Road East"]
    static let arterialRowNames = ["Station Road", "100 Feet Road", "Hospital Road", "Terminus Road"]
}

struct KnowledgeEntry {
    let question: String
    let keywords: [String]
    let answer: String
    let points: [String]
    let source: String
    let actions: [ChatAction]
}

/// Knowledge base behind the safety assistant. Answers are short and structured, as in the report.
enum Knowledge {
    static let call112 = ChatAction(id: 1, title: "Call 112", symbol: "phone.fill")
    static let call1091 = ChatAction(id: 2, title: "Call 1091", symbol: "phone.fill")
    static let fakeCall = ChatAction(id: 3, title: "Start fake call", symbol: "phone.arrow.down.left.fill")
    static let sendSOS = ChatAction(id: 4, title: "Send SOS", symbol: "sos")
    static let shareTrip = ChatAction(id: 5, title: "Share live location", symbol: "location.fill")

    static let entries: [KnowledgeEntry] = [
        KnowledgeEntry(
            question: "What is a zero FIR?",
            keywords: ["zero fir", "fir", "police complaint", "complaint", "jurisdiction", "police station"],
            answer: "A zero FIR lets you report a cognizable offence at any police station, wherever the incident took place. The station records it and transfers it to the station that has jurisdiction.",
            points: [
                "Police cannot turn you away because the area is not theirs.",
                "You can give the information in person or electronically, and you get a free copy of the FIR.",
                "If a station refuses, write to the Superintendent of Police or approach the Magistrate."
            ],
            source: "Section 173, Bharatiya Nagarik Suraksha Sanhita, 2023",
            actions: [call112]),
        KnowledgeEntry(
            question: "My cab driver changed the route",
            keywords: ["changed the route", "wrong route", "different route", "route", "deviat", "driver", "detour"],
            answer: "Stay calm and make the change visible to others. Kavach compares your position with the planned route and prompts you once the cab is more than 350 m away.",
            points: [
                "Ask the driver, in a steady voice, to return to the route on your phone.",
                "Share your live trip with a trusted contact and stay on a call.",
                "Use the panic button in the cab app as well. Licensed aggregators are expected to act on route deviations.",
                "If you feel unsafe, say the wake phrase or dial 112."
            ],
            source: "Motor Vehicle Aggregator Guidelines, 2020 and ERSS 112",
            actions: [shareTrip, fakeCall, call112]),
        KnowledgeEntry(
            question: "A cab or auto refused my ride",
            keywords: ["refus", "denied", "won't take", "wont take", "not ready to come", "overcharg", "extra fare"],
            answer: "A driver who holds a contract carriage permit may not refuse a hire without a valid reason.",
            points: [
                "Note the vehicle number, the time and the place.",
                "Report it to the traffic police or the Regional Transport Office.",
                "Refusal to ply is an offence under Section 178 of the Motor Vehicles Act, 1988.",
                "Do not argue on a deserted stretch. Move to a lit, busy spot first."
            ],
            source: "Section 178, Motor Vehicles Act, 1988",
            actions: []),
        KnowledgeEntry(
            question: "Which helplines should I know?",
            keywords: ["helpline", "number", "emergency", "112", "1091", "ambulance", "whom to call", "who to call"],
            answer: "These numbers work across India and are free to call.",
            points: [
                "112: single emergency number for police, fire and ambulance",
                "1091: women helpline",
                "181: women helpline for counselling and support",
                "108: ambulance",
                "1930: cyber crime helpline"
            ],
            source: "Emergency Response Support System, Government of India",
            actions: [call112, call1091]),
        KnowledgeEntry(
            question: "I think someone is following me",
            keywords: ["follow", "stalk", "behind me", "chasing", "scared", "unsafe"],
            answer: "Trust the feeling and move toward people and light.",
            points: [
                "Cross the road or change direction once. If the person does the same, treat it as real.",
                "Walk into the nearest open shop, pharmacy, fuel station or a verified safe spot on the map.",
                "Call a trusted contact and say your location out loud.",
                "Do not walk home alone while you are being followed. Dial 112."
            ],
            source: "Kavach de-escalation guide",
            actions: [fakeCall, sendSOS]),
        KnowledgeEntry(
            question: "How do I handle harassment in a cab or bus?",
            keywords: ["harass", "comment", "touch", "stare", "misbehav", "abus", "de-escalat", "deescalat"],
            answer: "Keep it short, firm and visible to others.",
            points: [
                "Say it plainly: \"Stop. Leave me alone.\"",
                "Move closer to the driver, the conductor or other women passengers.",
                "Note the vehicle number and time. Record only if it is safe to do so.",
                "Get off at a busy, lit stop, not a deserted one.",
                "Report it on 112 or 1091, or to the operator's helpline."
            ],
            source: "Kavach de-escalation guide",
            actions: [call1091, sendSOS]),
        KnowledgeEntry(
            question: "First aid for a bleeding wound",
            keywords: ["first aid", "bleed", "blood", "wound", "injur", "cut", "hurt"],
            answer: "Control the bleeding first, then get help.",
            points: [
                "Press firmly on the wound with a clean cloth and keep pressing.",
                "Raise the injured part above the level of the heart if you can.",
                "Do not remove a soaked cloth. Add another one on top.",
                "Call 108 or 112 if the bleeding does not slow within 10 minutes."
            ],
            source: "General first aid information, not medical advice",
            actions: [call112]),
        KnowledgeEntry(
            question: "How is the safest route chosen?",
            keywords: ["safest route", "how does", "k-means", "kmeans", "score", "algorithm", "risk score", "alpha"],
            answer: "Each candidate route is sampled every 50 m. A K-Means model with four clusters gives every waypoint a risk score, and routes are ranked by J = α × normalised time + (1 − α) × mean risk.",
            points: [
                "After midnight the time weight is α = 0.35, so safety counts for more.",
                "The model covers 2,500 micro zones in four tiers, from High Safety to High Risk.",
                "You always see both the safest and the fastest option."
            ],
            source: "Kavach route scoring",
            actions: []),
        KnowledgeEntry(
            question: "What happens when SOS is raised?",
            keywords: ["sos", "alert", "trusted contact", "live location", "what happens"],
            answer: "An alert is created with its trigger, and your trusted contacts receive a message with your live location.",
            points: [
                "Triggers: wake phrase, missed check in, off route alert or the manual button.",
                "Up to five trusted contacts are notified.",
                "Location keeps updating until you mark yourself safe."
            ],
            source: "Kavach escalation flow",
            actions: [sendSOS])
    ]

    static let suggestions = [
        "What is a zero FIR?", "My cab driver changed the route", "Which helplines should I know?",
        "I think someone is following me", "A cab or auto refused my ride", "First aid for a bleeding wound"
    ]

    static let greeting = "Hi, I am your safety assistant. Ask me about commuter rights, zero FIR, helplines, de-escalation or first aid."

    static let fallback = "I can help with commuter rights, zero FIR, helplines, de-escalation and first aid. Try one of the suggestions, or dial 112 if this is an emergency."

    static func match(_ text: String) -> KnowledgeEntry? {
        let query = text.lowercased()
        var best: KnowledgeEntry?
        var bestScore = 0
        for entry in entries {
            var score = 0
            if query == entry.question.lowercased() { score += 100 }
            for keyword in entry.keywords where query.contains(keyword) {
                score += keyword.count
            }
            if score > bestScore {
                bestScore = score
                best = entry
            }
        }
        return best
    }
}
