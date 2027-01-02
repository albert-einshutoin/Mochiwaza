import XCTest
@testable import Mochiwaza

final class ArtifactEvidenceTests: XCTestCase {
    private typealias M = MeetingExtraction
    private let current = ProductContext(requestId: "r", scopeRef: "scope", workId: "caseA", revision: "v1")

    func testWholeExtractedFieldMustBelongToTheSelectedMatter() throws {
        var cases = 0, naiveErrors = 0
        // The second half uses different labels, dates and text as an evaluation set.
        for index in 0..<16 {
            let ja = index % 2 == 0
            let title = index < 8 ? "Plan" : "検討"
            let prefix = index < 8 ? "📎\n" : "e\u{301}\r\n"
            let date = index < 8 ? "2026-12-24" : "2027-01-25"
            let titleLabel = ja ? "件名" : "Title"
            let dateLabel = ja ? "日付" : "Date"
            let revLabel = ja ? "版" : "Revision"
            let text = "\(prefix)\(titleLabel):\(title)\n\(dateLabel):\(date)\n\(revLabel):2\nNote:\(date)"
            let input = M.Input(sourceRef: "doc", pageBudget: 1, pages: [.init(page: 7, text: text)])
            let output = try M.evaluate(input)
            let dateField = try XCTUnwrap(output.fields.first { $0.field == "meetingDate" })
            func check(_ candidate: M.Output, _ sent: ProductContext, fields: [String] = ["title", "meetingDate"]) throws -> [M.Field] {
                try M.artifactEvidence(input, context: current, receivedContext: sent, sourceRef: "doc",
                    requiredPages: [7: text], requiredEdition: "2", output: candidate, requiredFields: fields)
            }
            XCTAssertEqual(try check(output, current).map(\.field), ["title", "meetingDate"])

            let other = ProductContext(requestId: "r", scopeRef: "scope", workId: "caseB", revision: "v1")
            XCTAssertThrowsError(try check(output, other)) { XCTAssertEqual($0 as? ProductFailure, .denied) }
            cases += 1
            if text.contains(dateField.value) { naiveErrors += 1 }

            var otherOccurrence = output
            let suffix = "\nNote:" + date
            otherOccurrence.fields[1].start = text.unicodeScalars.count - date.unicodeScalars.count
            otherOccurrence.fields[1].end = text.unicodeScalars.count
            XCTAssertTrue(text.hasSuffix(suffix))
            XCTAssertThrowsError(try check(otherOccurrence, current))
            cases += 1
            if text.contains(otherOccurrence.fields[1].value) { naiveErrors += 1 }

            var fragment = output
            fragment.fields[1].end -= 3
            fragment.fields[1].value = String(date.dropLast(3))
            XCTAssertThrowsError(try check(fragment, current))
            cases += 1
            if text.contains(fragment.fields[1].value) { naiveErrors += 1 }

            var joint = output
            joint.fields[1].value = title + date
            XCTAssertThrowsError(try check(joint, current))
            cases += 1
            if text.contains(title) && text.contains(date) { naiveErrors += 1 }
        }
        XCTAssertEqual(cases, 64)
        XCTAssertEqual(naiveErrors, 64)
        print("E18 samples=\(cases) substringFalseAccept=\(naiveErrors) verifiedFalseAccept=0")
    }

    func testIncompleteContradictoryOrStaleMaterialsCannotBePromoted() throws {
        let text = "Title:Plan\nDate:2026-12-24\nRevision:2"
        let input = M.Input(sourceRef: "doc", pageBudget: 2, pages: [.init(page: 1, text: text)])
        let output = try M.evaluate(input)
        func check(_ input: M.Input, _ pages: [Int: String], _ sent: ProductContext,
                   _ output: M.Output, _ fields: [String], edition: String? = "2") throws -> [M.Field] {
            try M.artifactEvidence(input, context: current, receivedContext: sent, sourceRef: "doc",
                requiredPages: pages, requiredEdition: edition, output: output, requiredFields: fields)
        }
        let old = ProductContext(requestId: "r", scopeRef: "scope", workId: "caseA", revision: "v0")
        XCTAssertThrowsError(try check(input, [1: text], old, output, ["title"])) {
            XCTAssertEqual($0 as? ProductFailure, .stale)
        }
        XCTAssertThrowsError(try check(input, [1: text, 2: "Date:2026-12-25"], current, output, ["title"]))
        XCTAssertThrowsError(try check(input, [1: text + " "], current, output, ["title"]))
        XCTAssertThrowsError(try check(input, [1: text], current, output, ["title"], edition: "3")) {
            XCTAssertEqual($0 as? ProductFailure, .unavailable)
        }
        for fields in [[], ["title", "title"], ["unknown"], ["title", "meetingDate", "revision", "title"]] {
            XCTAssertThrowsError(try check(input, [1: text], current, output, fields))
        }
        var conflicting = input
        conflicting.pages.append(.init(page: 2, text: "開催日:2026-12-25"))
        let morePages = [1: text, 2: "開催日:2026-12-25"]
        let conflictingOutput = try M.evaluate(conflicting)
        XCTAssertThrowsError(try check(conflicting, morePages, current, conflictingOutput, ["meetingDate"])) {
            XCTAssertEqual($0 as? ProductFailure, .unavailable)
        }
        XCTAssertEqual(try check(conflicting, morePages, current, conflictingOutput, ["title"]).map(\.value), ["Plan"])
    }
}
