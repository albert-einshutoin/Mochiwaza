import Foundation

/// Local, explicitly pinned review skills. Only the host may select documents or register code.
public struct SkillCatalog: Sendable {
    public enum Skill: String, Codable, CaseIterable, Sendable {
        case meeting = "agents/review_meeting/v1"
        case measures = "agents/review_measures/v1"

        public var fields: [String] {
            switch self {
            case .meeting: MeetingExtraction.ReviewSkill.meeting.fields
            case .measures: MeetingExtraction.ReviewSkill.measures.fields
            }
        }

        public var dependencies: [String] {
            switch self {
            case .meeting: [MeetingExtraction.schema]
            case .measures: []
            }
        }

        public var builtin: Provider { Provider(skill: self, id: "builtin", version: Product.version) }
    }

    public struct Provider: Hashable, Codable, Sendable {
        public let skill: Skill
        public let id, version: String

        public init(skill: Skill, id: String, version: String) {
            self.skill = skill
            self.id = id
            self.version = version
        }

        fileprivate func validate() throws {
            try ProductWire.require(ProductWire.identifier(id) && ProductWire.identifier(version))
        }
    }

    public struct Page: Encodable, Sendable {
        public let page: Int
        public let text: String
        public init(_ page: Int, _ text: String) { self.page = page; self.text = text }
    }

    /// A single, independently selected source. converter must identify the exact conversion revision.
    public struct Selection: Encodable, Sendable {
        public let workId, scopeRef, sourceRef, revision, converter: String
        public let pages: [Page]

        public init(workId: String, scopeRef: String, sourceRef: String, revision: String,
                    converter: String, pages: [Page]) throws {
            try ProductWire.require([workId, scopeRef, sourceRef, revision, converter].allSatisfy(ProductWire.identifier))
            try ProductWire.bound(pages.count <= 64)
            guard !pages.isEmpty else { throw ProductFailure.denied }
            self.workId = workId
            self.scopeRef = scopeRef
            self.sourceRef = sourceRef
            self.revision = revision
            self.converter = converter
            self.pages = pages.sorted { $0.page < $1.page }
            try MeetingExtraction.validateInput(input)
            _ = try ProductWire.encode(self)
        }

        fileprivate var input: MeetingExtraction.Input {
            .init(sourceRef: sourceRef, pageBudget: pages.count, pages: pages.map { .init(page: $0.page, text: $0.text) })
        }

        fileprivate var originals: [Int: String] {
            Dictionary(uniqueKeysWithValues: pages.map { ($0.page, $0.text) })
        }

        public func check(_ converted: Selection) throws {
            guard workId == converted.workId, scopeRef == converted.scopeRef,
                  sourceRef == converted.sourceRef else { throw ProductFailure.denied }
            guard revision == converted.revision, converter == converted.converter else { throw ProductFailure.stale }
            try MeetingExtraction.validateSelection(converted.input, sourceRef: sourceRef, requiredPages: originals)
        }
    }

    public struct Request: Encodable, Sendable {
        public let provider: Provider
        public let selection: Selection
    }

    public struct Span: Codable, Sendable, Equatable {
        public let page, start, end: Int
    }

    public struct Finding: Codable, Sendable {
        public enum State: String, Codable, Sendable { case observed, hint, missing, unreadable, conflict }
        public let field: String
        public let state: State
        public let value: String?
        public let evidence: [Span]
        // Only the local reader can supply a withheld observation, solely to detect disagreement.
        var withheld: String? = nil
        private enum CodingKeys: CodingKey { case field, state, value, evidence }
    }

    public struct Artifact: Codable, Sendable {
        public let provider: Provider
        public let workId, scopeRef, sourceRef, revision, converter: String
        public let pages: [Int]
        public let findings: [Finding]
    }

    /// Only a successful run can construct this in-memory receipt. Never deserialize it as trusted.
    public struct Review: Sendable {
        public let artifact: Artifact
        public let reused: Bool
        fileprivate let selection: Selection

        public enum Unit: Sendable { case unicodeScalar, utf8, utf16 }

        /// Match an adapter's quoted range to the exact verified occurrence, not a repeated substring.
        public func checkEvidence(field: String, index: Int, page: Int, range: Range<Int>, unit: Unit,
                                  quote: String, on current: Selection) throws {
            try current.check(selection)
            guard let finding = artifact.findings.first(where: { $0.field == field }),
                  finding.evidence.indices.contains(index) else { throw ProductFailure.invalid }
            let ref = finding.evidence[index]
            guard ref.page == page, let text = current.pages.first(where: { $0.page == page })?.text
            else { throw ProductFailure.denied }
            let scalars = text.unicodeScalars
            let start = scalars.index(scalars.startIndex, offsetBy: ref.start)
            let end = scalars.index(start, offsetBy: ref.end - ref.start)
            func offset(_ i: String.Index) -> Int {
                switch unit {
                case .unicodeScalar: scalars.distance(from: scalars.startIndex, to: i)
                case .utf8: text.utf8.distance(from: text.startIndex, to: i)
                case .utf16: i.utf16Offset(in: text)
                }
            }
            try ProductWire.require(range == offset(start)..<offset(end) &&
                                    scalars[start..<end].elementsEqual(quote.unicodeScalars))
        }
    }

    public typealias Candidate = @Sendable (Request) throws -> Data
    private var adapters = [Provider: Candidate]()

    public init() {}

    public mutating func register(_ provider: Provider, dependencies: [String],
                                  candidate: @escaping Candidate) throws {
        try provider.validate()
        guard dependencies == provider.skill.dependencies else { throw ProductFailure.unsupported }
        try ProductWire.require(provider.id != "builtin" && adapters[provider] == nil)
        try ProductWire.bound(adapters.count < 16)
        adapters[provider] = candidate
    }

    public func search(field: String) -> [Provider] {
        (Skill.allCases.map(\.builtin) + adapters.keys)
            .filter { $0.skill.fields.contains(field) }
            .sorted { ($0.skill.rawValue, $0.id, $0.version) < ($1.skill.rawValue, $1.id, $1.version) }
    }

    /// The host provides the exact visible providers from its current authorization.
    public func search(field: String, permitted: Set<Provider>) -> [Provider] {
        search(field: field).filter { permitted.contains($0) }
    }

    /// Host-created authorization for one provider and one exact source snapshot.
    public struct Grant: Sendable {
        public let provider: Provider
        public let selection: Selection
        public let fields: [String]

        public init(provider: Provider, selection: Selection, fields: [String]) {
            self.provider = provider
            self.selection = selection
            self.fields = fields
        }
    }

    public struct Descriptor: Sendable {
        public let provider: Provider
        public let fields: [String]
        public let dependencies: [String]
    }

    /// Read only the chosen registered definition. This does not call a provider.
    public func describe(_ provider: Provider) throws -> Descriptor {
        try provider.validate()
        guard provider == provider.skill.builtin || adapters[provider] != nil else { throw ProductFailure.unsupported }
        return Descriptor(provider: provider, fields: provider.skill.fields, dependencies: provider.skill.dependencies)
    }

    public func describe(_ provider: Provider, permitted: Set<Provider>) throws -> Descriptor {
        guard permitted.contains(provider) else { throw ProductFailure.denied }
        return try describe(provider)
    }

    /// Bind the host grant to the selected registered implementation before dispatch.
    public func runAuthorized(_ provider: Provider, on current: Selection, grant: Grant,
                              fields: [String], converted: Selection? = nil,
                              reusing previous: Review? = nil) throws -> Review {
        try grant.selection.check(current)
        let selected: MeetingExtraction.ReviewSkill = provider.skill == .meeting ? .meeting : .measures
        let granted: MeetingExtraction.ReviewSkill = grant.provider.skill == .meeting ? .meeting : .measures
        let context = ProductContext(requestId: "review", scopeRef: current.scopeRef,
                                     workId: current.workId, revision: current.revision)
        let expected = ProductContext(requestId: "review", scopeRef: grant.selection.scopeRef,
                                      workId: grant.selection.workId, revision: grant.selection.revision)
        let authorization = MeetingExtraction.ReviewGrant(providerID: grant.provider.id,
            providerVersion: grant.provider.version, fields: grant.fields)
        return try MeetingExtraction.withApprovedReviewSkill(current.input, context: context, approvedContext: expected,
            sourceRef: grant.selection.sourceRef, requiredPages: grant.selection.originals, skill: selected,
            providerID: provider.id, providerVersion: provider.version, fields: fields,
            grants: [granted: authorization]) { _ in
                try run(provider, on: current, converted: converted, reusing: previous)
            }
    }

    public static func reference(_ request: Request) throws -> Artifact {
        let document = request.selection
        let findings: [Finding]
        switch request.provider.skill {
        case .meeting: findings = try meeting(document)
        case .measures:
            findings = try MeetingExtraction.measureReadings(document.input).map { field, reading in
                let state = try findingState(reading.reason)
                return Finding(field: field, state: state, value: reading.value,
                               evidence: spans(reading.evidence), withheld: reading.withheld)
            }
        }
        return Artifact(provider: request.provider, workId: document.workId, scopeRef: document.scopeRef,
                        sourceRef: document.sourceRef, revision: document.revision, converter: document.converter,
                        pages: document.pages.map(\.page), findings: findings)
    }

    /// Use the exact approved selection again at each call, including reuse.
    public func run(_ provider: Provider, on approved: Selection, converted: Selection? = nil,
                    reusing previous: Review? = nil) throws -> Review {
        try provider.validate()
        let candidate = adapters[provider]
        guard provider == provider.skill.builtin || candidate != nil else { throw ProductFailure.unsupported }
        if let converted { try approved.check(converted) }
        let request = Request(provider: provider, selection: approved)
        _ = try ProductWire.encode(request)
        if let previous {
            guard previous.artifact.provider == provider else { throw ProductFailure.stale }
            try approved.check(previous.selection)
            if previous.artifact.findings.allSatisfy({ $0.state == .observed }) {
                return Review(artifact: previous.artifact, reused: true, selection: approved)
            }
        }
        let expected = try Self.reference(request)
        if let candidate {
            let received = try ProductWire.decode(Artifact.self, from: candidate(request))
            // Compare every field and range. Swift String equality folds canonical equivalents.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try ProductWire.require(encoder.encode(received) == encoder.encode(expected))
        }
        return Review(artifact: expected, reused: false, selection: approved)
    }

    public struct Comparison: Sendable {
        public enum State: Sendable { case consistent, incomplete, conflict }
        public let field: String
        public let state: State
        public let sources: [String]
    }

    /// The host must establish that these documents concern one target. Never fill one from another.
    public static func compare(_ reviews: [Review], against current: [Selection]) throws -> [Comparison] {
        try ProductWire.bound(reviews.count <= 8 && current.count <= 8)
        guard let first = reviews.first, reviews.count >= 2, current.count == reviews.count,
              Set(current.map(\.sourceRef)).count == current.count else { throw ProductFailure.invalid }
        let ordered = reviews.sorted { $0.artifact.sourceRef < $1.artifact.sourceRef }
        for (review, approved) in zip(ordered, current.sorted(by: { $0.sourceRef < $1.sourceRef })) {
            guard review.artifact.provider == first.artifact.provider,
                  approved.scopeRef == first.selection.scopeRef, approved.workId == first.selection.workId
            else { throw ProductFailure.denied }
            try approved.check(review.selection)
        }
        return first.artifact.provider.skill.fields.enumerated().map { index, field in
            let entries = ordered.map { $0.artifact.findings[index] }
            let values = Set(entries.compactMap { ($0.value ?? $0.withheld).map { Data($0.utf8) } })
            let state: Comparison.State
            if values.count > 1 || entries.contains(where: { $0.state == .conflict }) { state = .conflict }
            else if entries.allSatisfy({ $0.state == .observed }) { state = .consistent }
            else { state = .incomplete }
            return Comparison(field: field, state: state, sources: ordered.map { $0.artifact.sourceRef })
        }
    }

    private static func findingState(_ reason: MeetingExtraction.ReviewItem.Reason?) throws -> Finding.State {
        guard let reason else { return .observed }
        guard let state = Finding.State(rawValue: reason.rawValue) else { throw ProductFailure.invalid }
        return state
    }

    private static func spans(_ evidence: [MeetingExtraction.ReviewEvidence]) -> [Span] {
        evidence.map { Span(page: $0.page, start: $0.scalars.lowerBound, end: $0.scalars.upperBound) }
    }

    private static func meeting(_ document: Selection) throws -> [Finding] {
        let input = document.input
        let context = ProductContext(requestId: "review", scopeRef: document.scopeRef,
                                     workId: document.workId, revision: document.revision)
        let review = try MeetingExtraction.reviewDetails(input, context: context, sourceRef: document.sourceRef,
            currentRevision: document.revision, requiredPages: document.originals)
        return try Skill.meeting.fields.map { field in
            if let item = review.needs.items.first(where: { $0.field == field }) {
                if field == "meetingDate", item.reason != .conflict,
                   case let .candidate(iso, _, page, range) = review.date.decision {
                    return Finding(field: field, state: .hint, value: iso,
                                   evidence: [.init(page: page, start: range.lowerBound, end: range.upperBound)])
                }
                let reason = try findingState(item.reason)
                var evidence = spans(item.evidence)
                var withheld: String?
                if reason == .unreadable {
                    if field == "meetingDate", case let .candidate(iso, _, page, range) = review.date.first {
                        withheld = iso
                        evidence.append(.init(page: page, start: range.lowerBound, end: range.upperBound))
                    } else if let observed = review.first[field] {
                        withheld = observed.value
                        evidence.append(.init(page: observed.page, start: observed.start, end: observed.end))
                    }
                }
                return Finding(field: field, state: reason, value: nil, evidence: evidence, withheld: withheld)
            }
            guard let value = review.first[field] else { throw ProductFailure.invalid }
            return Finding(field: field, state: .observed, value: value.value,
                           evidence: [.init(page: value.page, start: value.start, end: value.end)])
        }
    }
}
