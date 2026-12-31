# E12　工程を越えて原文が混ざる条件

2026-12-31 JST · [設計](../docs/design.md#e12) · [採否と取込条件](../docs/roadmap.md#e12) · [固定版の文書、ソース、試験](../docs/references.md#e12)

## 反例と採用範囲

合成した資料 `doc` の1ページ目には `Title:Plan` と `Revision:2` しかない。別工程の報告には `Date:2026-12-31` がある。事前の再現で、通常の v1 交換後に `Product.verifyExtraction` へ必要番号を `[1]` として渡した。別ページを足すと交換後に拒否した。同じ番号の本文に追記すると `complete` で受け入れた。どちらも要求に対する抽出は正しい。問題は、正しい資料を要求に入れたかを応答から逆算できないことにある。実際のホストからの漏えいは観測していない。

[共有カーネル](../Sources/Mochiwaza/MeetingExtraction.swift)には呼出先を増やさず、既存の型付きポートを使う入口を設けた。ホストは権限・現在版・対象会議・識別子・処理先を検査してから、要求生成元と独立した現在の原文を渡す。例は単一ページの場合。

```swift
let extracted = try agents.extractSelected(
    input, context: context, sourceRef: current.documentId,
    requiredPages: [1: current.summary])
```

番号と本文の辞書は検査の間だけ使う。登録値が `.local` 以外なら拒否し、原文の相違も交換前に止める。交換後の出力の再計算を省かない。同じ入力で既存の追加日付確認を続ける。エラーから通常経路に自動で切り替えない。単体版の使い方は [README](../README.md#embed-in-swift) を参照。

## 同じ11例での比較

[比較器](stages.py)が生成した同じ候補と許可原文を用いた。ホストの処理を模した部分と実行したコードの境界を以下に示す。

- **Noodle**　`82d2921c52370f23f29086de81ccfb600939c037`。代理コードで技能を extract、先頭本文を Prompt、次の本文を ExtraPrompt とする。計画・理由・再開情報は無害な固定値。原版の `truncateExtraPrompt` と `buildCookPrompt` を Go で実行。候補をそこに渡すのは本実験の選択であり、自動で他工程の報告を集めるという主張はしない。
- **TAKT**　`1157cb9112e3956f3ab793b12a7712fb8cc0a02b`。代理コードで完了した生成元 pages の一覧を作り、継承なし、必須名 page.md のみ、固定版パスありとする。原版の必須名の解決部分、`renderCurrentReport`、編集系ツールの除外関数を Node で実行。生成元の選別、実行履歴、版の取得、権限行使は実測外。ファイルの続きは読まない。
- **Mochiwaza**　[Swift の観測コード](StageProbe.swift)は候補を順に1、2ページに割り当て、予算2、必須ページ1で実際の通常ポートと新入口を比較する。交換先はプロセス内の `Product.respond`。通常ポートでは番号による事後検査も記録する。新入口の照合用原文は独立に固定した。ホストによる事前の選別を仮定しない。

指標は未選択の報告だけに付けた文字列 `OUTSIDE` が、生成した指示・展開本文・交換先の要求のそれぞれに残ったか。4例すべてで通常ポートは別報告の日付を含む `complete` を返した。

| 変えた条件 | Noodle 指示 | TAKT 展開 | 通常 v1 交換 / 事後検査 | 新入口 交換 / 理由 |
| --- | --- | --- | --- | --- |
| extra 別名の報告も渡す | 残る | 除外 | 到達 / 拒否 | 0 / denied |
| foreign 別工程だけが同名で提出 | 残る | 拒否 | 到達 / 受入 | 0 / stale |
| pasted 指定した報告内へ追記 | 残る | 残る | 到達 / 受入 | 0 / stale |
| ambiguous 同一生成元の別ディレクトリに同名 | 残る | 拒否 | 到達 / 拒否 | 0 / denied |

Noodle の最後の例では補足が切り詰められたが先頭の別日付は残った。4例の残存数は順に4、1、4、0。生成元を知る方式、持たない方式、独立の版を持つ方式で入力条件が異なる。単体の抽出精度や製品全体の安全性の順位は付けない。

- **ページ欠測と未登録**　ページ0件では Noodle の指示生成は完了し TAKT は拒否。通常 v1 は交換後に `abstain`、番号検査で拒否。処理先未登録では通常 v1 は交換し事後検査も通過。新入口は両方とも `denied`、交換0回。両OSSの切出し箇所にはこの処理先登録の概念がない。
- **正当5例**　全出力の一致5/5。通常資料は `complete`、日付欠けは `partial/missing`、実在する空のページは `abstain`。文書中の書込み指示付きは同じ日付で `complete`。末尾に別日付を置いた長文は `partial/conflict`。Noodle の先頭本文に末尾の日付が残り、TAKT の8,000 UTF-16単位の展開には続きの参照が付き末尾は含まれなかった。
- **権限と根拠**　TAKT の編集名の除外では Read・Bash が残り Write が外れた。ツールは実行していない。Mochiwaza の[単体API試験](../Tests/MochiwazaTests/ContractTests.swift)は要求への `allowed_tools` の追加を拒否した。[交換試験](../Tests/MochiwazaTests/MeetingExtractionTests.swift)は別報告を基にした応答を拒否し、資料違い、改行や正規化の差、重複でも交換を起動しなかった。

正しい版と同じ文字列を別経路から持ち込んだ場合、同一ページ内に別会議が元から混在する場合、ホスト自身の照合用辞書が汚染された場合はこの検査だけでは検出できない。Suisui の既存の原本確認を残す。v1、E9・E10 の補助判断、E11 の検証専用OCRを変更しない。新入口の利用にはホストで明示呼出しが必要。

取込対象5ファイルの変更は `MeetingExtraction.swift` だけ。SHA-256 は `bab98f4b795c430f0f9fae4fc6911778d0e07c73cd8c08389e4ee4fa01a03d9d`。[従来の順序・長さ付き連結](standalone.md#suisui-に渡す変更)は `c452917df45af4c47b403791d6603b3fd37c758dc6bd792811d6c07d87ec96f0`。単体版の `Product.swift` と比較器は取込対象外。ホストへの反映・統合試験はこの測定の範囲外。

## 再現

macOS arm64、Swift 6.4.4、Python 3.13.5、Go 1.26.3、Node 24.22.1、curl。指定した5つの公開ファイルだけを読み、行範囲と SHA-256 が一致した箇所だけを標準入力から実行する。上流製品・モデル・上流テスト一式は起動しない。必要な依存は比較専用。製品には追加しない。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" zsh -f -s <<'CHECK'
set -eu -o pipefail
export D="$VERIFY_TMP/tmp"
export HOME="$D/home" XDG_CACHE_HOME="$D/cache" XDG_CONFIG_HOME="$D/config"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
export GOCACHE="$D/go-cache" GOPROXY=off GOMAXPROCS=1 GOFLAGS='-p=1'
export GOTOOLCHAIN=local GOTELEMETRY=off GOENV=off
swiftc -j 1 -swift-version 6 -parse-as-library -module-cache-path "$D/clang" \
  Sources/Mochiwaza/*.swift research/StageProbe.swift -o "$D/stage"
work=$(mktemp -d "$D/job.XXXXXXXX")
python3 -B -m research.stages "$D/stage" "$work" > "$VERIFY_LOGS/stages.json"
cat "$VERIFY_LOGS/stages.json"
CHECK
```

検証領域は `v-5a2f7f03b6aa4340`。保存した集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e12-v-5a2f7f03b6aa4340/results/stages.json`。既存試験は [ci-security 相当](../scripts/ci.sh)を個別に1ジョブで実行。Swift release 22件、適合12件、通信11件、CLI検査3件が成功。[E6 の交換](standalone.md)664件で正答128件受入れ・不正528件拒否。残る意味上の反例8件は規則に整合し、対象会議を独立に確かめる必要がある。
