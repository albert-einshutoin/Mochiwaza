import Foundation

@main
struct Density {
    struct Case: Decodable {
        let input: MeetingExtraction.Input
        let output: MeetingExtraction.Output
        let dates: [String]
        let accepted: Int
    }

    @inline(never)
    static func pack(_ input: MeetingExtraction.Input) -> ([UInt8], [UInt32]) {
        var bytes = [UInt8]()
        var pairs = [UInt32]()
        for page in input.pages.sorted(by: { $0.page < $1.page }) {
            pairs.append(UInt32(page.page))
            pairs.append(UInt32(page.text.utf8.count))
            bytes.append(contentsOf: page.text.utf8)
        }
        return (bytes, pairs)
    }

    @inline(never)
    static func calendar(_ dates: [String]) -> Int {
        var accepted = 0
        for date in dates where ProductWire.utc(date + "T00:00:00Z") { accepted += 1 }
        return accepted
    }

    @inline(never)
    static func rows(_ bytes: [UInt8], _ pairs: [UInt32], _ count: UInt32) -> [UInt32] {
        var out = [UInt32](repeating: 0, count: 9)
        let rc = extract_rows(bytes, UInt32(bytes.count), pairs, count, 0, &out)
        precondition(rc == 0)
        return out
    }

    @inline(never)
    static func sample<T>(_ action: () throws -> T, check: (T) -> Bool) rethrows -> UInt64 {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = try action()
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        precondition(check(result))
        return elapsed
    }

    static func main() throws {
        while let line = readLine() {
            let c = try JSONDecoder().decode(Case.self, from: Data(line.utf8))
            try MeetingExtraction.validateInput(c.input)
            let (bytes, pairs) = pack(c.input)
            let n = UInt32(c.input.pages.count)
            let reference = rows(bytes, pairs, n)
            let actions: [() throws -> UInt64] = [
                { sample({ pack(c.input) }, check: { $0 == (bytes,pairs) }) },
                { sample({ calendar(c.dates) }, check: { $0 == c.accepted }) },
                { sample({ rows(bytes,pairs,n) }, check: { $0 == reference }) },
                { try sample({ try MeetingExtraction.evaluate(c.input) }, check: { $0 == c.output }) },
                {
                    // Amortize the timer. This includes allocating result words and handling missing fields.
                    let start = DispatchTime.now().uptimeNanoseconds
                    var sum: UInt32 = 0
                    for i in 0..<256 { sum += rows([], [], 0)[3*(i%3)+1] }
                    let elapsed = DispatchTime.now().uptimeNanoseconds - start
                    precondition(sum == 256)
                    return elapsed / 256
                }
            ]
            var readings = [[UInt64]](repeating: [], count: actions.count)
            for r in 0..<35 {
                for j in actions.indices {
                    let k = (j+r) % actions.count
                    let elapsed = try actions[k]()
                    if r >= 5 { readings[k].append(elapsed) }
                }
            }
            print(String(decoding: try JSONEncoder().encode(readings), as: UTF8.self))
        }
    }
}
