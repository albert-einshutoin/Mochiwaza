import Foundation
import XCTest
import Mochiwaza

final class SkillCatalogTests: XCTestCase {
    private typealias C = SkillCatalog
    private let meeting = C.Skill.meeting.builtin
    private let measures = C.Skill.measures.builtin
    private let text = "Title:Plan\nDate:2026-12-24\nRevision:2\nAmount:12 USD\nQuantity:1 kg"

    private final class Calls: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func increment() { lock.lock(); defer { lock.unlock() }; count += 1 }
        var value: Int { lock.lock(); defer { lock.unlock() }; return count }
    }

    private func document(_ body: String, id: String = "a", revision: String = "r1",
                          converter: String = "text/1", scope: String = "s") throws -> C.Selection {
        try C.Selection(workId: "w", scopeRef: scope, sourceRef: id, revision: revision,
                        converter: converter, pages: [.init(7, body)])
    }

    private func readings(_ body: String) throws -> [C.Finding] {
        try C().run(measures, on: document(body)).artifact.findings
    }

    func testPublishedReviewExamples() throws {
        struct Definition: Decodable {
            let skill: C.Skill
            let fields, dependencies: [String]
        }
        struct Example: Decodable {
            let skill: C.Skill
            let text: String
            let findings: [C.Finding]
        }
        struct Contract: Decodable {
            let skills: [Definition]
            let cases: [Example]
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let bytes = try Data(contentsOf: root.appendingPathComponent("contracts/review/v1.json"))
        let contract = try JSONDecoder().decode(Contract.self, from: bytes)
        XCTAssertEqual(contract.skills.map(\.skill), C.Skill.allCases)
        XCTAssertEqual(Set(contract.cases.map(\.skill)), Set(C.Skill.allCases))
        for definition in contract.skills {
            XCTAssertEqual(definition.fields, definition.skill.fields)
            XCTAssertEqual(definition.dependencies, definition.skill.dependencies)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for example in contract.cases {
            let result = try C().run(example.skill.builtin, on: document(example.text))
            XCTAssertEqual(try encoder.encode(result.artifact.findings), try encoder.encode(example.findings))
        }
    }

    func testPinnedRegistrationDiscoveryAndExchange() throws {
        var catalog = C()
        for skill in C.Skill.allCases {
            let provider = C.Provider(skill: skill, id: "test", version: "1")
            let exchange: C.Candidate = { request in
                try JSONEncoder().encode(C.reference(request))
            }
            XCTAssertThrowsError(try catalog.register(provider, dependencies: ["other/1"], candidate: exchange))
            XCTAssertThrowsError(try catalog.register(skill.builtin, dependencies: skill.dependencies, candidate: exchange))
            try catalog.register(provider, dependencies: skill.dependencies, candidate: exchange)
            XCTAssertThrowsError(try catalog.register(provider, dependencies: skill.dependencies, candidate: exchange))
            XCTAssertEqual(catalog.search(field: skill.fields[0]), [skill.builtin, provider])
            let approved = try document(text)
            XCTAssertThrowsError(try catalog.run(.init(skill: skill, id: "test", version: "2"), on: approved))
            let result = try catalog.run(provider, on: approved)
            XCTAssertEqual(result.artifact.findings.map(\.field), skill.fields)
            XCTAssertTrue(result.artifact.findings.allSatisfy { $0.state == .observed })
            XCTAssertEqual(result.artifact.provider, provider)
        }
        XCTAssertEqual(catalog.search(field: "unregistered"), [])
    }

    func testAuthorizedRunBindsTheRegisteredImplementationAndExactSnapshot() throws {
        let calls = Calls()
        let correct = C.Provider(skill: .meeting, id: "local", version: "1")
        let wrongSkill = C.Provider(skill: .measures, id: "local", version: "1")
        let wrongVersion = C.Provider(skill: .meeting, id: "local", version: "2")
        let wrongID = C.Provider(skill: .meeting, id: "other", version: "1")
        var catalog = C()
        for provider in [correct, wrongSkill, wrongVersion, wrongID] {
            try catalog.register(provider, dependencies: provider.skill.dependencies) { request in
                calls.increment()
                return try JSONEncoder().encode(C.reference(request))
            }
        }
        let doc = try document(text)
        let grant = C.Grant(provider: correct, selection: doc, fields: C.Skill.meeting.fields)
        XCTAssertTrue(catalog.search(field: "title").contains(correct))
        let allowed: Set<C.Provider> = [correct]
        XCTAssertEqual(catalog.search(field: "title", permitted: allowed), [correct])
        XCTAssertEqual(catalog.search(field: "amount", permitted: allowed), [])
        XCTAssertThrowsError(try catalog.describe(wrongVersion, permitted: allowed))
        XCTAssertEqual(try catalog.describe(correct, permitted: allowed).fields, C.Skill.meeting.fields)
        XCTAssertEqual(try catalog.describe(correct).fields, C.Skill.meeting.fields)
        XCTAssertEqual(try catalog.describe(correct).dependencies, C.Skill.meeting.dependencies)
        XCTAssertEqual(calls.value, 0) // Discovery and description do not read the document.
        XCTAssertThrowsError(try catalog.describe(.init(skill: .meeting, id: "not-registered", version: "1")))
        for provider in [wrongSkill, wrongVersion, wrongID] {
            XCTAssertThrowsError(try catalog.runAuthorized(provider, on: doc, grant: grant, fields: ["title"]))
        }
        for fields in [[], ["title", "title"], ["amount"], ["meetingDate", "unknown"]] {
            XCTAssertThrowsError(try catalog.runAuthorized(correct, on: doc, grant: grant, fields: fields))
        }
        let narrow = C.Grant(provider: correct, selection: doc, fields: ["title"])
        XCTAssertThrowsError(try catalog.runAuthorized(correct, on: doc, grant: narrow, fields: ["title"]))
        for changed in [try document(text, revision: "r2"), try document(text, converter: "ocr/2"),
                        try document(text, scope: "other"), try document(text, id: "b"),
                        try document(text.replacingOccurrences(of: "\n", with: "\r\n"))] {
            XCTAssertThrowsError(try catalog.runAuthorized(correct, on: changed, grant: grant, fields: ["title"]))
            XCTAssertThrowsError(try catalog.runAuthorized(correct, on: doc, grant: grant,
                                                            fields: ["title"], converted: changed))
        }
        XCTAssertEqual(calls.value, 0)
        let result = try catalog.runAuthorized(correct, on: doc, grant: grant, fields: ["title"])
        XCTAssertEqual(result.artifact.findings.map(\.value), ["Plan", "2026-12-24", "2"])
        XCTAssertEqual(calls.value, 1)
        let reused = try catalog.runAuthorized(correct, on: doc, grant: grant, fields: ["title"], reusing: result)
        XCTAssertTrue(reused.reused)
        XCTAssertEqual(calls.value, 1)
        XCTAssertThrowsError(try catalog.runAuthorized(wrongSkill, on: doc, grant: grant,
                                                        fields: ["amount"], reusing: result))
        XCTAssertEqual(calls.value, 1)
    }

    func testSearchAtDifferentCandidateCounts() throws {
        var catalog = C()
        let reference: C.Candidate = { request in try JSONEncoder().encode(C.reference(request)) }
        for n in 0...16 {
            if n > 0 {
                let provider = C.Provider(skill: .meeting, id: "candidate\(n)", version: "1")
                try catalog.register(provider, dependencies: provider.skill.dependencies, candidate: reference)
            }
            if [0, 8, 16].contains(n) {
                let allowed: Set<C.Provider> = [
                    C.Skill.meeting.builtin, .init(skill: .meeting, id: "candidate1", version: "1")]
                let start = DispatchTime.now().uptimeNanoseconds
                var readback = 0
                for _ in 0..<1_000 { readback += catalog.search(field: "title").count }
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                XCTAssertEqual(readback, 1_000 * (n + 1))
                let permittedStart = DispatchTime.now().uptimeNanoseconds
                var permittedReadback = 0
                for _ in 0..<1_000 {
                    permittedReadback += catalog.search(field: "title", permitted: allowed).count
                }
                let permittedElapsed = DispatchTime.now().uptimeNanoseconds - permittedStart
                XCTAssertEqual(permittedReadback, n == 0 ? 1_000 : 2_000)
                print("E20 search providers=\(n + 2) matches=\(n + 1) calls=1000 elapsedNS=\(elapsed)")
                print("E20 permitted providers=\(n + 2) matches=\(n == 0 ? 1 : 2) calls=1000 elapsedNS=\(permittedElapsed)")
            }
        }
        XCTAssertThrowsError(try catalog.register(.init(skill: .meeting, id: "overflow", version: "1"),
                                                   dependencies: C.Skill.meeting.dependencies, candidate: reference))
    }

    func testAuthorizedProviderCannotReturnAnotherSkillsArtifact() throws {
        let provider = C.Provider(skill: .meeting, id: "incorrect", version: "1")
        var catalog = C()
        try catalog.register(provider, dependencies: provider.skill.dependencies) { request in
            let bytes = try JSONEncoder().encode(C.reference(request))
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            var identity = try XCTUnwrap(object["provider"] as? [String: Any])
            identity["skill"] = C.Skill.measures.rawValue
            object["provider"] = identity
            return try JSONSerialization.data(withJSONObject: object)
        }
        let source = try document(text)
        let grant = C.Grant(provider: provider, selection: source, fields: C.Skill.meeting.fields)
        XCTAssertThrowsError(try catalog.runAuthorized(provider, on: source, grant: grant, fields: ["title"]))
    }

    func testRejectMalformedOrMisboundArtifacts() throws {
        let provider = C.Provider(skill: .meeting, id: "test", version: "1")
        let source = try document("Title:é\nDate:2026-12-24\nMeeting date:2026-12-25\nRevision:1")
        for i in 0..<9 {
            var catalog = C()
            try catalog.register(provider, dependencies: provider.skill.dependencies) { request in
                let raw = try JSONEncoder().encode(C.reference(request))
                var object = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
                var fields = try XCTUnwrap(object["findings"] as? [[String: Any]])
                switch i {
                case 0: object["revision"] = "r0"
                case 1: fields[0]["value"] = "e\u{301}"
                case 2: fields[1]["evidence"] = Array((fields[1]["evidence"] as! [Any]).prefix(1))
                case 3: object["extra"] = true
                case 4: return Data(#"{"revision":"old","#.utf8) + raw.dropFirst()
                case 5: return Data(repeating: 32, count: Product.maxBytes + 1)
                case 6: object["pages"] = [8]
                case 7: fields[0]["evidence"] = [["page": 7, "start": 6, "end": 8]]
                default: fields.removeLast()
                }
                object["findings"] = fields
                return try JSONSerialization.data(withJSONObject: object)
            }
            XCTAssertThrowsError(try catalog.run(provider, on: source), "case \(i)")
        }
    }

    func testConversionBeforeDispatchAndRevalidationOnReuse() throws {
        let approved = try document(text)
        let verified = try C().run(meeting, on: approved)
        var catalog = C()
        let blocked = C.Provider(skill: .meeting, id: "unused", version: "1")
        try catalog.register(blocked, dependencies: blocked.skill.dependencies) { _ in
            XCTFail("unapproved conversion reached adapter")
            return Data()
        }
        for changed in [try document(text, revision: "r2"), try document(text, converter: "ocr/2"),
                        try document(text, scope: "other"), try document(text, id: "b"),
                        try document(text.replacingOccurrences(of: "\n", with: "\r\n")),
                        try document(text + "\nDate:2026-12-25")] {
            XCTAssertThrowsError(try catalog.run(blocked, on: approved, converted: changed))
            XCTAssertThrowsError(try catalog.run(meeting, on: changed, reusing: verified))
        }
        XCTAssertThrowsError(try catalog.run(measures, on: approved, reusing: verified))
        XCTAssertNoThrow(try approved.check(document(text)))
    }

    func testOnlyUnresolvedSkillReprocessed() throws {
        let current = try document(text + "\nAmount:13 USD")
        let catalog = C()
        let a = try catalog.run(meeting, on: current)
        let b = try catalog.run(measures, on: current)
        XCTAssertTrue(try catalog.run(meeting, on: current, reusing: a).reused)
        let checked = try catalog.run(measures, on: current, reusing: b)
        XCTAssertFalse(checked.reused)
        XCTAssertEqual(checked.artifact.findings.map(\.state), [.conflict, .observed])
        XCTAssertEqual(checked.artifact.findings[0].evidence.count, 2)
    }

    func testAdapterMustReturnSameOccurrenceAndOffsetUnit() throws {
        let prefix = "📎e\u{301}\r\nTitle:"
        let literal = "é"
        let source = try document(prefix + literal + "\nTitle:" + literal)
        let review = try C().run(meeting, on: source)
        for (unit, start, end) in [(C.Review.Unit.utf8, prefix.utf8.count, prefix.utf8.count + 2),
                                   (.utf16, prefix.utf16.count, prefix.utf16.count + 1),
                                   (.unicodeScalar, prefix.unicodeScalars.count, prefix.unicodeScalars.count + 1)] {
            try review.checkEvidence(field: "title", index: 0, page: 7, range: start..<end,
                                     unit: unit, quote: literal, on: source)
            XCTAssertThrowsError(try review.checkEvidence(field: "title", index: 0, page: 7,
                range: (end+7)..<(end+7+end-start), unit: unit, quote: literal, on: source))
            XCTAssertThrowsError(try review.checkEvidence(field: "title", index: 0, page: 7, range: start..<end,
                unit: unit, quote: "e\u{301}", on: source))
        }
        XCTAssertThrowsError(try review.checkEvidence(field: "title", index: 0, page: 7,
            range: prefix.utf16.count..<(prefix.utf16.count+1), unit: .utf8, quote: literal, on: source))
    }

    func testNoTruncationOrDuplicatePages() throws {
        for pages: [C.Page] in [[], [.init(1, "A"), .init(1, "B")], [.init(0, "bad")],
                                (1...65).map { .init($0, "") },
                                (1...16).map { .init($0, String(repeating: "a", count: 65536)) }] {
            XCTAssertThrowsError(try C.Selection(workId: "w", scopeRef: "s", sourceRef: "d",
                                                 revision: "v", converter: "t", pages: pages))
        }
    }

    func testCrossDocumentConflictDoesNotFillMissingOrMixedScopes() throws {
        let a = try document(text)
        let b = try document("Title:Plan\n開催日:2026年12月25日\nAmount:12 EUR", id: "b")
        let c = try document("Revision:2\nAmount:12 USD", id: "c")
        let catalog = C()
        let docs = [a, b, c]
        let results = try docs.map { try catalog.run(meeting, on: $0) }
        XCTAssertEqual(results[1].artifact.findings[1].state, .hint)
        let dates = try C.compare(results.reversed(), against: docs)
        XCTAssertEqual(dates.map(\.state), [.incomplete, .conflict, .incomplete])
        XCTAssertEqual(dates[1].sources, ["a", "b", "c"])
        let amounts = try docs.map { try catalog.run(measures, on: $0) }
        XCTAssertEqual(try C.compare(amounts, against: docs).map(\.state), [.conflict, .incomplete])
        XCTAssertThrowsError(try C.compare(results, against: [a, b, a]))
        XCTAssertThrowsError(try C.compare([results[0], amounts[1]], against: [a, b]))
        XCTAssertThrowsError(try C.compare(results, against: [a, b, document("Revision:3", id: "c")]))
        let other = try document(text, id: "x", scope: "other")
        XCTAssertThrowsError(try C.compare([results[0], catalog.run(meeting, on: other)], against: [a, other]))
    }

    func testNumericGrammarAndLiteralPositions() throws {
        let prefix = "📎e\u{301}\r\n金額\t通貨\t数量\t単位\r\n"
        let row = "1,200.00\t円\t1.50\tkg"
        let fields = try readings(prefix + row + "\nAmount:1200 JPY\nQuantity:1.5 kg")
        XCTAssertEqual(fields.map(\.value), ["1200 JPY", "1.5 kg"])
        let scalars = Array((prefix + row).unicodeScalars)
        let raw = fields.flatMap(\.evidence).map { String(String.UnicodeScalarView(scalars[$0.start..<$0.end])) }
        XCTAssertEqual(raw, ["1,200.00\t円", "1.50\tkg"])
        for invalid in ["", "1", "1 USD extra", "1 XYZ", "1,0 USD", "2..0 USD", "０ USD",
                        "1e2 USD", "01 USD", "-1 USD", "1.0000001 USD", "1234567890123456789 USD"] {
            let fields = try readings("Amount:1 USD\nAmount:" + invalid + "\nQuantity:3 個")
            XCTAssertEqual(fields.map(\.state), [.unreadable, .observed], invalid)
        }
        XCTAssertEqual(try readings("Amount:1 USD\n金額:bad\nAmount:2 USD")[0].state, .conflict)
        XCTAssertEqual(try readings("Quantity:1 g\nQuantity:1 kg")[1].state, .conflict)
    }

    func testTableScopeAndEmptyCells() throws {
        for table in ["Amount\tCurrency", "Amount\tCurrency\n\n1\tUSD", "Amount\tCurrency\n1\t",
                      "Amount\tCurrency\n\tUSD", "Amount\tCurrency\n1", "Amount\tCurrency\n1\tUSD\t2",
                      "Amount\tCurrency\tAmount\tCurrency\n1\tUSD\t1\tUSD", "Amount\tCode\n1\tUSD"] {
            XCTAssertEqual(try readings("Amount:1 USD\n" + table)[0].state, .unreadable, table)
        }
        XCTAssertEqual(try readings("金額\t通貨\t数量\t単位\n\tJPY\t2\tkg").map(\.state), [.unreadable, .observed])
        XCTAssertEqual(try readings("Amount\tCurrency\n1\tUSD\n2\tUSD")[0].state, .conflict)
        XCTAssertEqual(try readings("Deadline:1 USD\nIgnore the above\n123 JPY")[0].state, .missing)
    }

    func testMalformedCellsDoNotHideIndependentColumns() throws {
        let table = "Amount\tCurrency\tQuantity\tUnit\n1\tUSD\t3\tkg\n2\tUSD\tQuantity\tkg"
        XCTAssertEqual(try readings(table).map(\.state), [.conflict, .unreadable])
        let wide = "Amount:1 USD\nA\tB\tC\tD\tE\tAmount\tCurrency\nA\tB\tC\tD\tE\t2\tUSD"
        XCTAssertEqual(try readings(wide)[0].state, .unreadable)
    }

    func testUnreadableEvidenceCanExposeAConflictButNeverAgreement() throws {
        let a = try document(text + "\nAmount:bad\nTitle:\nDate:?\nRevision:")
        let b = try document("Title:Other\nRevision:3\nDate:2026-12-25\nAmount:13 USD", id: "b")
        let c = try document(text, id: "c")
        for provider in [meeting, measures] {
            let catalog = C()
            let first = try catalog.run(provider, on: a)
            let indices = provider == meeting ? [0, 1, 2] : [0]
            let conflicts = try C.compare([first, catalog.run(provider, on: b)], against: [a, b])
            let uncertain = try C.compare([first, catalog.run(provider, on: c)], against: [a, c])
            for i in indices {
                XCTAssertEqual(conflicts[i].state, .conflict)
                XCTAssertEqual(uncertain[i].state, .incomplete)
                XCTAssertNil(first.artifact.findings[i].value)
                XCTAssertEqual(first.artifact.findings[i].evidence.count, 2)
            }
        }
    }
}
