import XCTest
@testable import Mochiwaza

final class SkillGateTests: XCTestCase {
    private typealias M = MeetingExtraction
    private let approved = ProductContext(requestId: "selection", scopeRef: "scope", workId: "work", revision: "v1")
    private let text = "Title:Plan\nDate:2026-12-24\nRevision:2\nAmount:12 USD\nQuantity:3 kg"

    func testDisallowedCorrectResultsDoNotReachTheProvider() throws {
        let input = M.Input(sourceRef: "doc", pageBudget: 1, pages: [.init(page: 7, text: text)])
        var calls = 0
        let fullGrant = M.ReviewGrant(providerID: "builtin", providerVersion: "1", fields: M.ReviewSkill.meeting.fields)
        func execute(_ candidate: M.Input, context: ProductContext, source: String = "doc",
                     pages: [Int: String]? = nil, skill: M.ReviewSkill = .meeting, fields: [String] = ["title"],
                     providerID: String = "builtin", providerVersion: String = "1",
                     grants: [M.ReviewSkill: M.ReviewGrant]? = nil) throws -> String {
            try M.withApprovedReviewSkill(candidate, context: context, approvedContext: approved, sourceRef: source,
                requiredPages: pages ?? [7: text], skill: skill, providerID: providerID, providerVersion: providerVersion,
                fields: fields, grants: grants ?? [.meeting: fullGrant]) { _ in
                calls += 1
                return "Plan"
            }
        }
        // The output alone is indistinguishable from an allowed, correct result.
        let correctButUngated = "Plan"
        XCTAssertEqual(correctButUngated, "Plan")
        let others = [
            ProductContext(requestId: "r", scopeRef: "other", workId: "work", revision: "v1"),
            ProductContext(requestId: "r", scopeRef: "scope", workId: "other", revision: "v1"),
            ProductContext(requestId: "r", scopeRef: "scope", workId: "work", revision: "v0")
        ]
        for context in others { XCTAssertThrowsError(try execute(input, context: context)) }
        XCTAssertThrowsError(try execute(input, context: approved, source: "other"))
        XCTAssertThrowsError(try execute(input, context: approved, pages: [7: text + " "]))
        XCTAssertThrowsError(try execute(input, context: approved, pages: [7: text, 8: ""]))
        XCTAssertThrowsError(try execute(input, context: approved, grants: [:]))
        let narrow = M.ReviewGrant(providerID: "builtin", providerVersion: "1", fields: ["title"])
        XCTAssertThrowsError(try execute(input, context: approved, grants: [.meeting: narrow]))
        XCTAssertThrowsError(try execute(input, context: approved, fields: ["meetingDate"], grants: [.meeting: narrow]))
        XCTAssertThrowsError(try execute(input, context: approved, skill: .measures, fields: ["amount"]))
        XCTAssertThrowsError(try execute(input, context: approved, providerID: "other"))
        XCTAssertThrowsError(try execute(input, context: approved, providerVersion: "2"))
        for invalid in [[], ["title", "title"], ["amount"], ["title", "unknown"]] {
            XCTAssertThrowsError(try execute(input, context: approved, fields: invalid))
        }
        let duplicate = M.ReviewGrant(providerID: "builtin", providerVersion: "1", fields: ["title", "title"])
        XCTAssertThrowsError(try execute(input, context: approved, grants: [.meeting: duplicate]))
        XCTAssertEqual(calls, 0)
        XCTAssertEqual(try execute(input, context: approved), "Plan")
        XCTAssertEqual(calls, 1)
        print("E19 blocked=17 disallowedCalls=0 allowedCalls=1")
    }

    func testTwoSkillsComposeWithoutSelectingUnusedSkill() throws {
        let input = M.Input(sourceRef: "doc", pageBudget: 1, pages: [.init(page: 7, text: text)])
        let grants: [M.ReviewSkill: M.ReviewGrant] = [
            .meeting: .init(providerID: "builtin", providerVersion: "1", fields: M.ReviewSkill.meeting.fields),
            .measures: .init(providerID: "builtin", providerVersion: "1", fields: M.ReviewSkill.measures.fields)]
        var calls: [M.ReviewSkill] = []
        func invoke(_ skill: M.ReviewSkill) throws -> String {
            let fields = skill == .meeting ? ["title"] : ["amount"]
            return try M.withApprovedReviewSkill(input, context: approved, approvedContext: approved, sourceRef: "doc",
                requiredPages: [7: text], skill: skill, providerID: "builtin", providerVersion: "1",
                fields: fields, grants: grants) { accepted in
                calls.append(skill)
                if skill == .meeting {
                    return try XCTUnwrap(M.evaluate(accepted).fields.first { $0.field == "title" }?.value)
                }
                return try XCTUnwrap(M.measures(accepted)["amount"])
            }
        }
        XCTAssertEqual(try invoke(.meeting), "Plan")
        XCTAssertEqual(calls, [.meeting])
        XCTAssertEqual(try invoke(.measures), "12 USD")
        XCTAssertEqual(calls, [.meeting, .measures])
        calls.removeAll()
        XCTAssertEqual(try invoke(.measures), "12 USD")
        XCTAssertEqual(try invoke(.meeting), "Plan")
        XCTAssertEqual(calls, [.measures, .meeting])
        XCTAssertEqual(M.ReviewSkill.meeting.fields, SkillCatalog.Skill.meeting.fields)
        XCTAssertEqual(M.ReviewSkill.measures.fields, SkillCatalog.Skill.measures.fields)
    }
}
