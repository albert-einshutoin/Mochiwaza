import Foundation

// Compile alongside the unmodified Swift sources. Only the local evaluate step is timed.
@main
struct Measure {
    @inline(never)
    static func sample(_ input: MeetingExtraction.Input) throws -> MeetingExtraction.Output {
        try MeetingExtraction.evaluate(input)
    }

    static func main() throws {
        let rounds = Int(CommandLine.arguments[1])!
        while let line = readLine() {
            let input = try JSONDecoder().decode(MeetingExtraction.Input.self, from: Data(line.utf8))
            try MeetingExtraction.validateInput(input)
            let expected = try sample(input)
            for _ in 0..<rounds {
                let start = DispatchTime.now().uptimeNanoseconds
                let result = try sample(input)
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                precondition(result == expected)
                print(elapsed)
            }
            print(String(decoding: try ProductWire.encode(expected), as: UTF8.self))
        }
    }
}
