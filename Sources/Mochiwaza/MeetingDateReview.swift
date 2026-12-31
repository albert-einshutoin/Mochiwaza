import Foundation

extension Product {
    /// A local review hint, never a replacement for a v1 field or a verified reply.
    public enum MeetingDateReview: Equatable, Sendable {
        case candidate(iso: String, literal: String, page: Int, scalars: Range<Int>)
        case missing, unreadable, conflict
    }

    /// Recheck all required pages, including labels outside the v1 vocabulary.
    public static func reviewMeetingDate(in originalRequest: Data, scope: MeetingScope) throws
        -> MeetingDateReview {
        let (input, context) = try scopedRequest(originalRequest, scope: scope)
        try context.validate()
        guard case let .single(requiredPages) = scope else { throw ProductFailure.denied }
        switch try MeetingExtraction.reviewMeetingDate(input, requiredPages: requiredPages) {
        case let .candidate(iso, literal, page, scalars):
            return .candidate(iso: iso, literal: literal, page: page, scalars: scalars)
        case .missing: return .missing
        case .unreadable: return .unreadable
        case .conflict: return .conflict
        }
    }
}
