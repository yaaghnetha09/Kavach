import XCTest
@testable import Kavach

@MainActor
final class KnowledgeTests: XCTestCase {
    func testEverySuggestionHasItsOwnAnswer() {
        XCTAssertEqual(Knowledge.suggestions.count, 6)
        for suggestion in Knowledge.suggestions {
            XCTAssertEqual(Knowledge.match(suggestion)?.question, suggestion)
        }
    }

    func testEveryQuestionMatchesItself() {
        for entry in Knowledge.entries {
            XCTAssertEqual(Knowledge.match(entry.question)?.question, entry.question)
        }
    }

    func testKeywordMatching() {
        let cases = [
            "how do i file a zero fir": "What is a zero FIR?",
            "the driver is taking a wrong route": "My cab driver changed the route",
            "an auto refused to take me": "A cab or auto refused my ride",
            "what is the women helpline number": "Which helplines should I know?",
            "a man keeps following me": "I think someone is following me",
            "someone is harassing me on the bus": "How do I handle harassment in a cab or bus?",
            "my friend is bleeding": "First aid for a bleeding wound"
        ]
        for (question, expected) in cases {
            XCTAssertEqual(Knowledge.match(question)?.question, expected, question)
        }
    }

    func testMatchingIgnoresCase() {
        XCTAssertEqual(Knowledge.match("ZERO FIR")?.question, "What is a zero FIR?")
    }

    func testUnknownQuestionsHaveNoMatch() {
        XCTAssertNil(Knowledge.match("tell me a joke"))
        XCTAssertNil(Knowledge.match(""))
    }

    func testEntriesAreComplete() {
        XCTAssertEqual(Set(Knowledge.entries.map(\.question)).count, Knowledge.entries.count)
        for entry in Knowledge.entries {
            XCTAssertFalse(entry.answer.isEmpty)
            XCTAssertFalse(entry.source.isEmpty)
            XCTAssertFalse(entry.points.isEmpty)
            XCTAssertFalse(entry.keywords.isEmpty)
            XCTAssertTrue(entry.keywords.allSatisfy { $0 == $0.lowercased() }, entry.question)
        }
    }

    func testHelplinesAnswerListsTheNumbers() {
        let points = Knowledge.match("Which helplines should I know?")?.points.joined(separator: " ") ?? ""
        for number in ["112", "1091", "181", "108", "1930"] {
            XCTAssertTrue(points.contains(number), number)
        }
    }

    func testActionsHaveUniqueIDs() {
        let actions = [Knowledge.call112, Knowledge.call1091, Knowledge.fakeCall, Knowledge.sendSOS, Knowledge.shareTrip]
        XCTAssertEqual(Set(actions.map(\.id)).count, 5)
        XCTAssertTrue(actions.allSatisfy { !$0.title.isEmpty && !$0.symbol.isEmpty })
    }

    func testTheWakePhraseUsesTheAppName() {
        XCTAssertFalse(Knowledge.greeting.isEmpty)
        XCTAssertFalse(Knowledge.fallback.isEmpty)
        let text = Knowledge.entries.map { $0.answer + $0.source }.joined()
        XCTAssertTrue(text.contains("Kavach"))
        XCTAssertFalse(text.contains("CrowdSense"))
    }
}

@MainActor
final class AssistantTests: XCTestCase {
    func testAskAddsTheQuestionThenTheAnswer() async {
        let model = AppModel()
        model.ask("  What is a zero FIR?  ")
        XCTAssertEqual(model.messages.count, 2)
        XCTAssertTrue(model.messages[1].isUser)
        XCTAssertEqual(model.messages[1].text, "What is a zero FIR?")
        XCTAssertTrue(model.assistantTyping)
        model.ask("Which helplines should I know?")
        XCTAssertEqual(model.messages.count, 2)
        let answered = await model.wait(upTo: 6) { !model.assistantTyping }
        XCTAssertTrue(answered)
        XCTAssertEqual(model.messages.count, 3)
        let reply = model.messages[2]
        XCTAssertFalse(reply.isUser)
        XCTAssertEqual(reply.text, Knowledge.match("What is a zero FIR?")?.answer)
        XCTAssertEqual(reply.points.count, 3)
        XCTAssertEqual(reply.source, "Section 173, Bharatiya Nagarik Suraksha Sanhita, 2023")
        XCTAssertEqual(reply.actions.map(\.id), [Knowledge.call112.id])
        XCTAssertEqual(Set(model.messages.map(\.id)).count, 3)
    }

    func testEmptyQuestionsAreIgnored() {
        let model = AppModel()
        model.ask("")
        model.ask("   \n ")
        XCTAssertEqual(model.messages.count, 1)
        XCTAssertFalse(model.assistantTyping)
    }

    func testUnknownQuestionGetsTheFallback() async {
        let model = AppModel()
        model.ask("tell me a joke")
        let answered = await model.wait(upTo: 6) { !model.assistantTyping }
        XCTAssertTrue(answered)
        XCTAssertEqual(model.messages.last?.text, Knowledge.fallback)
        XCTAssertTrue(model.messages.last?.points.isEmpty ?? false)
        XCTAssertNil(model.messages.last?.source)
    }

    func testFakeCallAction() {
        let model = AppModel()
        model.perform(Knowledge.fakeCall)
        XCTAssertEqual(model.fakeCall?.source, "Assistant")
    }

    func testSOSAction() {
        let model = AppModel()
        model.perform(Knowledge.sendSOS)
        XCTAssertEqual(model.sos?.trigger, .manual)
    }

    func testCallActionsOnlyShowANotice() {
        let model = AppModel()
        model.perform(Knowledge.call112)
        XCTAssertEqual(model.toast?.text, "Calls are turned off in preview mode")
        XCTAssertNil(model.sos)
        model.toast = nil
        model.perform(Knowledge.call1091)
        XCTAssertEqual(model.toast?.text, "Calls are turned off in preview mode")
    }

    func testShareLocationAction() {
        let model = AppModel()
        model.perform(Knowledge.shareTrip)
        XCTAssertEqual(model.toast?.text, "Live location link sent to 3 trusted contacts")
    }
}
