import Foundation
import XCTest
@testable import Mochiwaza

final class ReviewHandoffTests: XCTestCase {
    private typealias M = MeetingExtraction
    private let context = ProductContext(requestId: "first", scopeRef: "scope", workId: "work", revision: "r1")

    private func document(_ text: String) -> M.Input {
        .init(sourceRef: "doc", pageBudget: 2, pages: [.init(page: 7, text: text),
                                                       .init(page: 2, text: "Title: Plan\nRevision: 2")])
    }

    private func handoff(_ input: M.Input, _ source: M.HandoffSource, _ assignment: M.OwnerAssignment?,
                         edition: String = "2") throws -> M.ReviewHandoff {
        let current = ProductContext(requestId: "next", scopeRef: "scope", workId: "work", revision: "r1")
        return try M.reviewHandoff(input, context: current, sourceRef: "doc", currentRevision: "r1",
            requiredPages: Dictionary(uniqueKeysWithValues: input.pages.map { ($0.page, $0.text) }),
            requiredEdition: edition, source: source, assignment: assignment)
    }

    func testOwnerIsNotAMentionOrAnUnreviewedLabel() throws {
        typealias Row = (M.HandoffSource, String, Bool, M.ReviewHandoff.Owner)
        var count = 0, mentionErrors = 0, labelErrors = 0, confirmed = 0
        for label in ["担当：", "Owner: "] {
            let prefix = "📎e\u{301}\r\n"
            let line = label + "@alice"
            let rows: [Row] = [
                (.assignment, line + "\nNote: @here @eve", true, .confirmed("alice")),
                (.assignment, line + "\n" + label + "alice", true, .confirmed("alice")),
                (.assignment, line, false, .unverified),
                (.report, line, false, .unverified),
                (.quotation, line, false, .unverified),
                (.candidate, line, false, .unverified),
                (.quotation, "> " + line, false, .missing),
                (.report, "Reported by: @alice", false, .missing),
                (.candidate, "担当候補: @alice", false, .missing),
                (.assignment, "@here @alice", false, .missing),
                (.assignment, label + "@here", false, .unreadable),
                (.assignment, line + " @bob", true, .unreadable),
                (.assignment, line + "\n" + label + "@bob\n" + label + "?", true, .conflict),
                (.assignment, line + "\n" + label, true, .unreadable),
                (.assignment, "", false, .missing),
                (.assignment, line + "\nRevision: 1", true, .unverified)
            ]
            for (role, body, bound, expected) in rows {
                let doc = document(prefix + body)
                let start = (prefix + label).unicodeScalars.count
                let ref = M.ReviewEvidence(page: 7, scalars: start..<(start + 6))
                let binding = M.OwnerAssignment(context: context, input: doc, personID: "alice", evidence: ref)
                let result = try handoff(doc, role, bound ? binding : nil)
                XCTAssertEqual(result.source, role)
                XCTAssertEqual(result.owner, expected, body)
                XCTAssertEqual(result.needs.sourceRef, "doc")
                XCTAssertEqual(result.needs.requiredPages, [2, 7])
                XCTAssertEqual(result.needs.items.first?.field, "meetingDate")
                XCTAssertEqual(result.needs.items.first?.reason, .missing)
                let valid = expected == .confirmed("alice")
                if valid {
                    XCTAssertEqual(result.evidence, [ref])
                    confirmed += 1
                }
                if expected == .conflict {
                    let scalars = Array((prefix + body).unicodeScalars)
                    XCTAssertEqual(result.evidence.map { String(String.UnicodeScalarView(scalars[$0.scalars])) },
                                   ["@alice", "@bob"])
                }
                // Deliberately naive local comparators. No messages are sent.
                if body.contains("@") && !valid { mentionErrors += 1 }
                if body.hasPrefix(label + "@") && !valid { labelErrors += 1 }
                count += 1
            }
        }
        print("E17 samples=\(count) confirmed=\(confirmed) mentionErrors=\(mentionErrors) labelErrors=\(labelErrors)")
    }

    func testNoBroadcastOrSubstitutionOfAuthority() throws {
        for id in ["here", "HERE", "all", "everyone", "channel", "thread", "group", "team", "room",
                   "alice,bob", "@alice", "alice\n@here", "alice\u{200B}", "役割", String(repeating: "x", count: 65)] {
            let doc = document("Owner: @" + id)
            let record = M.OwnerAssignment(context: context, input: doc, personID: id,
                evidence: .init(page: 7, scalars: 7..<(8 + id.unicodeScalars.count)))
            XCTAssertThrowsError(try handoff(doc, .assignment, record)) {
                XCTAssertEqual($0 as? ProductFailure, .invalid)
            }
            if case .confirmed = try handoff(doc, .assignment, nil).owner { XCTFail(id) }
        }
    }

    func testReplayRequiresCurrentIndependentAssignment() throws {
        let input = document("Owner: @alice\nOwner: @alice")
        let ref = M.ReviewEvidence(page: 7, scalars: 7..<13)
        let record = M.OwnerAssignment(context: context, input: input, personID: "alice", evidence: ref)
        XCTAssertEqual(try handoff(input, .assignment, nil).owner, .unverified)
        XCTAssertEqual(try handoff(input, .assignment, record).owner, .confirmed("alice"))
        XCTAssertEqual(try handoff(input, .assignment, nil).owner, .unverified) // revoked
        let wrongEdition = try handoff(input, .assignment, record, edition: "3")
        XCTAssertEqual(wrongEdition.owner, .unverified)
        XCTAssertEqual(wrongEdition.needs.items.last?.reason, .editionMismatch)

        for role in [M.HandoffSource.report, .quotation, .candidate] {
            XCTAssertThrowsError(try handoff(input, role, record))
        }
        for other in [ProductContext(requestId: "q", scopeRef: "s", workId: "work", revision: "r1"),
                      ProductContext(requestId: "q", scopeRef: "scope", workId: "w", revision: "r1"),
                      ProductContext(requestId: "q", scopeRef: "scope", workId: "work", revision: "r2")] {
            let changed = M.OwnerAssignment(context: other, input: input, personID: "alice", evidence: ref)
            XCTAssertThrowsError(try handoff(input, .assignment, changed))
        }
        var changed = input
        changed.pages[1].text += "\nDate: 2026-12-24"
        XCTAssertThrowsError(try handoff(changed, .assignment, record)) {
            XCTAssertEqual($0 as? ProductFailure, .stale)
        }
        changed.pages.removeLast()
        XCTAssertThrowsError(try handoff(changed, .assignment, record))
        changed = input
        changed.sourceRef = "other"
        for bad in [M.OwnerAssignment(context: context, input: input, personID: "bob", evidence: ref),
                    M.OwnerAssignment(context: context, input: changed, personID: "alice", evidence: ref),
                    M.OwnerAssignment(context: context, input: input, personID: "alice",
                                      evidence: .init(page: 7, scalars: 21..<27))] {
            XCTAssertThrowsError(try handoff(input, .assignment, bad)) {
                XCTAssertEqual($0 as? ProductFailure, .denied)
            }
        }
    }

    func testRestoredQuotationOrCandidateCannotBecomeAnAssignment() throws {
        // Simulate the host's saved envelope in memory. The stored display result
        // is deliberately false and must never be fed back as an assignment.
        struct Saved: Codable {
            let kind, text, displayedOwner, revision: String
        }
        for kind in ["quotation", "candidate"] {
            let original = Saved(kind: kind, text: "Owner: @alice", displayedOwner: "alice", revision: "r1")
            let saved = try JSONEncoder().encode(original)
            let restored = try JSONDecoder().decode(Saved.self, from: saved)
            let doc = document(restored.text)
            let source: M.HandoffSource = restored.kind == "quotation" ? .quotation : .candidate
            let result = try handoff(doc, source, nil)
            XCTAssertEqual(restored.displayedOwner, "alice")
            XCTAssertEqual(result.source, source)
            XCTAssertEqual(result.owner, .unverified)
            XCTAssertEqual(result.needs.items.first?.reason, .missing)
            XCTAssertEqual(result.evidence, [.init(page: 7, scalars: 7..<13)])

            let forged = M.OwnerAssignment(context: context, input: doc, personID: restored.displayedOwner,
                evidence: .init(page: 7, scalars: 7..<13))
            XCTAssertThrowsError(try handoff(doc, source, forged)) {
                XCTAssertEqual($0 as? ProductFailure, .denied)
            }
        }
    }

    func testRestoredAssignmentRejectsMovedEvidenceAndChangedRevision() throws {
        struct Saved: Codable {
            let originalText, personID, revision: String
            let page, start, end: Int
        }
        let saved = Saved(originalText: "Owner: @alice", personID: "alice", revision: "r1",
                          page: 7, start: 7, end: 13)
        let restored = try JSONDecoder().decode(Saved.self, from: JSONEncoder().encode(saved))
        let original = document(restored.originalText)
        let savedContext = ProductContext(requestId: "first", scopeRef: "scope", workId: "work",
                                          revision: restored.revision)
        let record = M.OwnerAssignment(context: savedContext, input: original, personID: restored.personID,
            evidence: .init(page: restored.page, scalars: restored.start..<restored.end))
        XCTAssertEqual(try handoff(original, .assignment, record).owner, .confirmed("alice"))

        // The literal is unchanged but shifted by an emoji and CRLF. The old
        // snapshot and scalar location cannot be reused for the current page.
        let moved = document("📎\r\n" + restored.originalText)
        XCTAssertThrowsError(try handoff(moved, .assignment, record)) {
            XCTAssertEqual($0 as? ProductFailure, .stale)
        }
        let changedContext = ProductContext(requestId: "next", scopeRef: "scope", workId: "work", revision: "r2")
        XCTAssertThrowsError(try M.reviewHandoff(original, context: changedContext, sourceRef: "doc",
            currentRevision: "r2", requiredPages: [2: "Title: Plan\nRevision: 2", 7: restored.originalText],
            requiredEdition: "2", source: .assignment, assignment: record)) {
                XCTAssertEqual($0 as? ProductFailure, .stale)
            }
        let wrongRange = M.OwnerAssignment(context: savedContext, input: original, personID: restored.personID,
            evidence: .init(page: restored.page, scalars: (restored.start + 1)..<(restored.end + 1)))
        XCTAssertThrowsError(try handoff(original, .assignment, wrongRange)) {
            XCTAssertEqual($0 as? ProductFailure, .denied)
        }
    }
}
