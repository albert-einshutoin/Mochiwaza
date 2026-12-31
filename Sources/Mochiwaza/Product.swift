import Foundation

public enum Product {
    public static let version = "0.1.0-dev.1"
    public static let maxBytes = ProductWire.maxBytes

    /// Supplied by the host from its own current source and version, never from the reply.
    public enum MeetingScope: Sendable {
        case single(requiredPages: Set<Int>)
        case mixed
        case unresolved
    }

    static func scopedRequest(_ originalRequest: Data, scope: MeetingScope) throws
        -> (MeetingExtraction.Input, ProductContext) {
        guard case let .single(required) = scope, !required.isEmpty else { throw ProductFailure.denied }
        let request = try ProductWire.decode(ProductWire.Request<MeetingExtraction.Input>.self,
                                             from: originalRequest)
        guard request.schema == MeetingExtraction.schema else { throw ProductFailure.unsupported }
        guard request.input.pages.count == required.count,
              request.input.pages.allSatisfy({ required.contains($0.page) })
        else { throw ProductFailure.denied }
        let context = ProductContext(requestId: request.requestId, scopeRef: request.scopeRef,
                                     workId: request.workId, revision: request.revision)
        return (request.input, context)
    }

    /// Before dispatch, compare the proposed pages to the host's own approved snapshot.
    /// The host still owns authorization, request identity, revision and adapter locality.
    public static func validateSelection(in originalRequest: Data, sourceRef: String,
                                         requiredPages: [Int: String]) throws {
        try ProductWire.bound(requiredPages.count <= 64)
        let (input, context) = try scopedRequest(originalRequest, scope: .single(requiredPages: Set(requiredPages.keys)))
        try context.validate()
        try MeetingExtraction.validateSelection(input, sourceRef: sourceRef, requiredPages: requiredPages)
    }

    /// Checks a successful v1 extraction (including gaps) against the host's original
    /// request. A successful check does not establish document receipt or authorize use.
    public static func verifyExtraction(_ response: Data, for originalRequest: Data,
                                        scope: MeetingScope) throws {
        let (input, context) = try scopedRequest(originalRequest, scope: scope)
        // ProductPort checks duplicate numbers, the envelope, and the complete extraction.
        let port = ProductPort<MeetingExtraction>(location: .local) { _ in response }
        _ = try port.call(input, context: context)
    }

    public static func respond(_ request: Data) -> Data {
        do {
            return try ProductWire.respond(MeetingExtraction.self, to: request)
        } catch ProductFailure.limit {
            return Data(#"{"transportError":"limit"}"#.utf8)
        } catch {
            return Data(#"{"transportError":"invalid"}"#.utf8)
        }
    }
}
