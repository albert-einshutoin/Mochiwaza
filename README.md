# Mochiwaza

Extract the title, meeting date and document revision from selected Japanese or English text
pages. The Swift library and JSON Lines CLI share the same deterministic v1 rules.

**Agents** · Swift 6 · macOS 14+ · [MIT](LICENSE)

選択済みの日英ページテキストから件名・開催日・資料版を抽出し、原文位置または不足理由を項目ごとに返します。端末内で動作し、単体で利用できます。

[契約](docs/contract.md) · [設計書](docs/design.md) · [ロードマップ](docs/roadmap.md) · [参考資料](docs/references.md)

## 責任範囲

| Agents · `agents/extract_meeting/v1` | 分担 |
| --- | --- |
| やること | 選択済みの日英テキストから会議名、日付、資料の版を原文位置とともに抽出し、欠落や矛盾を示します。 |
| やらないこと | 資料の探索や閲覧許可、PDFの変換、汎用OCR、抽出後の事実確定や通知は行いません。 |

日付の「日」しか読めない場合、年や月を補って会議日を確定しません。必要な原文の選択はホストが担います。

Swift ライブラリには、会議資料と金額・数量を別々に再確認する [SkillCatalog](docs/document-skills.md) もあります。処理先の登録、原文照合、資料間の矛盾、同一版での再利用を扱います。CLI の操作は引き続き会議抽出1件です。

[入出力契約](docs/contract.md) · [設計と連携](docs/design.md) · [開発計画](docs/roadmap.md)

## Install locally

Use a standalone checkout on macOS 14+ with Swift 6 and the macOS SDK. No sibling
checkout, service, credentials or model is required. The version under development
is `0.1.0-dev.1`. The CLI and Swift library share this version. The JSON operation
stays at `agents/extract_meeting/v1`. See [distribution checks](docs/distribution.md).

On a Mac with a managed verification volume follow [AGENTS.md](AGENTS.md) for
development builds. For an ordinary source installation, from this directory run

```sh
swift build -c release --product mochiwaza --jobs 1 --disable-automatic-resolution --build-system native
.build/release/mochiwaza --version
mkdir -p "$HOME/.local/bin"
install -m 755 .build/release/mochiwaza "$HOME/.local/bin/mochiwaza"
```

The last line replaces an existing CLI at that location. Omit it to run in place.

## Run the example

```sh
.build/release/mochiwaza < examples/request.jsonl
```

The CLI reads one UTF-8 JSON object per line and writes one reply per request, in order.
The [example](examples/request.jsonl) is `jp` in the [v1 contract cases](contracts/v1/cases.json).

```json
{"schema":"agents/extract_meeting/v1","requestId":"jp","scopeRef":"scope","workId":"work","revision":"v1","input":{"sourceRef":"pdf1","pageBudget":2,"pages":[{"page":1,"text":"件名:計画\n日付:2026-12-24\n版:3"}]}}
```

Expected reply (key order can vary)

```json
{
  "schema":"agents/extract_meeting/v1","requestId":"jp","scopeRef":"scope","workId":"work","expectedRevision":"v1",
  "output":{
    "status":"complete","sourceRef":"pdf1",
    "fields":[
      {"field":"title","value":"計画","page":1,"start":3,"end":5},
      {"field":"meetingDate","value":"2026-12-24","page":1,"start":9,"end":19},
      {"field":"revision","value":"3","page":1,"start":22,"end":23}
    ],
    "gaps":[]
  }
}
```

## v1 behavior and limits

- Supply an opaque `sourceRef` and 0–64 selected pages. Each page number is unique
  (1–10,000). `pageBudget` (1–64) limits the count, not the highest page number.
  Each page holds at most 65,536 Unicode scalars. Each message is at most 1 MiB
  excluding the final LF, with JSON nesting depth at most 16.
- Use one label per line, followed by `:` or `：`. Labels are case-sensitive.
  `件名` / `Title`, `日付` / `Date` and `版` / `Revision` are supported. Values contain
  1–256 scalars after trimming horizontal whitespace. Dates must be valid `YYYY-MM-DD`
  values. `開催日 2026年12月24日` is ignored. `日付:2026年12月24日` is unreadable.
- `[start,end)` is zero-based within the original page in Unicode scalars.
  Keep combining marks and line endings intact. CRLF occupies two scalars.
  Identical scalar sequences use the first occurrence by page number and line.
  Distinct valid values give `conflict`, even if another occurrence is unreadable.
  Otherwise a bad occurrence gives `unreadable`, and no matching label gives `missing`.
- Each item appears once in `fields` or `gaps`. Three extracted items give `complete`,
  one or two give `partial`, and none give `abstain`. A gap leaves other items intact.
  v1 reports one reason per gap and does not return competing candidates.
- Handle `transportError` (no IDs) or `error` before reading `output`. Duplicate page
  numbers are `invalid`. Exceeding the page count or budget is `limit`. Both checks
  run before extraction or handing any text to an exchange adapter. Invalid selections
  are rejected in full. See the [contract](docs/contract.md) for error details.

The caller selects, authorizes and converts the source. The extractor does no file
retrieval, PDF conversion, OCR, model inference, storage or network I/O. It never executes
document instructions. Even `complete` establishes neither the intended meeting nor receipt
of the document. The host owns approval and external actions.

## Embed in Swift

Add `.package(path: "../Mochiwaza")` to the consuming Swift package dependencies
and `.product(name: "Mochiwaza", package: "Mochiwaza")` to the target dependencies.
Adjust the path to your checkout.

```swift
import Foundation
import Mochiwaza

func respond(to request: Data) -> Data {
    Mochiwaza.Product.respond(request)
}

func preflight(_ request: Data, sourceRef: String, approved: [Int: String]) throws {
    try Mochiwaza.Product.validateSelection(in: request, sourceRef: sourceRef, requiredPages: approved)
}

func check(_ response: Data, originalRequest: Data, requiredPages: Set<Int>) throws {
    // Only after the host has independently confirmed a single meeting and current version.
    try Mochiwaza.Product.verifyExtraction(response, for: originalRequest,
                                          scope: .single(requiredPages: requiredPages))
}
```

Before handing a request to a local adapter, call `preflight` with the current source ID and
all approved page numbers and texts from an independent host snapshot. It compares each
decoded text byte for byte in UTF-8. Stop on error. Use the same immutable request for
dispatch and `check`, with `Set(approved.keys)`. The host verifies the request IDs, revision,
authorization and adapter location. The CLI and `respond` have no independent snapshot.

For a mixed or unresolved selection pass `.mixed` or `.unresolved`. Both throw.
Use the original trusted request and the full required page numbers from the host.
Do not infer them from the reply. Extra, missing or duplicate pages, stale revisions,
invalid ranges and answers inconsistent with any selected page fail the check.
A valid `partial` or `abstain` may pass. Inspect the gaps before using any field.
The helper checks a reply against the supplied request. It cannot detect a wrong
host assertion, prove which text a remote party read, or pick the intended meeting.

The API takes **one** JSON request without a line delimiter. The stable operation ID is
`agents/extract_meeting/v1`. The [v1 schema](contracts/v1/schema.json) defines the wire format.
Check the request, scope and work IDs and the expected revision before using a result.
A decoded but unsupported operation returns the operation ID above with an `unsupported`
error. A transport error has no identifiers. The host owns authorization,
storage and effects. This package uses only Swift and Foundation at runtime.

### Review additional date formats in Swift

When the host has identified one meeting and all required pages, it can also call

```swift
let review = try Mochiwaza.Product.reviewMeetingDate(
    in: originalRequest, scope: .single(requiredPages: requiredPages))
```

Use the same trusted request and page set as for verification. This separate local
check recognizes explicit Japanese calendar dates and English month names, including
the labels `開催日` and `Meeting date`. A `candidate` has an ISO day, the exact
literal (including a written weekday), page and half-open Unicode scalar range.
Treat `missing`, `unreadable` and `conflict` as unresolved. Check discrepancies before
using a date. Never substitute a candidate for a v1 answer or skip reply verification.
The CLI remains ISO-only.

The review also reads a tab-separated header followed by one matching row, for
example `Meeting date\tTime\nWednesday 6 May 2026\t1pm`. The host selects the meeting
and converts the source into text. Keep the exact tabs, empty cells and line breaks.
Multiple consecutive rows, unknown or duplicated headers, unequal column counts,
empty date cells and lines over 16 columns block a candidate. A recognized Japanese
schedule header such as `月\t日\t曜\t日程` also blocks a lone ISO date elsewhere on
the page. A single explicit date column in an unambiguous, known schedule can
establish a conflict. Matching dates still leave the schedule unresolved. The host must hold
mixed or incomplete sources, including unrecognized layouts. The [image replay](research/schedules.md)
is an offline experiment. It never supplies a date to the CLI. See the [rules](docs/design.md#e9),
[history and OCR replay](research/longitudinal.md) and [earlier comparison](research/public-meetings.md).

### Review multiple documents in Swift

```swift
import Mochiwaza

func review() throws -> [SkillCatalog.Comparison] {
    let catalog = SkillCatalog()
    let selected = try ["Amount:12 USD", "Amount:13 USD"].enumerated().map { index, text in
        try SkillCatalog.Selection(workId: "work", scopeRef: "scope", sourceRef: "doc-\(index)",
            revision: "v1", converter: "text/1", pages: [.init(1, text)])
    }
    let reports = try selected.map { try catalog.run(SkillCatalog.Skill.measures.builtin, on: $0) }
    return try SkillCatalog.compare(reports, against: selected)
}
```

The amount conflicts and the quantity is incomplete. Supply only approved pages for one
target and recheck their current revision before comparing or reusing results. The
[review contract](docs/document-skills.md) covers both skills, registration, candidate
verification and position units. A matching result grants no authority to act.

## Development

Use Python 3.13 with the [pinned verification dependencies](requirements-dev.txt)
and actionlint 1.7.12 for local CI. Swift tests and the runtime have no external
dependencies. The [CI command table](AGENTS.md) covers PR selection and tooling.

```sh
python3 -m venv .venv
. .venv/bin/activate
python3 -m pip install --only-binary=:all: -r requirements-dev.txt
bash scripts/ci.sh ci
```

This builds and tests the release CLI, checks the generated types, example, transport,
full-response verification and [paired comparisons](research/extraction-reliability.md)
and smoke-tests an unsigned distribution. [OSS comparison and measurements](research/standalone.md)
run separately on synthetic data.

On toolchains with a working default SwiftPM backend,
you can omit the deprecated `--build-system native` option.
After the source build, `python3 bench.py .build/release/mochiwaza` validates the
first fixture on every reply. Its CSV fields are operation group,
first response and p50/p95/p99 in nanoseconds, requests per second and peak child RSS in bytes on macOS.
After an intentional schema change, run `python3 -B script/products/contracts.py --write`
and review the generated Swift changes alongside the fixtures. Breaking changes require a new version.

When changing the extraction rules, also run the [Lean rule checks](research/proof/Apply.md#rules).
They cover conflict retention, scalar bounds, integer encoding and skipping an exact
repeat of an already validated value. The [page comparison](research/proof/Apply.md#replay)
uses synthetic inputs. These research tools are separate from the Swift runtime.

## Origin

Extracted from the Suisui working tree on 2026-12-29 (base `1f0d6f8c`, including local changes).
This package contains one v1 operation. The design notes and roadmap describe additional goals.
