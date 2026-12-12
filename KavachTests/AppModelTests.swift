import XCTest
import CoreGraphics
@testable import Kavach

@MainActor
final class AppModelTests: XCTestCase {
    // MARK: Start up

    func testInitialState() {
        let model = AppModel()
        XCTAssertFalse(model.isSignedIn)
        XCTAssertFalse(model.isSigningIn)
        XCTAssertEqual(model.tab, .home)
        XCTAssertNil(model.page)
        XCTAssertNil(model.toast)
        XCTAssertEqual(model.contacts.count, 3)
        XCTAssertEqual(model.pins.count, 119)
        XCTAssertEqual(model.pendingPins.count, 2)
        XCTAssertNil(model.plan)
        XCTAssertEqual(model.planStage, 0)
        XCTAssertEqual(model.selectedKind, .safest)
        XCTAssertEqual(model.alpha, 0.35)
        XCTAssertNil(model.commute)
        XCTAssertNil(model.checkIn)
        XCTAssertNil(model.sos)
        XCTAssertNil(model.fakeCall)
        XCTAssertTrue(model.alerts.isEmpty)
        XCTAssertTrue(model.shakeEnabled)
        XCTAssertTrue(model.voiceGuardOn)
        XCTAssertEqual(model.voicePhase, .listening)
        XCTAssertEqual(model.checkInMinutes, 15)
        XCTAssertNil(model.checkInTimer)
        XCTAssertEqual(model.refreshStage, 0)
        XCTAssertNil(model.refreshResult)
        XCTAssertEqual(model.modelVersion, 12)
        XCTAssertNotNil(model.heat)
        XCTAssertEqual(model.accel.count, 150)
        XCTAssertEqual(model.messages.count, 1)
        XCTAssertFalse(model.messages[0].isUser)
        XCTAssertEqual(model.messages[0].text, Knowledge.greeting)
    }

    func testMakeIDNeverRepeats() {
        let model = AppModel()
        let ids = (0..<20).map { _ in model.makeID() }
        XCTAssertEqual(Set(ids).count, 20)
        XCTAssertEqual(ids, ids.sorted())
    }

    // MARK: Session

    func testFirstName() {
        let model = AppModel()
        XCTAssertEqual(model.firstName, "Ananya")
        model.userName = "Meera"
        XCTAssertEqual(model.firstName, "Meera")
        model.userName = ""
        XCTAssertEqual(model.firstName, "")
    }

    func testSignIn() async {
        let model = AppModel()
        model.signIn()
        XCTAssertTrue(model.isSigningIn)
        XCTAssertFalse(model.isSignedIn)
        model.signIn()
        let signedIn = await model.wait(upTo: 6) { model.isSignedIn }
        XCTAssertTrue(signedIn)
        XCTAssertFalse(model.isSigningIn)
    }

    func testSignOutClearsTheSession() {
        let model = AppModel.planned()
        model.startCommute()
        model.raiseCheckIn(.timer(minutes: 15))
        model.tab = .community
        model.signOut()
        XCTAssertFalse(model.isSignedIn)
        XCTAssertNil(model.commute)
        XCTAssertNil(model.checkIn)
        XCTAssertNil(model.sos)
        XCTAssertNil(model.fakeCall)
        XCTAssertNil(model.page)
        XCTAssertEqual(model.tab, .home)
    }

    func testToastShowsAndClears() async {
        let model = AppModel()
        model.showToast("Saved", symbol: "star.fill")
        XCTAssertEqual(model.toast?.text, "Saved")
        XCTAssertEqual(model.toast?.symbol, "star.fill")
        let cleared = await model.wait(upTo: 8) { model.toast == nil }
        XCTAssertTrue(cleared)
    }

    // MARK: Trusted contacts

    func testPhoneNumberValidation() {
        for phone in ["+919876543210", "+14155552671", "+12345678", "+123456789012345"] {
            XCTAssertTrue(AppModel.isE164(phone), phone)
        }
        for phone in ["9876543210", "+0123456789", "+1234567", "+1234567890123456", "+91 98765 43210",
                      "+91abc5678901", "", "+"] {
            XCTAssertFalse(AppModel.isE164(phone), phone)
        }
    }

    func testPrettyPhoneNumber() {
        XCTAssertEqual(AppModel.pretty("+919876543210"), "+91 98765 43210")
        XCTAssertEqual(AppModel.pretty("+14155552671"), "+14155552671")
        XCTAssertEqual(AppModel.pretty("+9198"), "+9198")
    }

    func testAddContact() {
        let model = AppModel()
        XCTAssertTrue(model.addContact(name: "  Meera Iyer ", relation: "", phone: "+919000011111"))
        XCTAssertEqual(model.contacts.count, 4)
        XCTAssertEqual(model.contacts.last?.name, "Meera Iyer")
        XCTAssertEqual(model.contacts.last?.relation, "Contact")
        XCTAssertEqual(model.contacts.last?.phone, "+919000011111")
        XCTAssertEqual(Set(model.contacts.map(\.id)).count, 4)
    }

    func testAddContactRejectsBadInput() {
        let model = AppModel()
        XCTAssertFalse(model.addContact(name: "", relation: "Friend", phone: "+919000011111"))
        XCTAssertFalse(model.addContact(name: "   ", relation: "Friend", phone: "+919000011111"))
        XCTAssertFalse(model.addContact(name: "Meera", relation: "Friend", phone: "98765"))
        XCTAssertEqual(model.contacts.count, 3)
    }

    func testAtMostFiveContacts() {
        let model = AppModel()
        XCTAssertTrue(model.addContact(name: "Four", relation: "Friend", phone: "+919000011111"))
        XCTAssertTrue(model.addContact(name: "Five", relation: "Friend", phone: "+919000022222"))
        XCTAssertFalse(model.addContact(name: "Six", relation: "Friend", phone: "+919000033333"))
        XCTAssertEqual(model.contacts.count, 5)
    }

    func testRemoveContact() {
        let model = AppModel()
        let first = model.contacts[0].id
        model.removeContact(first)
        XCTAssertEqual(model.contacts.count, 2)
        XCTAssertFalse(model.contacts.contains { $0.id == first })
        model.removeContact(-99)
        XCTAssertEqual(model.contacts.count, 2)
    }

    func testContactInitials() {
        XCTAssertEqual(TrustedContact(id: 1, name: "Rohan Rao", relation: "", phone: "").initials, "RR")
        XCTAssertEqual(TrustedContact(id: 2, name: "Amma", relation: "", phone: "").initials, "A")
        XCTAssertEqual(TrustedContact(id: 3, name: "kavya menon nair", relation: "", phone: "").initials, "KM")
    }

    func testSeedContactsHaveValidNumbers() {
        for contact in SeedData.contacts {
            XCTAssertTrue(AppModel.isE164(contact.phone), contact.name)
            XCTAssertFalse(contact.name.isEmpty)
            XCTAssertFalse(contact.relation.isEmpty)
        }
    }

    // MARK: Places

    func testCorridorPlaces() {
        let model = AppModel()
        XCTAssertEqual(model.originPlace.name, "Tech Park Gate 2")
        XCTAssertEqual(model.destinationPlace.name, "Metro Station")
        model.corridorIndex = 99
        XCTAssertEqual(model.corridor.id, 4)
        model.corridorIndex = -3
        XCTAssertEqual(model.corridor.id, 0)
    }

    func testUserLocation() {
        let model = AppModel.planned()
        assertClose(model.userLocation, model.world.serviceRoad[1])
        model.startCommute()
        model.run(seconds: 2)
        assertClose(model.userLocation, model.commute?.position ?? .zero)
        XCTAssertGreaterThan(Geo.dist(model.userLocation, model.world.serviceRoad[1]), 100)
    }

    func testCoordinates() {
        let model = AppModel()
        XCTAssertEqual(model.coordinates(.zero), "12.9980 N, 77.5600 E")
        XCTAssertEqual(model.coordinates(CGPoint(x: 1085, y: 1110)), "12.9880 N, 77.5700 E")
    }

    func testDescribeNamesStreetsAndPlaces() {
        let model = AppModel()
        let world = model.world
        XCTAssertEqual(model.describe(world.serviceRoad[1]), "Station Service Road")
        XCTAssertEqual(model.describe(world.pockets[0].center), "Industrial Estate Lane")
        XCTAssertEqual(model.describe(world.pockets[1].center), "Market Yard Lane")
        XCTAssertEqual(model.describe(world.pockets[2].center), "Lake Bund Road")
        XCTAssertEqual(model.describe(world.pockets[3].center), "Campus Back Road")
        XCTAssertEqual(model.describe(world.nodes[world.places[3].node]), "near Residential Layout A")
        XCTAssertEqual(model.describe(CityWorld.gridPoint(20, 12)), "Ring Road East")
        XCTAssertEqual(model.describe(CityWorld.gridPoint(5, 9)), "100 Feet Road")
        let zone = CityWorld.zoneIndex(at: CityWorld.gridPoint(5.5, 12.5))
        XCTAssertEqual(model.describe(CityWorld.gridPoint(5.5, 12.5)), "Micro zone \(zone + 1)")
    }

    // MARK: Route planning

    func testSelectCorridor() {
        let model = AppModel.planned(kind: .fastest)
        model.selectCorridor(2)
        XCTAssertEqual(model.corridorIndex, 2)
        XCTAssertNil(model.plan)
        XCTAssertEqual(model.planStage, 0)
        XCTAssertEqual(model.selectedKind, .safest)
    }

    func testSelectCorridorIgnoresSameInvalidAndBusy() {
        let model = AppModel.planned()
        model.selectCorridor(0)
        XCTAssertNotNil(model.plan)
        model.selectCorridor(9)
        model.selectCorridor(-1)
        XCTAssertEqual(model.corridorIndex, 0)
        model.startCommute()
        model.selectCorridor(3)
        XCTAssertEqual(model.corridorIndex, 0)
        XCTAssertNotNil(model.plan)
    }

    func testComputePlanMatchesTheRouter() {
        let model = AppModel()
        let ends = Fixture.ends(of: 0)
        let expected = Fixture.router.plan(from: ends.start, to: ends.goal, alpha: 0.35, model: Fixture.risk)
        let plan = model.computePlan()
        XCTAssertNotNil(plan)
        XCTAssertEqual(plan?.safestRoute.nodes, expected?.safestRoute.nodes)
        XCTAssertEqual(plan?.fastestRoute.nodes, expected?.fastestRoute.nodes)
    }

    func testSetAlphaClampsAndReRanks() {
        let model = AppModel.planned()
        model.setAlpha(2)
        XCTAssertEqual(model.alpha, 1)
        XCTAssertEqual(model.plan?.alpha, 1)
        XCTAssertEqual(model.plan?.safest, model.plan?.fastest)
        model.setAlpha(-1)
        XCTAssertEqual(model.alpha, 0)
        XCTAssertNotEqual(model.plan?.safest, model.plan?.fastest)
    }

    func testSetAlphaWithoutAPlan() {
        let model = AppModel()
        model.setAlpha(0.8)
        XCTAssertEqual(model.alpha, 0.8)
        XCTAssertNil(model.plan)
    }

    func testActiveRouteFollowsTheSelection() {
        let model = AppModel()
        XCTAssertNil(model.activeRoute)
        model.plan = model.computePlan()
        XCTAssertEqual(model.activeRoute?.nodes, model.plan?.safestRoute.nodes)
        model.selectedKind = .fastest
        XCTAssertEqual(model.activeRoute?.nodes, model.plan?.fastestRoute.nodes)
    }

    func testFindRoutesRunsThePipeline() async {
        let model = AppModel()
        model.selectedKind = .fastest
        model.findRoutes()
        XCTAssertEqual(model.planStage, 1)
        XCTAssertNotNil(model.plan)
        XCTAssertEqual(model.selectedKind, .safest)
        model.findRoutes()
        XCTAssertEqual(model.planStage, 1)
        let ranked = await model.wait(upTo: 10) { model.planStage == 6 }
        XCTAssertTrue(ranked)
        XCTAssertNotNil(model.plan)
    }

    func testChangingCorridorStopsThePipeline() async {
        let model = AppModel()
        model.findRoutes()
        model.selectCorridor(1)
        await model.pause(1.4)
        XCTAssertEqual(model.planStage, 0)
        XCTAssertNil(model.plan)
    }

    func testFindRoutesIsIgnoredDuringACommute() {
        let model = AppModel.planned()
        model.startCommute()
        model.findRoutes()
        XCTAssertEqual(model.planStage, 6)
    }

    // MARK: Small types

    func testTabsAndPages() {
        XCTAssertEqual(AppTab.allCases.count, 5)
        XCTAssertEqual(AppTab.allCases.map(\.title), ["Home", "Route", "Shield", "Community", "Assist"])
        XCTAssertTrue(AppTab.allCases.allSatisfy { !$0.symbol.isEmpty })
        XCTAssertEqual(Set(AppTab.allCases.map(\.id)).count, 5)
        XCTAssertNotEqual(AppPage.profile.id, AppPage.report.id)
        XCTAssertEqual(RouteKind.safest.title, "Safest")
        XCTAssertEqual(RouteKind.fastest.title, "Fastest")
    }
}
