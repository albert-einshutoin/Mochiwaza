import Foundation
import XCTest
@testable import Mochiwaza

final class MeetingExtractionTests: XCTestCase {
    private typealias Extraction = MeetingExtraction
    private let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "v1")
    private let local = ProductPort<Extraction>()

    private func exchange(_ output: Extraction.Output) -> ProductPort<Extraction> {
        ProductPort(location: .local) { data in
            let request = try ProductWire.decode(ProductWire.Request<Extraction.Input>.self, from: data)
            return try ProductWire.encode(ProductWire.Response(
                schema: request.schema, requestId: request.requestId, scopeRef: request.scopeRef,
                workId: request.workId, expectedRevision: request.revision, output: output, error: nil))
        }
    }

    private func reject(_ output: Extraction.Output, for input: Extraction.Input,
                        _ failure: ProductFailure = .invalid, line: UInt = #line) {
        XCTAssertThrowsError(try exchange(output).call(input, context: context), line: line) {
            XCTAssertEqual($0 as? ProductFailure, failure, line: line)
        }
    }

    func testExchangeRequiresTheLabelledValueAndExactScalarRange() throws {
        let input = Extraction.Input(sourceRef: "doc", pageBudget: 1, pages: [
            .init(page: 1, text: "Title: Cafe\u{301}\nDate:2026-12-24\n締切:2026-12-24\nRevision:3")
        ])
        let correct = try local.call(input, context: context)
        XCTAssertEqual(try exchange(correct).call(input, context: context), correct)
        var reply = correct
        reply.fields[1].start += 14
        reply.fields[1].end += 14
        reject(reply, for: input) // Same date in a different field.
        reply = correct
        reply.fields[0].value = "Café"
        reject(reply, for: input) // Swift String equality folds canonical equivalents.
        reply.fields[0].value = "Invented"
        reject(reply, for: input)
        reply.fields[0].value = "Cafe"
        reply.fields[0].end -= 1
        reject(reply, for: input)
        reply = correct
        reply.fields[0].end = 65536
        reject(reply, for: input)
        reply.fields[1].page = 2
        reject(reply, for: input, .denied)
        reply = correct
        reply.fields[0].page = 2
        reject(reply, for: input, .denied)
        reply = correct
        reply.sourceRef = "other"
        reject(reply, for: input, .denied)
    }

    func testExchangeCannotHideEvidenceOrInventReasons() throws {
        let input = Extraction.Input(sourceRef: "doc", pageBudget: 2, pages: [
            .init(page: 1, text: "Title:Plan\nDate:2026-12-24\nRevision:3"),
            .init(page: 2, text: "日付:2026-12-25")
        ])
        var first = input
        first.pages.removeLast()
        let complete = try local.call(first, context: context)
        let partial = try local.call(input, context: context)
        XCTAssertEqual(try exchange(partial).call(input, context: context), partial)
        reject(complete, for: input)
        reject(partial, for: first)
        var reply = partial
        reply.status = "complete"
        reject(reply, for: input)
        reply = partial
        reply.gaps[0].reason = "missing"
        reject(reply, for: input)
        reply.fields = []
        reply.status = "abstain"
        reply.gaps += [.init(field: "title", reason: "missing"), .init(field: "revision", reason: "missing")]
        reject(reply, for: input)
    }

    func testConflictSurvivesUnreadableLinesInAnyPosition() throws {
        for index in 0...2 {
            var lines = ["日付:2026-12-24", "Date:2026-12-25"]
            lines.insert("日付:2026-02-30", at: index)
            let input = Extraction.Input(sourceRef: "doc", pageBudget: 1, pages: [
                .init(page: 1, text: lines.joined(separator: "\r"))
            ])
            let expected = Extraction.Output(status: "abstain", sourceRef: "doc", fields: [], gaps: [
                .init(field: "title", reason: "missing"), .init(field: "meetingDate", reason: "conflict"),
                .init(field: "revision", reason: "missing")
            ])
            for port in [local, exchange(expected)] {
                XCTAssertEqual(try port.call(input, context: context), expected)
            }
        }
    }

    func testInvalidPageSelectionNeverReachesExchange() {
        let port = ProductPort<Extraction>(location: .local) { _ in
            XCTFail("Invalid page selection reached the exchange")
            throw ProductFailure.unavailable
        }
        let page = Extraction.Page(page: 1, text: "Title: Plan")
        let other = Extraction.Page(page: 2, text: "版:2")
        for (budget, last, failure) in [(1, other, ProductFailure.limit), (2, page, .invalid)] {
            let input = Extraction.Input(sourceRef: "doc", pageBudget: budget, pages: [page, last])
            for adapter in [local, port] {
                XCTAssertThrowsError(try adapter.call(input, context: context)) {
                    XCTAssertEqual($0 as? ProductFailure, failure)
                }
            }
        }
    }

    func testSelectionIsCheckedBeforeSharingAnyPage() throws {
        let original = "Title:Café\r\nRevision:3"
        let required = [1: original]
        let page = Extraction.Page(page: 1, text: original)
        let report = Extraction.Page(page: 2, text: "Date:2026-12-24")
        let blocked = ProductPort<Extraction>(location: .local) { _ in
            XCTFail("Shared an unapproved input")
            throw ProductFailure.unavailable
        }
        let cases: [(String, [Extraction.Page], ProductFailure)] = [
            ("other", [page], .denied), ("doc", [], .denied), ("doc", [report], .denied),
            ("doc", [page, report], .denied), ("doc", [page, page], .invalid),
            ("doc", [.init(page: 1, text: original + "\n" + report.text)], .stale),
            ("doc", [.init(page: 1, text: original.decomposedStringWithCanonicalMapping)], .stale),
            ("doc", [.init(page: 1, text: original.replacingOccurrences(of: "\r\n", with: "\n"))], .stale)
        ]
        for (ref, pages, failure) in cases {
            let input = Extraction.Input(sourceRef: ref, pageBudget: 2, pages: pages)
            for port in [local, blocked] {
                XCTAssertThrowsError(try port.extractSelected(input, context: context, sourceRef: "doc",
                                                              requiredPages: required)) {
                    XCTAssertEqual($0 as? ProductFailure, failure)
                }
            }
        }
        let input = Extraction.Input(sourceRef: "doc", pageBudget: 1, pages: [page])
        let unregistered = ProductPort<Extraction> { _ in
            XCTFail("Unknown location reached the adapter")
            throw ProductFailure.unavailable
        }
        XCTAssertThrowsError(try unregistered.extractSelected(input, context: context, sourceRef: "doc",
                                                             requiredPages: required)) {
            XCTAssertEqual($0 as? ProductFailure, .denied)
        }
        XCTAssertThrowsError(try blocked.extractSelected(input, context: context, sourceRef: "doc",
                                                        requiredPages: [:]))
        XCTAssertThrowsError(try blocked.extractSelected(input, context: context, sourceRef: "doc",
                                                        requiredPages: [1: original, 2: report.text]))
    }

    func testSelectedExtractionRetainsTheWireAndRejectsCrossStageEvidence() throws {
        let source = "Title:Plan\nRevision:3\nSend the meeting report"
        let required = [1: source, 3: ""]
        let input = Extraction.Input(sourceRef: "doc", pageBudget: 2, pages: [
            .init(page: 3, text: ""), .init(page: 1, text: source)
        ])
        let adapter = ProductPort<Extraction>(location: .local) { data in
            try Product.validateSelection(in: data, sourceRef: "doc", requiredPages: required)
            let request = try ProductWire.decode(ProductWire.Request<Extraction.Input>.self, from: data)
            XCTAssertEqual(request.input, input)
            return Product.respond(data)
        }
        let expected = try local.call(input, context: context)
        XCTAssertEqual(expected.status, "partial")
        XCTAssertEqual(expected.gaps, [.init(field: "meetingDate", reason: "missing")])
        XCTAssertEqual(try adapter.extractSelected(input, context: context, sourceRef: "doc",
                                                   requiredPages: required), expected)
        var other = input
        other.pages[1].text += "\nDate:2026-12-24"
        let result = try local.call(other, context: context)
        XCTAssertThrowsError(try exchange(result).extractSelected(input, context: context, sourceRef: "doc",
                                                                  requiredPages: required))
        let data = try ProductWire.encode(ProductWire.Request(schema: Extraction.schema, requestId: "r",
            scopeRef: "s", workId: "w", revision: "v1", input: other))
        XCTAssertThrowsError(try Product.validateSelection(in: data, sourceRef: "doc", requiredPages: required)) {
            XCTAssertEqual($0 as? ProductFailure, .stale)
        }
    }

    func testEveryThreeEventSequenceAgainstDistinctValidValues() throws {
        // The value IDs distinguish canonical equivalents even when Swift String == does not.
        for (label, field, a, b, bad) in [
            ("Title", "title", "Café", "Cafe\u{301}", ""),
            ("日付", "meetingDate", "2028-02-29", "2028-03-01", "2027-02-29"),
            ("版", "revision", "3", "4", String(repeating: "x", count: 257))
        ] {
            let lines = ["Other:\(a)", "\(label):\(bad)", "\(label):\(a)", "\(label):\(b)"]
            for i in 0..<64 {
                let ids = [i / 16, i / 4 % 4, i % 4]
                let pages = ids.enumerated().map { index, id in
                    Extraction.Page(page: index + 1, text: "📅\r\n" + lines[id])
                }
                let input = Extraction.Input(sourceRef: "doc", pageBudget: 3, pages: pages.reversed())
                let result = try local.call(input, context: context)
                let values = Set(ids.filter { $0 >= 2 })
                let reason = values.count == 2 ? "conflict" : ids.contains(1) ? "unreadable" :
                    values.isEmpty ? "missing" : nil
                XCTAssertEqual(result.gaps.first { $0.field == field }?.reason, reason, "\(label) \(ids)")
                if reason != nil {
                    XCTAssertTrue(result.fields.isEmpty)
                } else {
                    let first = try XCTUnwrap(ids.firstIndex { $0 >= 2 })
                    let selected = try XCTUnwrap(result.fields.first)
                    let expected = ids[first] == 2 ? a : b
                    XCTAssertEqual(selected.field, field)
                    XCTAssertEqual(selected.page, first + 1)
                    XCTAssertEqual(selected.start, 4 + label.unicodeScalars.count)
                    XCTAssertEqual(selected.end, selected.start + expected.unicodeScalars.count)
                    XCTAssertTrue(selected.value.unicodeScalars.elementsEqual(expected.unicodeScalars))
                }
            }
        }
    }

    func testDenseDatesKeepOtherFieldsAndOriginalScalarEndpoints() throws {
        let title = "👩‍💻 e\u{301}:X"
        let prefix = "📅\r\n\u{200b}件名：\t"
        let header = prefix + title + "　\u{2029}版:①\u{b}日付: "
        let date = "2028-02-29"
        let text = header + date + String(repeating: "\u{85}Date：　\(date)\t", count: 100)
        var input = Extraction.Input(sourceRef: "doc", pageBudget: 1, pages: [.init(page: 8, text: text)])
        let first = try local.call(input, context: context)
        XCTAssertEqual(first.fields.map(\.field), ["title", "meetingDate", "revision"])
        XCTAssertEqual(first.fields.first?.start, prefix.unicodeScalars.count)
        XCTAssertEqual(first.fields.first?.end, prefix.unicodeScalars.count + title.unicodeScalars.count)
        XCTAssertEqual(first.fields.first { $0.field == "meetingDate" }?.start, header.unicodeScalars.count)
        for (suffix, reason) in [("", nil as String?), ("\rDate:1900-02-29", "unreadable"),
                                 ("\rDate:2028-03-01\u{c}日付:?", "conflict")] {
            input.pages[0].text = text + suffix
            let result = try local.call(input, context: context)
            XCTAssertEqual(result.fields, first.fields.filter { reason == nil || $0.field != "meetingDate" })
            XCTAssertEqual(result.gaps, reason.map { [.init(field: "meetingDate", reason: $0)] } ?? [])
            XCTAssertEqual(try exchange(result).call(input, context: context), result)
            if reason != nil { reject(first, for: input) }
        }
        let scalars = Array(text.unicodeScalars)
        for item in first.fields {
            guard item.start >= 0, item.start < item.end, item.end <= scalars.count else {
                return XCTFail("Invalid scalar range: \(item)")
            }
            XCTAssertTrue(scalars[item.start..<item.end].elementsEqual(item.value.unicodeScalars))
        }
    }

    func testCalendarBoundariesAndInvalidFormats() throws {
        for (date, valid) in [("0000-01-01", true), ("1500-02-29", true),
                              ("1582-10-04", true), ("1582-10-05", false),
                              ("1582-10-14", false), ("1582-10-15", true),
                              ("1900-02-29", false), ("2000-02-29", true),
                              ("2026-02-30", false), ("2026-1-02", false),
                              ("２０２６-01-02", false), ("2026年1月2日", false)] {
            let input = Extraction.Input(sourceRef: "doc", pageBudget: 1, pages: [
                .init(page: 1, text: "Date:\(date)\n日付：\(date)")
            ])
            let output = try local.call(input, context: context)
            XCTAssertEqual(output.fields.first?.value, valid ? date : nil, date)
            XCTAssertEqual(output.gaps.first { $0.field == "meetingDate" }?.reason,
                           valid ? nil : "unreadable", date)
        }
    }

    func testPageAndMessageLimitsOnBothPaths() throws {
        let pages = (1...64).map { Extraction.Page(page: $0, text: "") }
        var input = Extraction.Input(sourceRef: "doc", pageBudget: 64, pages: pages)
        let output = try local.call(input, context: context)
        XCTAssertEqual(try exchange(output).call(input, context: context), output)
        for port in [local, exchange(output)] {
            input.pages = pages + [.init(page: 65, text: "")]
            XCTAssertThrowsError(try port.call(input, context: context)) {
                XCTAssertEqual($0 as? ProductFailure, .limit)
            }
            input.pages = (1...16).map { .init(page: $0, text: String(repeating: "x", count: 65536)) }
            XCTAssertThrowsError(try port.call(input, context: context)) {
                XCTAssertEqual($0 as? ProductFailure, .limit)
            }
        }
    }

    func testScalarLimitsAndFirstOccurrence() throws {
        let title = String(repeating: "📅", count: 256)
        let text = String(repeating: "x", count: 65536 - 260) + "\n件名:" + title
        var input = Extraction.Input(sourceRef: "doc", pageBudget: 1, pages: [.init(page: 1, text: text)])
        let output = try local.call(input, context: context)
        XCTAssertEqual(output.fields, [.init(field: "title", value: title, page: 1, start: 65280, end: 65536)])
        XCTAssertEqual(try exchange(output).call(input, context: context), output)
        input.pages[0].text += "x"
        XCTAssertThrowsError(try local.call(input, context: context)) {
            XCTAssertEqual($0 as? ProductFailure, .invalid)
        }
        input.pages[0].text = "件名:" + title + "x"
        let unreadable = try local.call(input, context: context)
        XCTAssertEqual(unreadable.gaps.first, .init(field: "title", reason: "unreadable"))
        input.pages[0].text = "版:2\n版:2"
        var later = try local.call(input, context: context)
        later.fields[0].start = 6
        later.fields[0].end = 7
        reject(later, for: input)
    }
}
