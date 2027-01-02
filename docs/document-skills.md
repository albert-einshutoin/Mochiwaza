# 選択資料の再確認用 Swift API

[設計](design.md#e14) · [採否と再評価](roadmap.md#e14) · [測定手順](references.md#e14) · [技能定義と適合例](../contracts/review/v1.json) · [公開API例](../README.md#review-multiple-documents-in-swift)

## 技能と処理先

[SkillCatalog](../Sources/Mochiwaza/SkillCatalog.swift) はホストが1件の対象について許可した資料を扱う。実行に必要なのは Swift と Foundation。組込の再確認専用で、CLI の [会議抽出](contract.md) は従来通り1操作。ファイル探索、原本取得、汎用OCR、モデル起動、外部操作、承認、永続化は行わない。

| 技能の契約ID | フィールド順 | 依存する操作 |
| --- | --- | --- |
| `agents/review_meeting/v1` | `title`, `meetingDate`, `revision` | `agents/extract_meeting/v1` |
| `agents/review_measures/v1` | `amount`, `quantity` | なし |

<a id="authorized-discovery"></a>
## 許可された候補の発見と呼出し

ホストが、現在の本人・案件・用途について許可した `Set<SkillCatalog.Provider>` を独立に準備する。`catalog.search(field: "title", permitted: permitted)` は登録済みかつ許可済みの候補のIDと版を返す。選択後に `try catalog.describe(provider, permitted: permitted)` で、その候補の欄と依存のみ読む。検索・定義取得は資料本文を処理先に渡さず、処理先を実行しない。0件なら保留し、未許可の候補や別の検索先に自動変更しない。

```swift
import Foundation
import Mochiwaza

func readApproved(
    catalog: SkillCatalog, provider: SkillCatalog.Provider,
    permitted: Set<SkillCatalog.Provider>, approved: SkillCatalog.Selection,
    current: SkillCatalog.Selection, approvedFields: [String]
) throws -> SkillCatalog.Review {
    guard catalog.search(field: "title", permitted: permitted).contains(provider) else {
        throw CocoaError(.featureUnsupported)
    }
    _ = try catalog.describe(provider, permitted: permitted)
    let grant = SkillCatalog.Grant(provider: provider, selection: approved, fields: approvedFields)
    return try catalog.runAuthorized(provider, on: current, grant: grant, fields: ["title"])
}
```

`approvedFields` はホストが確認した許可であり、`describe` の出力だけから自動的に作らない。現在の技能は全定義欄を返すので、全欄とページ本文を渡す許可がなければ拒否する。ホストは最新の許可で候補集合と `Grant` を毎回作る。別の技能・処理先・版、異なる本文や変換器版、古い結果は照合する。秘密値を処理先IDや許可記録に入れない。

この入口は登録済みのクロージャだけを選ぶが、クロージャの内部動作の隔離を保証しない。ホストが安全性、認証情報、操作許可、実行履歴を管理し、信頼できないコードを登録しない。互換性のため既存の `search(field:)`・`describe`・`run` は残るため、許可境界が必要な統合先はこれらを迂回経路として公開しない。処理先の返答は `runAuthorized` 内で既存の全体・根拠照合を通す。

`Skill.allCases` が定義。内蔵処理先は各技能の `.builtin`、実装版は `Product.version`。別実装はホストが信頼するローカルコードに限り、技能・実装ID・実装版を固定して登録する。`search(field:)` はフィールド名で検索し、技能ID・実装ID・実装版の順に列挙する。自動選択しない。次は適合確認用に内蔵規則を呼び戻す例。

```swift
import Foundation
import Mochiwaza

func inspect(_ approved: SkillCatalog.Selection) throws -> SkillCatalog.Review {
    var catalog = SkillCatalog()
    let provider = SkillCatalog.Provider(skill: .measures, id: "local-check", version: "1")
    try catalog.register(provider, dependencies: []) { request in
        try JSONEncoder().encode(SkillCatalog.reference(request))
    }
    guard catalog.search(field: "amount").contains(provider) else { throw CocoaError(.featureUnsupported) }
    return try catalog.run(provider, on: approved)
}
```

登録上限は内蔵を除く16件。依存する操作版の不一致、予約名 `builtin`、登録の重複、未登録版を拒否。依存宣言は実装ファイルの真正性を証明しない。コードの選別、隔離、取消、時間・費用上限はホストが担う。クロージャは同一プロセスで実行され、無害性を強制するサンドボックスはない。未承認のコード、資料内の命令やモデル出力を処理先として登録しない。

## 交換と根拠の契約

1. ホストが1対象を決め、`Selection(workId:scopeRef:sourceRef:revision:converter:pages:)` に現在の業務・範囲・資料・原本に結び付いた要求版・変換器の版付き識別子と許可済みの全ページを指定する。識別子は空白を除く表示可能ASCII 1〜256バイト。ページは1〜64件、番号1〜10,000で重複不可、各65,536スカラー以下。空ページは認める。ページの順序だけを揃える。
2. 変換器やOCRの候補がある場合は独立に確定した `approved` に対し `catalog.run(provider, on: approved, converted: candidate)` を使う。照合だけなら `try approved.check(candidate)`。範囲・版・ページ集合・復号した本文のUTF-8を比較する。候補自身から正本を作れば保証は失われる。原画像やセルと文字列の対応はホストが検証する。
3. 交換先は `Request` の `provider`（`skill`, `id`, `version`）と `selection`（上記の識別子と `pages` の `page`, `text`）を受け取り、UTF-8 JSON の `Artifact` を1件返す。トップレベルは `provider`, `workId`, `scopeRef`, `sourceRef`, `revision`, `converter`, 昇順のページ番号配列 `pages`, 技能の順序通りの `findings`。各欄は `field`, `state`, 任意の `value`, `evidence`。空値はキーを省略し、null は使わない。要求・応答は各1 MiB以内。未知・重複キー、理由・順序・位置の差、根拠の欠落は拒否する。独立に再計算した結果と照合し、誤応答を内蔵結果で代替しない。
4. 各根拠は `page` と Unicode スカラーの半開区間 `[start,end)`。CRLFの2文字、結合文字と絵文字を保持する。`review.checkEvidence(field:index:page:range:unit:quote:on:)` は現在の資料を再照合し、0起点の根拠番号、位置の単位（`.unicodeScalar`、`.utf8`、`.utf16`）と原文の両方を検査する。同値の別欄を受け入れない。

## 読取りの範囲

- 会議は元の件名・日付・版に[日付の追加確認](design.md#e9)を併用する。通常欄で読めない日付に別表記の候補だけが残れば `hint` とし、正規化したISO日付と原文位置を分ける。書式上の読取りを示す `observed` も意味・受領・支払の確定ではない。
- [金額と数量](../Sources/Mochiwaza/MeetingExtraction.swift) は同じ1対象の明示値に限定。行形式は `金額:1200 円`、`Quantity:1.50 kg` のようにラベル、半角か全角コロン、数、単位の順。数と単位の間は空白を省略できる。表はタブ区切りで `金額/通貨` または `Amount/Currency`、`数量/単位` または `Quantity/Unit` の隣接する対を1組か2組。見出しと行は同じページで連続し、明示した単位を必要とする。根拠は数から単位の終端まで。空欄や列ずれを隣の値で補わない。単一明細の集計、合計額の推定、結合セルの復元は行わない。
- [桁区切りと重複](design.md#e16)では `金額:1,234円` と `Amount:1234.00 JPY` を同額とし、先頭の表記を根拠に残す。整数部にカンマを使うときは先頭1〜3桁、その後は各3桁。`1,23`、`1,,234` や `1.234,56` を補正しない。同じ欄が値なしで再出現した場合や、別列にラベル付きの値が混在した場合は該当欄を保留する。
- データ行の直後にタブがなく数字で始まる行があれば、列が落ちた可能性がある。その行を問題箇所として表の対象欄を保留し、後続行には見出しを引き継がない。空白や符号、小数点、カンマで始まる数も対象。空行を挟んだ段落には適用しない。ページ番号を直後に置いた資料も保留し得る。
- 数はASCII非負整数部1〜18桁、任意の小数点以下1〜6桁。冗長な先頭ゼロは不可。整数部の3桁カンマ、小数末尾のゼロを除いて比較する。通貨は JPY・円・USD・EUR、単位は g・kg・m・cm・個・pcs。円だけ JPY に揃える。通貨、単位、為替、税、倍率の推定や換算はしない。異なる明示単位は値が同じでも不一致。小数点カンマの資料、複数明細、曖昧な列はホストで対象を絞る。
- 欠落は `missing`、読めない記載は `unreadable`、異なる2値は `conflict`。いずれも値を確定しない。矛盾には代表2件、判読不能には問題箇所と、あれば比較用の読めた箇所を残す。知らないラベルや対応外の表を網羅できない。単位のない数値や行から外れた文字を推測して採らない。

## 取込先の内部Swiftから値を読む

[E15](design.md#e15)の取込対象だけを組み込む場合、同じモジュールから `let values = try MeetingExtraction.measures(input)` を呼ぶ。1資料の `[String: String]` に `"amount": "12000 JPY"`、`"quantity": "3 個"` などが入る。両方とも見つからなければ空辞書。矛盾・判読不能が1欄でもあれば `ProductFailure.invalid` を送出する。エラー時に空辞書で続けない。0ページは `denied`。入力の上限・番号は[会議抽出の条件](contract.md#選択範囲と上限)に従い、入力単体の符号化後も1 MiB以内に制限する。

事前にホストが1対象・1資料の権限と現在版を確かめ、独立に選択した必要ページと本文を `try MeetingExtraction.validateSelection(input, sourceRef: sourceRef, requiredPages: requiredPages)` で照合する。印字された版も要件なら `reviewNeeds` に現在の原本版と要求する版を渡し、`revision` の未確認理由が残れば保留する。`measures` 単独では入力外の必要ページや版を知らない。複数資料は資料IDと結果の対応を保つ。値のない欄を別資料から補完しない。[境界試験](../Tests/MochiwazaTests/MeetingMeasuresTests.swift)を参照。

<a id="skill-gate"></a>
## 組込の技能呼出し前に適用条件を確かめる

`MeetingExtraction.ReviewSkill` は `.meeting` と `.measures`。各技能の `fields` は単体の `SkillCatalog.Skill.fields` と共通。`MeetingExtraction.ReviewGrant(providerID: "builtin", providerVersion: "1", fields: skill.fields)` はホストが事前に認可した処理先と欄を表す。版は例であり、実際は使用する固定版を渡す。

`try MeetingExtraction.withApprovedReviewSkill(input, context: requestContext, approvedContext: selectionContext, sourceRef: sourceRef, requiredPages: pages, skill: skill, providerID: providerID, providerVersion: providerVersion, fields: requestedFields, grants: grants) { approvedInput in ... }` のクロージャ内だけでホストが処理先を選び実行する。技能、処理先ID、版、目的の欄、業務・範囲・現在版、ページ集合・本文と入力上限を処理前に照合する。許可外・案件違いは `denied`、版や本文の変更は `stale`、不正な欄や重複は `invalid`。失敗時はクロージャを呼ばない。入力形式の正否や抽出の成功だけでは資料の受領・事実は確定しない。

いずれの技能も全定義欄を返すため、`grants[skill].fields` は全定義欄を許可している必要がある。クロージャに渡すのは選択済みページ全文で、対象外欄をマスクしない。許可と実際の処理先への紐付け、監査と隔離はホスト責務。別経路の呼出しやクロージャ内部で起きる操作はこの関数では検出できない。出力は既存の交換検査・原文照合に必ず通す。[単体試験](../Tests/MochiwazaTests/SkillGateTests.swift)参照。

<a id="artifact-evidence"></a>
## 成果物に添える抽出済みの根拠

`try MeetingExtraction.artifactEvidence(input, context: current, receivedContext: received, sourceRef: sourceRef, requiredPages: pages, requiredEdition: edition, output: output, requiredFields: ["title", "meetingDate"])` は、1資料のv1抽出結果を現在の案件・範囲・版・原文に照合する。受信元の文脈は、本文やモデルが自己申告した値ではなく、ホストが処理先の要求と応答に結び付けて保持したものを渡す。名前だけ同じ別案件をホストが誤って同じ文脈に結び付けた場合、本処理では区別できない。

返る各 `Field` は元の1ページの連続したUnicodeスカラー半開区間と値。必須欄は `title`、`meetingDate`、`revision` のうち1〜3件で重複不可。未読・欠落・矛盾は `unavailable`。要求した版が一致しない場合も返さない。別の案件・範囲は `denied`、版や本文の変更は `stale`。結果全体や位置の改変は拒否する。受信先に渡す前の許可確認、成果物中の文章が引用で十分に支えられるかの意味判定、v1外の金額等の確認は別途必要。

<a id="handoff"></a>
## 未解決項目と確認先を一緒に渡す

[E17](design.md#e17) の内部Swift用。取込先の同じモジュールで、ホストが許可した1対象の資料について呼ぶ。資料の種別は `.report`（報告）、`.quotation`（引用）、`.candidate`（候補）、`.assignment`（担当指定）のいずれか。種別は正本側で判定する。本文の自己申告では指定しない。

```swift
let result = try MeetingExtraction.reviewHandoff(
    input, context: context, sourceRef: currentSourceRef,
    currentRevision: currentRevision, requiredPages: approvedPages,
    requiredEdition: requestedEdition, source: sourceKind, assignment: currentAssignment)
```

- `result.needs` は従来の `reviewNeeds` と同じ業務・範囲・原本版、資料ID、必要ページ番号、未解決欄の理由と位置。`result.source` は入力の種別。`result.evidence` は担当欄のページと0始まりのUnicodeスカラー半開区間。未確認の名前は値として返さない。
- `currentAssignment` は通常 `nil`。担当指定資料でホストが独立に個人と担当の有効性を確認したときだけ、確認時点の `MeetingExtraction.OwnerAssignment(context: savedContext, input: savedInput, personID: verifiedID, evidence: savedRange)` を渡す。`savedRange` は `MeetingExtraction.ReviewEvidence(page: 1, scalars: 7..<13)` 等。例えば先頭行 `Owner: @alice` なら範囲は `@alice`、個人IDは `alice`。名簿、権限、担当変更・取消の照会はホスト側。撤回時は記録を渡さない。現在の本文で以前の記録を作り直すと差替えを検出できない。
- `result.owner` は該当行なし `.missing`、空欄や不正な値 `.unreadable`、有効な異値 `.conflict`、未確認または要求版を満たさない場合 `.unverified`、照合済み `.confirmed(personID)`。最後の状態だけが個人の確認先を持つ。受領、連絡、承認、業務の完結は示さない。担当が分かっても `needs.items` は解消されない。
- 保存結果の再読では、ホストは保存した資料種別を維持し、表示用の担当名や以前の `.confirmed` を現在の担当記録として復元しない。独立に確認済みの記録と現在の原文を改めて渡す。`source` の真正性と担当記録の失効は呼出し側の責務で、文字列の保存・復号だけでは確認済みにならない。[保存・再読の合成試験](../Tests/MochiwazaTests/ReviewHandoffTests.swift)はホストの永続化実装の保証ではない。
- 明示行は `担当` または `Owner`、半角か全角のコロン、任意の半角 `@` と個人ID。IDはASCII英数字で始まり、以後は英数字・ハイフン・下線、全体で1〜64バイト。大文字小文字を区別して照合する。一斉通知に使われ得る `here`、`all`、`everyone`、`channel`、`thread`、`team`、`group`、`room` は大小を問わず不可。未知の役割名、自由文、入れ子の引用や複数対象は自動判別できない。混在を分離できない資料には担当記録を結び付けない。
- 確認済みの記録は依頼の再試行で `requestId` だけが変わっても再照合できる。別種別への持込み、別業務・範囲・資料・ページ、確定候補と違うIDや初出位置は `denied`、原本版や本文の差は `stale`、不正な記録IDは `invalid`。エラー時は古い結果を使わない。[試験](../Tests/MochiwazaTests/ReviewHandoffTests.swift)を参照。

## 比較と再処理

`SkillCatalog.compare(reports, against: current)` は同一処理先・業務・範囲の2〜8資料を照合する。資料IDは一意、各資料の版と本文はその都度独立に再確認する。結果は項目別で、`sources` は比較した全資料のID。各資料の `artifact.findings` から位置を引く。いずれかで矛盾、または根拠付きの異なる値があれば `conflict`。全件で明示値が一致したときだけ `consistent`。欠落、読めない値、候補止まりは `incomplete`。一部読めた値は矛盾の検出だけに使う。別会議・別明細を束ねると正しい解釈にならない。

`catalog.run(provider, on: current, reusing: prior)` は同じ処理先・同じ選択範囲で全欄が `observed` の検査済み結果だけを再利用する。その他はその技能全体を再実行し、他の技能を起動しない。本文や版の変更は拒否するので、ホストが選び直したら古い結果を渡さず新規に実行する。復号した `Artifact` は検査済みの `Review` として再利用できない。`Review` は照合のため原文をメモリに保持する。作業終了・権限失効時にはホストが参照を捨てる。
