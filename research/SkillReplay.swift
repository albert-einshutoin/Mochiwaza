import Foundation
import Mochiwaza

// One process, no network or model. Run from the package root against the release library.
@main enum SkillReplay {
    typealias C = SkillCatalog

    static func document(_ text: String, pages: Int = 1) throws -> C.Selection {
        try C.Selection(workId: "w", scopeRef: "s", sourceRef: "doc", revision: "r1", converter: "text/1",
                        pages: (1...pages).map { .init($0, text) })
    }

    static func legacyDate(_ text: String) throws -> String {
        let request: [String: Any] = [
            "schema": "agents/extract_meeting/v1", "requestId": "r", "scopeRef": "s", "workId": "w", "revision": "r1",
            "input": ["sourceRef": "doc", "pageBudget": 1, "pages": [["page": 1, "text": text]]]
        ]
        let reply = Product.respond(try JSONSerialization.data(withJSONObject: request))
        let object = try JSONSerialization.jsonObject(with: reply) as! [String: Any]
        let result = object["output"] as! [String: Any]
        for field in result["fields"] as! [[String: Any]] where field["field"] as? String == "meetingDate" {
            return field["value"] as! String
        }
        return (result["gaps"] as! [[String: String]]).first { $0["field"] == "meetingDate" }!["reason"]!
    }

    static func accuracy() throws {
        struct Dataset: Decodable { let rows: [[String]] }
        let data = try Data(contentsOf: URL(fileURLWithPath: "research/public-meetings.json"))
        let rows = try JSONDecoder().decode(Dataset.self, from: data).rows
        var original = 0, checked = 0, hints = 0
        for row in rows {
            let text = row[3] + row[4]
            let result = try C().run(C.Skill.meeting.builtin, on: document(text)).artifact.findings[1]
            if try legacyDate(text) == row[5] { original += 1 }
            if (result.value ?? result.state.rawValue) == row[5] { checked += 1 }
            if result.state == .hint { hints += 1 }
            precondition(result.state != .observed)
        }
        print("headings total=\(rows.count) v1=\(original) review=\(checked) hints=\(hints)")
        var total = 0, exact = 0, firstOnly = 0
        for ja in [false, true] {
            let header = ja ? "金額\t通貨\t数量\t単位" : "Amount\tCurrency\tQuantity\tUnit"
            let unit = ja ? "円" : "JPY"
            for n in 1...20 {
                let row = "\(n)\t\(unit)\t1.5\tkg"
                for (tail, state) in [("", "observed"), ("\n\(n).0\tJPY\t1.50\tkg", "observed"),
                                      ("\n\(n+1)\tJPY\t1.5\tkg", "conflict"), ("\n\(n)\t\t1.5\tkg", "unreadable")] {
                    let input = try document(header + "\n" + row + tail)
                    let findings = try C().run(C.Skill.measures.builtin, on: input).artifact.findings
                    let prefix = try C().run(C.Skill.measures.builtin, on: document(header + "\n" + row)).artifact.findings
                    for (index, goal) in [state, "observed"].enumerated() {
                        let expected: String? = index == 1 ? "1.5 kg" : (state == "observed" ? "\(n) JPY" : nil)
                        if findings[index].state.rawValue == goal && findings[index].value == expected { exact += 1 }
                        if prefix[index].state.rawValue == goal && prefix[index].value == expected { firstOnly += 1 }
                        total += 1
                    }
                }
            }
        }
        print("measureFields total=\(total) firstRow=\(firstOnly) review=\(exact)")
    }

    static func time(_ skill: C.Skill, pages: Int) throws {
        let body = "Title:Plan\nDate:2026-12-24\nRevision:2\nAmount:1,200 USD\nQuantity:3 kg\n"
        let doc = try document(body, pages: pages)
        var catalog = C()
        let adapter = C.Provider(skill: skill, id: "loop", version: "1")
        try catalog.register(adapter, dependencies: skill.dependencies) { request in
            try JSONEncoder().encode(C.reference(request))
        }
        let base = try catalog.run(skill.builtin, on: doc)
        let expected = skill == .meeting ? ["Plan", "2026-12-24", "2"] : ["1200 USD", "3 kg"]
        let bytes = try JSONEncoder().encode(base.artifact).count
        let modes = ["local", "loop", "reuse"]
        var readings = [[UInt64]](repeating: [], count: modes.count)
        var cpu = [clock_t](repeating: 0, count: modes.count)
        for i in 0..<210 {
            for j in modes.indices {
                let k = (i+j) % modes.count
                let provider = k == 1 ? adapter : skill.builtin
                let startCPU = clock()
                let start = DispatchTime.now().uptimeNanoseconds
                let run = try catalog.run(provider, on: doc, reusing: k == 2 ? base : nil)
                let ns = DispatchTime.now().uptimeNanoseconds - start
                let ticks = clock() - startCPU
                precondition(run.artifact.findings.compactMap(\.value) == expected && run.reused == (k == 2))
                if i >= 10 {
                    readings[k].append(ns)
                    cpu[k] += ticks
                }
            }
        }
        for k in modes.indices {
            let sorted = readings[k].sorted()
            let us = Double(cpu[k]) * 1e6 / Double(CLOCKS_PER_SEC) / Double(sorted.count)
            print(skill.rawValue, pages, modes[k], sorted.count, sorted[99], sorted[189], Int(us.rounded()), bytes)
        }
    }

    static func main() throws {
        try accuracy()
        print("skill pages mode count medianNS p95NS meanCPUus builtinArtifactBytes")
        for skill in C.Skill.allCases {
            for pages in [1, 10] { try time(skill, pages: pages) }
        }
    }
}
