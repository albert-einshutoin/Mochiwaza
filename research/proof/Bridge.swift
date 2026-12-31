// Research-only composition root. The same ProductWire performs all input/output checks.
enum Alternate: ProductKernel {
    private static let engine = ProcessInfo.processInfo.environment["MOCHI_LAB"] ?? "swift"
    typealias Input = MeetingExtraction.Input
    typealias Output = MeetingExtraction.Output
    static let schema = MeetingExtraction.schema

    static func validateInput(_ input: Input) throws {
        try MeetingExtraction.validateInput(input)
    }

    static func verify(_ output: Output, for input: Input) throws {
        try MeetingExtraction.verify(output, for: input)
    }

    static func evaluate(_ input: Input) throws -> Output {
        if engine == "swift" { return try MeetingExtraction.evaluate(input) }
        try ProductWire.require(engine == "lazy" || engine == "scan")
        let pages = input.pages.sorted { $0.page < $1.page }
        var bytes = [UInt8]()
        var pairs = [UInt32]()
        for page in pages {
            pairs.append(UInt32(page.page))
            pairs.append(UInt32(page.text.utf8.count))
            bytes.append(contentsOf: page.text.utf8)
        }
        let size = UInt32(bytes.count)
        // Give C non-null addresses even for an empty page or an empty selection.
        if bytes.isEmpty { bytes.append(0) }
        if pairs.isEmpty { pairs.append(0) }
        var words = [UInt32](repeating: 0, count: 9)
        let code = extract_rows(bytes, size, pairs, UInt32(pages.count), engine == "scan" ? 1 : 0, &words)
        try ProductWire.require(code == 0)
        var fields = [MeetingExtraction.Field]()
        var gaps = [MeetingExtraction.Gap]()
        let reasons = [1: "missing", 2: "unreadable", 3: "conflict"]
        for (k, key) in ["title", "meetingDate", "revision"].enumerated() {
            let p = Int(words[3*k]), start = Int(words[3*k+1]), end = Int(words[3*k+2])
            if p == 0 {
                guard end == 0, let reason = reasons[start] else { throw ProductFailure.invalid }
                gaps.append(.init(field: key, reason: reason))
            } else {
                guard let page = pages.first(where: { $0.page == p }), start < end,
                      end <= 65536, end - start <= 256 else { throw ProductFailure.invalid }
                let text = page.text.unicodeScalars
                guard let a = text.index(text.startIndex, offsetBy: start, limitedBy: text.endIndex),
                      let b = text.index(a, offsetBy: end-start, limitedBy: text.endIndex) else {
                    throw ProductFailure.invalid
                }
                fields.append(.init(field: key, value: String(text[a..<b]), page: p, start: start, end: end))
            }
        }
        let status = fields.isEmpty ? "abstain" : (gaps.isEmpty ? "complete" : "partial")
        return Output(status: status, sourceRef: input.sourceRef, fields: fields, gaps: gaps)
    }
}
