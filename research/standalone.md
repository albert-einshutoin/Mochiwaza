# E7　単体の受入検査とOSS比較

2026-12-31 JST · [設計](../docs/design.md#reliability) · [判定条件](../docs/roadmap.md#reliability) · [E6 の8資料](extraction-reliability.md#sources) · [再現](#replay)

## 結果の受入れ

- [Swift の交換検査](../Sources/Mochiwaza/MeetingExtraction.swift#L57-L78)は参照ページを全件確認してから、各欄の半開区間を元の Unicode スカラー列から独立に切り出す。値と位置の照合に続き、選択ページ全体から通常の抽出規則で再計算し、順序・理由・状態まで照合する。最初の試作では範囲違いを先に検出すると別ページの範囲外参照が `invalid` に変わった。両方がある場合も従来の `denied` を保つ[反例](../Tests/MochiwazaTests/MeetingExtractionTests.swift)を追加した。
- [Swift 単体の入口](../Sources/Mochiwaza/Product.swift)で、ホストが確認した必要ページ集合と元の要求を照合できる。対象不明、会議混在、空の必要集合、余分・不足・重複、古い応答は成功にしない。ホストが間違って単一会議と決めた場合や、別原本で応答が同じになる場合は見抜けない。応答から認可・版・対象を復元しない。
- [E6 の同じ候補](extraction-reliability.md#comparison)を[実行可能な検査](reliability.py)へ移した。日英各64件で生成時の正解と一致し、対応欄の根拠304件を復元（業務反例8件分を含む）。完全な交換検査は正答128件を受け入れ、不正528件を拒否した。短い確認は不正356件を通した。採点用に3ページ目を一部隠した模擬で正解96・誤り30・判定不能38、支持範囲は96/164〜134/164。本文が揃った場合の128/164を含む。値の欠損と証跡の欠落を区別する。
- [見出し入替](extraction-reliability.md#meaning)の8資料に対して、別会議が混在する両ページを指定しホストから `.mixed` と渡した8回はすべて拒否。正解が既知の今回のページだけを指定し `.single` で渡した8回はすべて抽出検査を通った。このうち6件が正しい日付、2件が `missing`。v1 のラベル範囲は維持した。同一ページの業務反例8件中4件の誤確定は生の v1 では残る。手順の対比較は決定的な回答検査であり、モデルの手順効果・人の確認時間は未測定。

## 同じテキストを実物のOSSに渡す

[比較器](compare.py)で使用したのは次の2製品。テンプレート、正規表現、ページの対応付け、単位変換、候補の集計は今回の比較用。速度や総合的な優位性は判定していない。

- **Google TextFSM 2.1.2**。[公式リポジトリ](https://github.com/google/textfsm)と[PyPIの配布記録](https://pypi.org/project/textfsm/2.1.2/#files)を確認し、公開ハッシュが一致した wheel 内の [parser.py](https://github.com/google/textfsm/blob/c6da293c45d6a172eedc15f868ad6e87c42ba13f/textfsm/parser.py#L897-L990) を読んで実行した。各ページで `Reset`（614行）してから `ParseText` が `splitlines()` で行を分け、`_CheckLine` が一致した規則の値を代入する。テンプレートで各ラベル・値を `Record` し、`_AppendRecord`（646行）が列の配列を作る。この構成では値の文字範囲を返さない。
- **ripgrep 15.1.0**。[JSON プリンタの仕様](https://raw.githubusercontent.com/BurntSushi/ripgrep/15.1.0/crates/printer/src/json.rs)の `absolute_offset` と `submatches` はバイト単位。[実装](https://github.com/BurntSushi/ripgrep/blob/15.1.0/crates/printer/src/json.rs)の JSON 出力を `--no-config -j1 --json` で取得した。LFでページを区切ったバッチの先頭位置を保持し、行の開始バイトにラベル等のバイト数を加え、ページ先頭からの UTF-8 を復号してスカラー位置に直した。区切りは原文の位置に含めない。

対象は E6 の通常128資料×3ページ。日英6ラベル、半角・全角コロン、原文の絵文字・結合文字と改行を共通にし、同じページ文字列を使った。両OSSの出力は生成時に固定した **ページ・項目・値の順序付き候補列** と比較した。Mochiwaza は v1 の確定結果を同じ生成時の正解と比較した。

| 比較対象 | TextFSM | ripgrep | Mochiwaza |
| --- | --- | --- | --- |
| 128資料の重複・無効日を含む候補544行 | 544行一致 | 544行一致 | 候補列は非公開 |
| v1 で確定した284件の値・元ページ | 284件とも候補に存在 | 284件とも候補に存在 | 284件とも一致 |
| その284件のスカラー位置 | 出力なし | 比較器で変換後284件一致 | 284件一致 |
| 別の8資料で3項目すべて正しい値を取得 | 8/8 | 2/8 | 8/8 |

候補544行は件名128、版128、日付288。全544行で値の開始バイトとスカラー位置が異なった。全資料に絵文字を置いた条件である。2つの有効日を含む36資料では両OSSとも両日を抽出した。Mochiwaza は36件を `conflict` として確定しなかった。ほかは判読不能62、日付確定28、欠損2。両OSSの行出力にこちらが追加で分類を与えても、OSS自身の矛盾判定とは評価しない。

改行試験は `Title:Plan`、`Date:2028-02-29`、`Revision:3` を LF、CRLF、CR、VT、FF、NEL、LS、PS の各1種類で連結した。ripgrep の今回の行頭パターンでは LF・CRLF だけで3欄を抽出した。別の前処理・複数行モードでの成績は不明。Docling は文書変換、spaCy はトークン照合という別の比較条件を要し、今回の実行対象に含まない。

**採否**　TextFSM はテンプレートによる候補列、ripgrep は行検索と位置変換の比較に限定する。どちらも現行の根拠・理由・交換検査を一式で置き換える根拠がない。採用を再検討するには全改行、暦、矛盾、範囲、誤確定、予算、通信の条件を満たし、変換を含む応答まで同じ精度・負荷で測る必要がある。

## R7 の計測負担

[bench.py](../bench.py) の `--compare-metrics` は先頭適合例を同じ常駐 CLI に送り、8回の慣らし後に記録なしと記録ありを先行側を交替しながら400組計時する。全808回答の正解照合は時間外。イベントは操作名と単調時計で測った経過ナノ秒だけをメモリ上で JSON 化した。計測対象は要求の書込みから応答の読取りと任意のイベント生成まで。ファイル保存や通信の費用は含まない。

- [応答全体に締切を設けた検査器](../cli_io.py) で記録なしの p50 / p95 は100.375 / 274.333 µs、記録ありは108.791 / 222.958 µs。各400件の昇順200・380番目。イベント400件で22,213バイト、欠落0。共有Macの負荷・周波数は固定していない。中央値と上位分位の方向が異なり、事前の許容負担も未設定のため常設を見送る。監査や原文検査は間引かない。

## 交換CLIの回帰検査

修正前の `verify.py` と `bench.py` は子が `{` だけを書いて停止すると、先頭バイトの待機を通過し、外側の6秒制限で打ち切るまで行末を待ち続けた。さらに標準の JSON 復号では、先に誤った値、最後に正しい値を持つ重複キーが通常の正答と等しくなった。

共通の検査器で書込みから最終 LF まで単調時計で1回5秒、適合例一括は全体30秒、1行は LF を除き1 MiBを上限にし、途中終了・余分な出力・入れ子の重複キーも拒否する。異常時に子を停止して回収する。[回帰検査](../scripts/test_cli.py) は短い試験用期限で少量を継続出力する子、上限ちょうどの2行、上限超過、途中 EOF、余分な行、エスケープ表現を含む同名キーを試す。改行なしの最後の**要求**は標準入力を閉じて応答を待つ。初回の修正でこの EOF が欠けて30秒の締切に達したため、送信完了時に閉じる処理を戻した。

<a id="replay"></a>
## 再現

ローカルの `bash scripts/ci.sh ci` で actionlint、選択器2試験、CLI境界3試験、Swift 11試験、release CLI の適合12件・通信11件、E6 の対比較を確認した。SwiftPM の `--build-system native` には非推奨警告が出る。配布試験では最初にチェックサムの区切り不足を検出し、書式修正後は `shasum -a 256 -c`、展開、版表示、例題を確認した。公開・署名・GitHub 上の実行は対象外。抽出の意味規則は変更せず、Lean は手元に処理系がないため再実行していない。

macOS arm64、Swift 6.4.4、Python 3.13.5、[固定した検査用依存](../requirements-dev.txt)、actionlint 1.7.12。実行は1ジョブ。TextFSM の wheel は [PyPI](https://pypi.org/project/textfsm/#files) の `textfsm-2.1.2-py2.py3-none-any.whl`、SHA-256 は `0039e9a831691d1606270eca25648b9f7f803e65f4efdd7b08e7c5632a940481`。比較器が読込前に確認する。本体・CIの依存に含めない。ripgrep は当該版の実行ファイルを指定する。リポジトリ直下で検査用の Python 環境を有効にし、以下の `WHEEL`、`RG` にローカルの絶対パスを渡す。

```sh
set -eu
: "${WHEEL:?Specify the verified TextFSM wheel}" "${RG:?Specify ripgrep 15.1.0}"
export WHEEL RG
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" bash -eu -o pipefail -c '
  d="$VERIFY_TMP/tmp"
  export HOME="$d/home" XDG_CACHE_HOME="$d/cache" XDG_CONFIG_HOME="$d/config" CLANG_MODULE_CACHE_PATH="$d/clang"
  mkdir -p "$HOME" "$XDG_CACHE_HOME"
  bash scripts/ci.sh ci | tee "$VERIFY_LOGS/ci.log"
  python3 -B -m research.compare "$d/build/release/mochiwaza" "$WHEEL" "$RG" | tee "$VERIFY_LOGS/oss.json"
  python3 -B bench.py "$d/build/release/mochiwaza" --compare-metrics > "$VERIFY_LOGS/metrics.json"
'
```

専用領域を使わない環境では [CI コマンド表](../AGENTS.md)の通常の作業先を使う。今回の検証領域は `/Volumes/Satechi/Codex/Verify/v-da84d44dd2d84fc7`。研究 run-id は `mochiwaza-e7-v-da84d44dd2d84fc7`、保存先は `/Volumes/Satechi/Codex/Research/mochiwaza-e7-v-da84d44dd2d84fc7/results/`。`oss.json` は両OSSの実行結果、`paired.json` はE6と範囲の検査、`metrics.json` は400組の計時、`checks.json` は検査記録と取込対象の照合値。競合の集計は検査器の締切変更前に取得した。以後、同じ CLI の E6 応答の一致を確認した。再実行で既存の結果を上書きしない。

## Suisui に渡す変更

[カーネル](../Sources/Mochiwaza/MeetingExtraction.swift)の SHA-256 は `08c82b88f833b0703f189eb453fc172b2e5a6984e90d705a404508c29e70352c`。取込対象のうち変更はこのファイルだけ。schema.json、cases.json、ProductWire.swift、MeetingExtraction.swift、MeetingExtractionContract.swift の順に各長さ（8バイト、ビッグエンディアン）と内容を連結した SHA-256 は `8de32e94711bebb295b737b167422e42153ca2018c49eba2cefe882f1f6cfe1d`。

ホストは固定値を更新し、単一会議の根拠、対象版・権限、必要ページ集合と入力の一致を独立に確認する。`Product.verifyExtraction` は単体ライブラリの補助で、5ファイルには含まれない。交換時の原文照合、混在時の保留、欠落ページを除いて矛盾を隠さないことをホストで再試験する。単体結果から統合完了を推定しない。
