import Foundation
import XCTest
import Mochiwaza

final class ContractTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func testScopeMustComeFromIndependentHostSelection() throws {
        func request(_ pages: [(Int, String)], revision: String = "v1") throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "schema": "agents/extract_meeting/v1", "requestId": "r", "scopeRef": "s",
                "workId": "w", "revision": revision, "input": [
                    "sourceRef": "pdf", "pageBudget": 2,
                    "pages": pages.map { ["page": $0.0, "text": $0.1] as [String: Any] }
                ]
            ] as [String: Any])
        }
        let a = (4, "前回\n件名:計画\n版:3\n日付:2028-02-29")
        let b = (9, "今回\n件名:計画\n版:3\n開催日:2028-03-01")
        let mixed = try request([a, b])
        let reply = Product.respond(mixed)
        XCTAssertTrue(String(decoding: reply, as: UTF8.self).contains("\"complete\""))
        for scope in [Product.MeetingScope.mixed, .unresolved, .single(requiredPages: [9])] {
            XCTAssertThrowsError(try Product.verifyExtraction(reply, for: mixed, scope: scope))
        }
        let current = try request([b])
        let partial = Product.respond(current)
        XCTAssertNoThrow(try Product.verifyExtraction(partial, for: current, scope: .single(requiredPages: [9])))
        let approved = [b.0: b.1]
        XCTAssertNoThrow(try Product.validateSelection(in: current, sourceRef: "pdf", requiredPages: approved))
        let pasted = try request([(b.0, b.1 + "\n日付:2028-02-29")])
        // A response can match its request even when the caller copied in another stage's date.
        XCTAssertNoThrow(try Product.verifyExtraction(Product.respond(pasted), for: pasted,
                                                      scope: .single(requiredPages: [9])))
        XCTAssertThrowsError(try Product.validateSelection(in: pasted, sourceRef: "pdf", requiredPages: approved))
        var escalated = try XCTUnwrap(JSONSerialization.jsonObject(with: current) as? [String: Any])
        escalated["allowed_tools"] = ["Write"]
        let untrusted = try JSONSerialization.data(withJSONObject: escalated)
        XCTAssertThrowsError(try Product.validateSelection(in: untrusted, sourceRef: "pdf", requiredPages: approved))
        XCTAssertThrowsError(try Product.verifyExtraction(reply, for: current, scope: .single(requiredPages: [9])))
        XCTAssertThrowsError(try Product.verifyExtraction(partial, for: request([b], revision: "v2"),
                                                          scope: .single(requiredPages: [9])))
        let empty = try request([])
        XCTAssertThrowsError(try Product.verifyExtraction(Product.respond(empty), for: empty,
                                                          scope: .single(requiredPages: [])))
        let sameMeeting = (9, "日付:2028-03-01")
        let whole = try request([sameMeeting, a])
        let first = try request([a])
        let both = Product.MeetingScope.single(requiredPages: [4, 9])
        XCTAssertNoThrow(try Product.verifyExtraction(Product.respond(whole), for: whole, scope: both))
        XCTAssertThrowsError(try Product.verifyExtraction(Product.respond(first), for: first, scope: both))
        XCTAssertThrowsError(try Product.verifyExtraction(Product.respond(first), for: whole, scope: both))
        let duplicate = try request([a, a])
        XCTAssertThrowsError(try Product.verifyExtraction(Product.respond(first), for: duplicate, scope: both))
    }

    func testPublicAPI() throws {
        let data = try Data(contentsOf: root.appendingPathComponent("contracts/v1/cases.json"))
        let cases = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for (index, sample) in cases.enumerated() {
            let name = try XCTUnwrap(sample["name"] as? String)
            let ids: [String: Any] = [
                "schema": "agents/extract_meeting/v1", "requestId": name, "scopeRef": "scope", "workId": "work"
            ]
            var request = ids
            request["revision"] = "v1"
            request["input"] = try XCTUnwrap(sample["input"])
            if index == 0 {
                let example = try Data(contentsOf: root.appendingPathComponent("examples/request.jsonl"))
                XCTAssertEqual(try JSONSerialization.jsonObject(with: example) as? NSDictionary,
                               request as NSDictionary)
            }
            var expected = ids
            expected["expectedRevision"] = "v1"
            if let code = sample["error"] as? String {
                expected["error"] = ["code": code, "reason": code]
            } else {
                expected["output"] = try XCTUnwrap(sample["output"])
            }
            let reply = Product.respond(try JSONSerialization.data(withJSONObject: request))
            XCTAssertEqual(try JSONSerialization.jsonObject(with: reply) as? NSDictionary,
                           expected as NSDictionary, name)
        }
    }
}
