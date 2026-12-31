import Foundation
@main enum Probe {
    static func main() throws {
        while let line = readLine() {
            let pair = line.split(separator: "\t")
            precondition(pair.count == 2 || pair.count == 3)
            let req = try ProductWire.decode(ProductWire.Request<MeetingExtraction.Input>.self,
                                             from: Data(pair[0].utf8))
            let ctx = ProductContext(requestId: req.requestId, scopeRef: req.scopeRef,
                                     workId: req.workId, revision: req.revision)
            let reply = Data(pair[1].utf8)
            let port = ProductPort<MeetingExtraction>(location: .local) { _ in reply }
            do {
                if pair.count == 2 {
                    _ = try port.call(req.input, context: ctx)
                } else {
                    let scope: Product.MeetingScope = pair[2] == "mixed" ? .mixed :
                        .single(requiredPages: [Int(pair[2])!])
                    try Product.verifyExtraction(reply, for: Data(pair[0].utf8), scope: scope)
                }
                print("ok")
            } catch let e as ProductFailure { print(e.rawValue) }
        }
    }
}
