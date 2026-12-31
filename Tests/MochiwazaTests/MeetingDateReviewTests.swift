import Foundation
import XCTest
@testable import Mochiwaza

final class MeetingDateReviewTests: XCTestCase {
    private func request(_ texts: [String], budget: Int = 2, duplicate: Bool = false) throws -> Data {
        let pages = texts.enumerated().map { MeetingExtraction.Page(page: duplicate ? 1 : $0.offset + 1, text: $0.element) }
        let input = MeetingExtraction.Input(sourceRef: "doc", pageBudget: budget, pages: pages.reversed())
        return try ProductWire.encode(ProductWire.Request(schema: MeetingExtraction.schema,
            requestId: "r", scopeRef: "s", workId: "w", revision: "rev", input: input))
    }

    private func review(_ text: String) throws -> Product.MeetingDateReview {
        try Product.reviewMeetingDate(in: request([text]), scope: .single(requiredPages: [1]))
    }

    func testLiteralAndISOStaySeparate() throws {
        for (label, raw) in [("日付:", "2024年9月6日"), ("開催日　", "2024年09月06日（金曜）"),
                             ("Meeting Date: ", "Friday, 06 September 2024"), ("Date：", "6 September 2024")] {
            let prefix = "📅e\u{301}\r\n締切:2024-09-07\u{2028}" + label
            let start = prefix.unicodeScalars.count
            let q = try request([prefix + raw + "\t", "Date:2024-09-06"])
            XCTAssertEqual(try Product.reviewMeetingDate(in: q, scope: .single(requiredPages: [1, 2])),
                           .candidate(iso: "2024-09-06", literal: raw, page: 1,
                                      scalars: start..<(start + raw.unicodeScalars.count)))
        }
    }

    func testNeverRepairOrIgnoreAnUnreadableOccurrence() throws {
        for raw in ["2025年3年14日（金曜）", "令和7年（2025年）9月4日（木）", "4月11日(金)", "2023年2月29日",
                    "2024年9月6日（木曜）", "Saturday, 6 September 2024", "Fri 6 September 2024",
                    "31 April 2024", "6 September 2024 13:00", "09/06/2024", "", String(repeating: "1", count: 65),
                    "1  May 2026", "1 May +026", "1 May 2026,", "Friday,, 1 May 2026", "001 May 2026"] {
            let line = "Meeting date: " + raw
            XCTAssertEqual(try review(line), .unreadable, raw)
            XCTAssertEqual(try review("Date:2024-09-06\n" + line), .unreadable, raw)
            XCTAssertEqual(try review(line + "\nDate:2024-09-06\n開催日 2024年9月7日"), .conflict)
        }
        XCTAssertEqual(try review("開催日程：2024年9月6日\nUpdated:2024-09-06\nDate of issue:2024-09-06\n2024-09-06"), .missing)
        XCTAssertEqual(try review("開催日：2024年2月29日（木）\nDate:2024-03-01\n日付:"), .conflict)
    }

    func testReviewDoesNotRewriteOrReplaceV1() throws {
        let q = try request(["Title: Plan\nDate:2024-09-07\nRevision:2", "開催日：2024年9月6日（金曜）"])
        let scope = Product.MeetingScope.single(requiredPages: [1, 2])
        let reply = Product.respond(q)
        let result = try ProductWire.decode(ProductWire.Response<MeetingExtraction.Output>.self, from: reply)
        XCTAssertEqual(result.output?.fields.map(\.value), ["Plan", "2024-09-07", "2"])
        XCTAssertEqual(try Product.reviewMeetingDate(in: q, scope: scope), .conflict)
        try Product.verifyExtraction(reply, for: q, scope: scope)
    }

    func testTableColumnAndOriginalBounds() throws {
        let prefix = "📅e\u{301}\r\nTime\tMeeting date\tMinutes\r\n1pm\t  "
        let literal = "Wednesday 6 May 2026"
        let row = prefix + literal + "　\t\nDate:2026-05-06"
        let start = prefix.unicodeScalars.count
        XCTAssertEqual(try review(row), .candidate(iso: "2026-05-06", literal: literal, page: 1,
                        scalars: start..<(start + literal.unicodeScalars.count)))
        XCTAssertEqual(try review("開催日\t回\n2024年2月29日\t1\nDate:2024-03-01"), .conflict)
        XCTAssertEqual(try review("Meeting date\t1 May 2026"),
                       .candidate(iso: "2026-05-01", literal: "1 May 2026", page: 1, scalars: 13..<23))
        XCTAssertEqual(try review("開催日\t回\n2024年2月29日\t1\n2024年3月1日\t2"), .conflict)
    }

    func testBrokenTableAndMultipleRecordsBlockAnOtherwiseValidDay() throws {
        let tooWide = String(repeating: "x\t", count: 17) + "Meeting date\n"
            + String(repeating: "y\t", count: 17) + "1 March 2024"
        XCTAssertEqual(try review("Date:2024-02-29\n" + tooWide), .unreadable)
        XCTAssertEqual(try review("Meeting date\tTime\n1 March 2024\t1pm\nDate:\t2024-02-29"), .conflict)
        for table in ["Meeting date\tTime", "Meeting date\tTime\n2024-02-29",
                      "Time\tMeeting date\n1pm\t", "Meeting date\tTime\n\n2024-02-29\t1pm",
                      "開催日\t回\n2024年2月29日\t1\n2024年2月29日\t2", "開催日\t不明\n2024-02-29\tx",
                      "Meeting date\t開催日\n2024-02-29\t2024-02-29", "Time\tMeeting date\n\t2024-02-30"] {
            XCTAssertEqual(try review("Date:2024-02-29\n" + table), .unreadable, table)
        }
    }

    func testScheduleWithOneExplicitDateColumnOnlyContributesConflicts() throws {
        let prefix = "Date:2025-09-02\n"
        let table = "開催日\t月\t日\n2025-09-03\t9\t3"
        XCTAssertEqual(try review(prefix + table), .conflict)
        XCTAssertEqual(try review(table + "\n" + prefix), .conflict)
        XCTAssertEqual(try review(table), .unreadable)
        XCTAssertEqual(try review(prefix + "開催日\t月\t日\n2025-09-02\t9\t2"), .unreadable)
        XCTAssertEqual(try review(table + "\n2025-09-04\t9\t4"), .conflict)
        XCTAssertEqual(try review(prefix + "年月日\tMeeting date\t曜日\r\n9/3\t3 September 2025\t水"), .conflict)
        XCTAssertEqual(try review(prefix + "曜\t日　程\tMeeting Date\tTime\n水\t本会議\t2025年9月3日\t15時"), .conflict)
        for extra in ["不明", "", "月", "月日", "曜日\t曜", "日程\t会議日程", "Meeting date", "開催日"] {
            let values = extra.split(separator: "\t", omittingEmptySubsequences: false).map { _ in "別欄" }
            let header = "開催日\t月\t日\t" + extra
            let row = "2025-09-03\t9\t3\t" + values.joined(separator: "\t")
            XCTAssertEqual(try review(prefix + header + "\n" + row), .unreadable, extra)
        }
        for malformed in ["開催日\t月\n2025-09-03\t9", "開催日\t月\t日\n2025-09-03\t9",
                          "開催日\t月\t日\n\n2025-09-03\t9\t3", "開催日\t月\t日\n2025-02-30\t9\t3",
                          "開催日\t月\t日\n\t9\t3", "開催日\t曜\t日程\t月\n2025-09-03\t水\tA\t9"] {
            XCTAssertEqual(try review(prefix + malformed), .unreadable, malformed)
        }
    }

    func testCalendarCannotBeResolvedFromAnUnrelatedISODate() throws {
        for header in ["月\t日\t曜\t日 程\t備考", "月日\t曜日\t会議名", "年 月 日\t日程", "\t曜\t日　程"] {
            let table = header + "\r\n9\t2\t火\t本会議\t\n\t3\t水\t委員会\t"
            XCTAssertEqual(try review(table), .unreadable)
            XCTAssertEqual(try review("Date:2025-09-02\n" + table), .unreadable)
            XCTAssertEqual(try review(table + "\nDate:2025-09-02\n日付:2025-09-03"), .conflict)
            let q = try request(["Date:2025-09-02", table])
            XCTAssertEqual(try Product.reviewMeetingDate(in: q, scope: .single(requiredPages: [1, 2])), .unreadable)
            XCTAssertThrowsError(try Product.reviewMeetingDate(in: q, scope: .mixed))
        }
        XCTAssertEqual(try review("月報\t日程案\nDate:2025-09-02"),
                       .candidate(iso: "2025-09-02", literal: "2025-09-02", page: 1, scalars: 12..<22))
        XCTAssertEqual(try review("Date:2025-09-02\n開催日\t会議名\t回\n2025-09-03\t月\t日"), .conflict)
    }

    func testImportedKernelRetainsContradictionAndRequiresEveryPage() throws {
        let q = try request(["Date:2024-02-29", "開催日：2024年3月1日"])
        let input = try ProductWire.decode(ProductWire.Request<MeetingExtraction.Input>.self, from: q).input
        XCTAssertEqual(try MeetingExtraction.reviewMeetingDate(input, requiredPages: [1, 2]), .conflict)
        XCTAssertThrowsError(try MeetingExtraction.reviewMeetingDate(input, requiredPages: [1]))
        var overBudget = input
        overBudget.pageBudget = 1
        XCTAssertThrowsError(try MeetingExtraction.reviewMeetingDate(overBudget, requiredPages: [1, 2])) {
            XCTAssertEqual($0 as? ProductFailure, .limit)
        }
        XCTAssertEqual(try review("Date:2024-02-29\nDate:bad\nDate:2024-02-29"), .unreadable)
    }

    func testScopeAndBudgetsRemainMandatory() throws {
        let q = try request(["開催日：2024年9月6日", "Date:2024-09-07"])
        for scope in [Product.MeetingScope.mixed, .unresolved, .single(requiredPages: [1]), .single(requiredPages: [])] {
            XCTAssertThrowsError(try Product.reviewMeetingDate(in: q, scope: scope))
        }
        let both = Product.MeetingScope.single(requiredPages: [1, 2])
        XCTAssertThrowsError(try Product.reviewMeetingDate(in: request(["a", "b"], budget: 1), scope: both)) {
            XCTAssertEqual($0 as? ProductFailure, .limit)
        }
        let duplicate = try request(["a", "b"], duplicate: true)
        XCTAssertThrowsError(try Product.reviewMeetingDate(in: duplicate, scope: both)) {
            XCTAssertEqual($0 as? ProductFailure, .invalid)
        }
        XCTAssertThrowsError(try Product.reviewMeetingDate(in: Data(repeating: 32, count: Product.maxBytes + 1), scope: both)) {
            XCTAssertEqual($0 as? ProductFailure, .limit)
        }
    }
}
