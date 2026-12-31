import Foundation

/// Observe the in-process exchange itself, even when the caller rejects the result.
@main enum StageProbe {
    struct Case: Decodable {
        let name, original: String
        let texts: [String]
        let local: Bool
    }

    static func main() throws {
        let cases = try JSONDecoder().decode([Case].self, from: FileHandle.standardInput.readDataToEndOfFile())
        let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "v")
        for row in cases {
            let pages = row.texts.enumerated().map { MeetingExtraction.Page(page: $0.offset + 1, text: $0.element) }
            let input = MeetingExtraction.Input(sourceRef: "doc", pageBudget: 2, pages: pages)
            var baseline: MeetingExtraction.Output?
            for mode in ["v1", "selected"] {
                let port = ProductPort<MeetingExtraction>(location: row.local ? .local : .unspecified) { data in
                    print(row.name, mode, "exchange", data.range(of: Data("OUTSIDE".utf8)) == nil ? "plain" : "extra")
                    let reply = Product.respond(data)
                    if mode == "v1" {
                        do {
                            try Product.verifyExtraction(reply, for: data, scope: .single(requiredPages: [1]))
                            print(row.name, mode, "post", "ok")
                        } catch let failure as ProductFailure {
                            print(row.name, mode, "post", failure.rawValue)
                        }
                    }
                    return reply
                }
                do {
                    let result = try mode == "v1" ? port.call(input, context: context) :
                        port.extractSelected(input, context: context, sourceRef: "doc", requiredPages: [1: row.original])
                    if mode == "v1" { baseline = result }
                    else { precondition(result == baseline) }
                    let date = result.fields.first { $0.field == "meetingDate" }?.value ??
                        result.gaps.first { $0.field == "meetingDate" }!.reason
                    print(row.name, mode, result.status, date)
                } catch let failure as ProductFailure {
                    print(row.name, mode, "error", failure.rawValue)
                }
            }
        }
    }
}
