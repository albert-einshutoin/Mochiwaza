import Foundation
import XCTest
@testable import Mochiwaza

final class MeetingReviewNeedsTests: XCTestCase {
    private typealias M = MeetingExtraction
    private let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "snap-1")

    func testBilingualHandoff() throws {
        typealias Expected = (String, M.ReviewItem.Reason, [String])
        var documents = 0, total = 0, gaps = 0, checklist = 0, carried = 0, ranges = 0
        for ja in [true, false] {
            let title = ja ? "件名:" : "Title:"
            let revision = ja ? "版:" : "Revision:"
            let label = ja ? "日付:" : "Date:"
            let alias = ja ? "開催日" : "Meeting date"
            let first = "2026-12-24", second = "2026-12-25"
            let base = "📎e\u{301}\r\n\(title)A\r\n\(revision)2"
            let complete = base + "\n" + label + first
            let bad = alias + ":?"
            let other = alias + ":" + second
            let rows: [(String, String, [Expected])] = [
                (complete, "", []),
                (base, "", [("meetingDate", .missing, [])]),
                (base, other, [("meetingDate", .missing, [second])]),
                (base, label, [("meetingDate", .unreadable, [label])]),
                (complete, label + "?\n" + label + second + "\n" + label + "?", [
                    ("meetingDate", .conflict, [first, second])]),
                (complete, bad, [("meetingDate", .unreadable, [bad])]),
                (complete, other, [("meetingDate", .conflict, [first, second])]),
                (complete, alias + "\tTime\n" + second + "\t12", [("meetingDate", .conflict, [first, second])]),
                (complete, alias + "\tTime", [("meetingDate", .unreadable, [alias + "\tTime"])]),
                (title + "A\n" + label + first, revision + "1", [("revision", .editionMismatch, ["1"])]),
                (revision + "2\n" + label, revision + "3", [
                    ("title", .missing, []), ("meetingDate", .unreadable, [label]),
                    ("revision", .conflict, ["2", "3"])]),
                ("", "", [("title", .missing, []), ("meetingDate", .missing, []), ("revision", .missing, [])])
            ]
            for (a, b, expected) in rows {
                let pages = [2: a, 7: b]
                let input = M.Input(sourceRef: "doc", pageBudget: 2, pages: [
                    .init(page: 7, text: b), .init(page: 2, text: a)
                ])
                let out = try ProductPort<M>().extractSelected(input, context: context,
                    sourceRef: "doc", requiredPages: pages)
                let targets = Set(expected.map { $0.0 })
                let open = Set(out.gaps.map(\.field))
                // Article-inspired checklist, using existing local checks. No haro runtime.
                var pending = open
                switch try M.reviewMeetingDate(input, requiredPages: [2, 7]) {
                case .candidate: break
                case .missing, .unreadable, .conflict: pending.insert("meetingDate")
                }
                if out.fields.contains(where: { $0.field == "revision" && $0.value != "2" }) {
                    pending.insert("revision")
                }
                XCTAssertTrue(open.isSubset(of: targets))
                XCTAssertEqual(pending, targets)
                let review = try M.reviewNeeds(input, context: context, sourceRef: "doc",
                    currentRevision: "snap-1", requiredPages: pages, requiredEdition: "2")
                XCTAssertEqual(review.requiredPages, [2, 7])
                XCTAssertEqual(review.sourceRef, "doc")
                XCTAssertEqual(review.context.workId, context.workId)
                XCTAssertEqual(review.context.scopeRef, context.scopeRef)
                XCTAssertEqual(review.context.revision, "snap-1")
                XCTAssertEqual(review.items.map(\.field), expected.map { $0.0 })
                for (item, goal) in zip(review.items, expected) {
                    XCTAssertEqual(item.reason, goal.1)
                    let literals = try item.evidence.map { ref -> String in
                        let text = try XCTUnwrap(pages[ref.page])
                        let scalars = Array(text.unicodeScalars)
                        guard !ref.scalars.isEmpty, ref.scalars.lowerBound >= 0,
                              ref.scalars.upperBound <= scalars.count else { throw ProductFailure.invalid }
                        return String(String.UnicodeScalarView(scalars[ref.scalars]))
                    }
                    XCTAssertEqual(literals.map { Array($0.utf8) }, goal.2.map { Array($0.utf8) })
                    ranges += literals.count
                }
                documents += 1
                total += targets.count
                gaps += open.count
                checklist += pending.count
                carried += review.items.count
            }
        }
        print("E13 documents=\(documents) expected=\(total) gaps=\(gaps) checklist=\(checklist) carried=\(carried) ranges=\(ranges)")
    }

    func testDoNotReuseAnOldOrIncompleteSnapshot() throws {
        let page = M.Page(page: 2, text: "Title:é\nRevision:2")
        func check(_ pages: [M.Page], current: String = "snap-1", source: String = "doc",
                   required: [Int: String], error: ProductFailure) {
            let input = M.Input(sourceRef: "doc", pageBudget: 64, pages: pages)
            XCTAssertThrowsError(try M.reviewNeeds(input, context: context, sourceRef: source,
                currentRevision: current, requiredPages: required)) {
                XCTAssertEqual($0 as? ProductFailure, error)
            }
        }
        let approved = [2: page.text]
        check([page], current: "snap-2", required: approved, error: .stale)
        check([page], source: "other", required: approved, error: .denied)
        check([page], required: [2: page.text.decomposedStringWithCanonicalMapping], error: .stale)
        check([page], required: [2: page.text, 7: ""], error: .denied)
        check([page, page], required: approved, error: .invalid)
        check([], required: [:], error: .denied)
        let long = String(repeating: "x", count: 65536)
        check((1...16).map { .init(page: $0, text: long) },
              required: Dictionary(uniqueKeysWithValues: (1...16).map { ($0, long) }), error: .limit)
    }

    func testRecomputeConflictsWhenTheSnapshotChanges() throws {
        func needs(_ version: String, _ text: String) throws -> M.ReviewNeeds {
            let input = M.Input(sourceRef: "doc", pageBudget: 1, pages: [.init(page: 3, text: text)])
            let ctx = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: version)
            return try M.reviewNeeds(input, context: ctx, sourceRef: "doc",
                                     currentRevision: version, requiredPages: [3: text])
        }
        let prefix = "Date:2026-12-24\nRevision:2\n"
        let titles = String(repeating: "Title:é\n", count: 100) + "Title:e\u{301}\nTitle:B"
        let a = try needs("v1", prefix + titles)
        XCTAssertEqual(a.items.map(\.reason), [.conflict])
        XCTAssertEqual(a.items.first?.evidence.map(\.scalars.count), [1, 2])
        XCTAssertEqual(try needs("v1", prefix + titles).items, a.items)
        XCTAssertTrue(try needs("v2", prefix + "Title:A").items.isEmpty)
        XCTAssertEqual(try needs("v3", prefix).items.map(\.reason), [.missing])
    }
}
