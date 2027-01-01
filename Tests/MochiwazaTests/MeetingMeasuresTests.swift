import XCTest
@testable import Mochiwaza

final class MeetingMeasuresTests: XCTestCase {
    private typealias M = MeetingExtraction

    private func input(_ texts: String...) -> M.Input {
        .init(sourceRef: "source", pageBudget: 64,
              pages: texts.enumerated().map { .init(page: $0.offset + 1, text: $0.element) })
    }

    func testOneDocumentPerCallWithoutFillingOrConverting() throws {
        let order = input("金額：12,000 円\n数量:3 個", "Amount:12000.00 JPY")
        XCTAssertEqual(try M.measures(order), ["amount": "12000 JPY", "quantity": "3 個"])
        XCTAssertEqual(try M.measures(input("数量:2 kg")), ["quantity": "2 kg"])
        XCTAssertEqual(try M.measures(input("Quantity:2,000 g")), ["quantity": "2000 g"])
        XCTAssertEqual(try M.measures(input("Amount:0.10 USD")), ["amount": "0.1 USD"])
        XCTAssertEqual(try M.measures(input("Title:Meeting\nRevision:1")), [:])
    }

    func testAmbiguityIsNotOmissionAndCatalogRetainsEvidence() throws {
        let prefix = "📎e\u{301}\r\n金額\t通貨\t数量\t単位\r\n"
        let row = "1,200\t円\t2.00\tkg"
        let table = prefix + row
        let valid = ["amount": "1200 JPY", "quantity": "2 kg"]
        XCTAssertEqual(try M.measures(input(table)), valid)
        for extra in ["Amount:1201 JPY", "Amount:1200 EUR", "Quantity:2000 g",
                      "金額:", "数量:-1 kg", "Quantity:2 unknown", "金額\t通貨\n1\t"] {
            for pair in [input(table, extra), input(extra, table)] {
                XCTAssertThrowsError(try M.measures(pair), extra) {
                    XCTAssertEqual($0 as? ProductFailure, .invalid)
                }
            }
        }

        let selection = try SkillCatalog.Selection(workId: "work", scopeRef: "scope", sourceRef: "source",
            revision: "r1", converter: "text", pages: [.init(8, "Amount:?\nAmount:1201 JPY"), .init(1, table)])
        let result = try SkillCatalog().run(SkillCatalog.Skill.measures.builtin, on: selection)
        let fields = result.artifact.findings
        XCTAssertEqual(fields.map(\.state), [.conflict, .observed])
        XCTAssertEqual(fields.map(\.value), [nil, "2 kg"])
        XCTAssertEqual(fields[0].evidence.map(\.page), [1, 8])
        let start = prefix.unicodeScalars.count
        try result.checkEvidence(field: "amount", index: 0, page: 1, range: start..<(start + 7),
                                 unit: .unicodeScalar, quote: "1,200\t円", on: selection)
    }

    func testBrokenTableCannotConfirmTheFirstRow() throws {
        let header = "Amount\tCurrency\n1\tUSD\n"
        let broken = header + "2\n3\tUSD\n数量:1 個"
        let selection = try SkillCatalog.Selection(workId: "work", scopeRef: "scope", sourceRef: "source",
            revision: "r1", converter: "text", pages: [.init(1, broken)])
        let result = try SkillCatalog().run(SkillCatalog.Skill.measures.builtin, on: selection)
        XCTAssertEqual(result.artifact.findings.map(\.state), [.unreadable, .observed])
        XCTAssertEqual(result.artifact.findings.map(\.value), [nil, "1 個"])
        XCTAssertThrowsError(try M.measures(input(broken))) { XCTAssertEqual($0 as? ProductFailure, .invalid) }
        let offset = header.unicodeScalars.count
        try result.checkEvidence(field: "amount", index: 0, page: 1, range: offset..<(offset + 1),
                                 unit: .unicodeScalar, quote: "2", on: selection)
        XCTAssertThrowsError(try M.measures(input("数量\t単位\r\n2\tkg\r\n 3.50 ")))
        XCTAssertEqual(try M.measures(input(header + "\n2")), ["amount": "1 USD"])
        XCTAssertEqual(try M.measures(input(header + "Notes: 2")), ["amount": "1 USD"])
    }

    func testEnforceInputBoundsBeforeReading() {
        func reject(_ source: M.Input, _ error: ProductFailure) {
            XCTAssertThrowsError(try M.measures(source)) { XCTAssertEqual($0 as? ProductFailure, error) }
        }
        reject(input(), .denied)
        var source = input("金額:1 円", "金額:2 円")
        source.pageBudget = 1
        reject(source, .limit)
        source.pageBudget = 2
        source.pages[1].page = 1
        reject(source, .invalid)
        reject(input(String(repeating: "a", count: 65_537)), .invalid)
        let page = String(repeating: "📎", count: 65_536)
        reject(input(page, page, page, page), .limit)
    }

    func testBindingRequiresIndependentPagesRevisionAndSource() throws {
        let cover = "版:4\n金額:120 円"
        let appendix = "Revision:4\nQuantity:1 kg"
        let approved = [1: cover, 2: appendix]
        let context = ProductContext(requestId: "r", scopeRef: "scope", workId: "work", revision: "r7")
        func review(_ document: M.Input, revision: String = "r7", edition: String = "4") throws -> M.ReviewNeeds {
            try M.reviewNeeds(document, context: context, sourceRef: "source", currentRevision: revision,
                              requiredPages: approved, requiredEdition: edition)
        }
        let document = input(cover, appendix)
        XCTAssertThrowsError(try review(input(cover)))
        XCTAssertThrowsError(try review(input(cover, appendix + "\n金額:120 円")))
        XCTAssertThrowsError(try review(document, revision: "r8"))
        var other = document
        other.sourceRef = "other"
        XCTAssertThrowsError(try review(other))
        XCTAssertEqual(try review(document, edition: "5").items.last?.reason, .editionMismatch)
        XCTAssertFalse(try review(document).items.contains { $0.field == "revision" })
        XCTAssertEqual(try M.measures(document), ["amount": "120 JPY", "quantity": "1 kg"])
    }
}
