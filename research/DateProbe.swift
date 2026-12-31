import Foundation

// E8 fixtures all have one required page. Only the harness uses this projection.
@main enum DateProbe {
    static func main() throws {
        let bytes = FileHandle.standardInput.readDataToEndOfFile()
        let rounds = Int(CommandLine.arguments[1])!
        for _ in 0..<rounds {
            let start = DispatchTime.now().uptimeNanoseconds
            let results = try bytes.split(separator: 10).map { request -> [String] in
                switch try Product.reviewMeetingDate(in: Data(request), scope: .single(requiredPages: [1])) {
                case let .candidate(iso, literal, page, scalars):
                    return ["candidate", iso, literal, String(page), String(scalars.lowerBound), String(scalars.upperBound)]
                case .missing: return ["missing"]
                case .unreadable: return ["unreadable"]
                case .conflict: return ["conflict"]
                }
            }
            let data = try JSONEncoder().encode(results)
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            print(elapsed, String(decoding: data, as: UTF8.self))
        }
    }
}
