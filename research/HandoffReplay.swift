import Foundation

// No scheduler or inbox. Count a repeat question only under the simulated rule
// "ask for the owner again when the date is missing and no owner is verified".
@main enum HandoffReplay {
    typealias M = MeetingExtraction

    static func main() throws {
        var replies = 0, reused = 0, invalidated = 0, misapplied = 0
        var workHits = 0, workErrors = 0
        var durations = [UInt64]()
        for label in ["担当：", "Owner: "] {
            for id in ["a", "member-2", "pm_3", "A04"] {
                let context = ProductContext(requestId: "q1", scopeRef: "s", workId: id, revision: "r1")
                let text = label + "@" + id + "\nTitle: Plan\nRevision: 2"
                let input = M.Input(sourceRef: "d", pageBudget: 1, pages: [.init(page: 1, text: text)])
                let start = label.unicodeScalars.count
                let binding = M.OwnerAssignment(context: context, input: input, personID: id,
                    evidence: .init(page: 1, scalars: start..<(start + 1 + id.utf8.count)))

                func read(_ request: String, _ record: M.OwnerAssignment?, body: String, work: String,
                          revision: String = "r1", edition: String = "2") throws -> Bool {
                    let ctx = ProductContext(requestId: request, scopeRef: "s", workId: work, revision: revision)
                    let doc = M.Input(sourceRef: "d", pageBudget: 1, pages: [.init(page: 1, text: body)])
                    let result = try M.reviewHandoff(doc, context: ctx, sourceRef: "d", currentRevision: revision,
                        requiredPages: [1: body], requiredEdition: edition, source: .assignment, assignment: record)
                    precondition(result.needs.items.first?.field == "meetingDate")
                    if case .confirmed(let person) = result.owner {
                        precondition(person == id)
                        return true
                    }
                    return false
                }

                let initial = try read("q1", binding, body: text, work: id)
                precondition(initial)
                let byWork = [context.workId: binding.personID]
                for request in ["q2", "q3"] {
                    replies += 1
                    if byWork[id] != nil { workHits += 1 }
                    if try read(request, binding, body: text, work: id) { reused += 1 }
                }
                for variation in ["revoked", "revision", "body", "edition", "work"] {
                    invalidated += 1
                    let work = variation == "work" ? "other" : id
                    if byWork[work] != nil { workErrors += 1 }
                    do {
                        if try read("q4", variation == "revoked" ? nil : binding,
                                    body: variation == "body" ? text + "\nNote: changed" : text, work: work,
                                    revision: variation == "revision" ? "r2" : "r1",
                                    edition: variation == "edition" ? "3" : "2") { misapplied += 1 }
                    } catch ProductFailure.stale {
                        precondition(variation == "body" || variation == "revision")
                    } catch ProductFailure.denied {
                        precondition(variation == "work")
                    }
                }

                // Measure local elapsed time separately from unavailable human time.
                for _ in 0..<50 {
                    let t = DispatchTime.now().uptimeNanoseconds
                    let accepted = try read("timed", binding, body: text, work: id)
                    durations.append(DispatchTime.now().uptimeNanoseconds - t)
                    precondition(accepted)
                }
            }
        }
        durations.sort()
        print("mode eligible reask reused invalidated misapplied")
        print("always-ask", replies, replies, 0, invalidated, 0)
        print("work-only", replies, replies - workHits, workHits, invalidated, workErrors)
        print("handoff", replies, replies - reused, reused, invalidated, misapplied)
        let median = durations[durations.count / 2 - 1], p95 = durations[durations.count * 95 / 100 - 1]
        print("reads=\(durations.count) p50ns=\(median) p95ns=\(p95) humanTime=NA")
        precondition(reused == replies && misapplied == 0)
    }
}
