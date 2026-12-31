# E5　Swift の重複判定とページ単位の検査

[設計判断](../../docs/design.md#担当と連携) · [採否と再開条件](../../docs/roadmap.md#language-gates) · [前回の比較](README.md) · [再現](#replay)

2026-12-30 JST、`suisui-apply-20261230-1707`。Swift と Foundation の構成を維持した。変更点は [MeetingExtraction.swift](../../Sources/Mochiwaza/MeetingExtraction.swift) 内の候補比較だけ。空白を除いた原文スカラー列が最初の有効値と一致すれば、同じ長さ・暦日を再検査しない。以前の判読不能、最初の根拠位置、他の項目を残す。異なる値は検査し、有効な2種類目があれば矛盾とする。正規化、最後の値での上書き、無効値の再利用、要求をまたぐ保存は行わない。

<a id="rules"></a>
## 規則を変えるときの検査

[Swift テスト](../../Tests/MochiwazaTests/MeetingExtractionTests.swift)に加え、Lean 4.37.1 が PATH にある環境で [verify_rules.py](verify_rules.py) に空の作業ディレクトリを渡す。Lake・外部パッケージは不要。下記はこの Mac のリポジトリ直下からの例。検証領域は終了時まで保持する。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" zsh -f -c '
  set -eu -o pipefail
  export HOME="$VERIFY_TMP/tmp/home" XDG_CACHE_HOME="$VERIFY_TMP/tmp/cache"
  mkdir -p "$HOME" "$XDG_CACHE_HOME"
  python3 -B research/proof/verify_rules.py "$(mktemp -d "$VERIFY_TMP/tmp/job.XXXXXXXX")" | tee "$VERIFY_LOGS/rules.log"
'
```

- [Conflict.lean](Conflict.lean) の3定理、[Packed.lean](Packed.lean) の3定理に [Repeat.lean](Repeat.lean) の `repeatValid` を加えた。最初の有効値を保持する状態から、同じ有効値を1回読んでから任意の後続列を処理した結果は、その1回を省いた結果と等しい。既に判読不能なときも同じ。`persistent` と `repeatValid` の検査結果は公理依存なし。他の5定理の依存は[前回の表](README.md#proof)と同じ。
- 検査器は両モデルと追加定理を順にコンパイルし、7件の `#print axioms`、未証明項・自作公理の不使用、許可した標準公理の範囲を確認する。矛盾の後に判読不能が来ると矛盾を失う変更をメモリ上で加え、2つの型不一致を伴って棄却されることも要求する。Lean 不在や無関係なコンパイル失敗を成功扱いしない。
- 値 ID は項目内の原文スカラー列に対して一意という前提。Swift の文字処理、暦、入力権限、コンパイラやバイナリと証明の同値性は未証明。Swift 試験は3項目それぞれで「対象外・無効・有効A・有効B」の3行全64列を別の集合判定と照合する。ほかに12種の暦・書式、混在改行、絵文字・結合列、100回重複の後の無効値・矛盾と交換応答を検査した。新しい試験は変更前にも通った。既存挙動を固定するための回帰試験である。

## 同じ量の原文で日付の密度を変える

[apply.py](apply.py) は E4 の284件、上記の192列、下記6件の合成入力を使用。各バイナリは変更前後の Swift release、E4 の試作内 Swift、Rust 遅延分割と1回走査。482応答が全条件で一致した。適合例12件と通信11件は release と試作3条件で別途確認した。

- 各10ページの先頭に絵文字、結合文字、件名と版を置いた。各ページの32行は `Note:2028-02-29` とし、先頭からラベルだけ `Date` に置換。d0、d1、d80、d320 は置換件数を示す。全要求は LF 込みで6,104バイト。d1以降の確定値と根拠位置は同じ。d0 の出力だけ日付が欠落する。
- invalid は320件とも2月30日。late は318件の有効値、異なる有効日、無効日の順。いずれも件名と版を残し、理由はそれぞれ `unreadable` と `conflict`。無効値を有効な重複として扱わない。
- Apple M4、arm64 macOS、Swift 6.4.4、rustc 1.96.0。8製品の並行作業中。1ジョブで直列に実行したが他案件の負荷や周波数を固定していない。以下の時間は **µs、p50 / p95**、小さい順の順位は標本数×分位を切り上げた。全応答を計時後に読み戻して照合した。

### 常駐 CLI

各条件5プロセスで起動順と資料順を巡回し、1資料3回の慣らし後に25回、合計125回。呼出元の事前生成済み要求を書き始めてから応答1行を得るまで。起動と呼出元での JSON 照合は含めない。

| 資料 | 変更前 | 変更後 | 試作 Swift | Rust 遅延分割 | Rust 1回走査 |
| --- | ---: | ---: | ---: | ---: | ---: |
| d0 | 565.125 / 913.542 | 637.291 / 1186.083 | 544.833 / 933.041 | 450.625 / 768.917 | 430.417 / 741.292 |
| d1 | 556.583 / 1122.625 | 582.417 / 937.000 | 614.625 / 949.250 | 464.958 / 755.042 | 480.833 / 767.833 |
| d80 | 751.209 / 1398.125 | 549.083 / 883.583 | 576.041 / 917.333 | 502.875 / 781.625 | 485.667 / 769.334 |
| d320 | 968.125 / 1508.084 | 608.958 / 1250.625 | 674.709 / 1383.333 | 506.750 / 814.917 | 480.792 / 782.375 |
| invalid | 985.500 / 1553.334 | 945.208 / 1765.708 | 900.834 / 1596.667 | 508.083 / 809.208 | 480.334 / 752.833 |
| late | 951.292 / 1515.125 | 646.333 / 976.875 | 710.167 / 1063.208 | 479.292 / 755.584 | 477.208 / 811.417 |

### 交互測定

d0 で p95 が上振れしたため、[paired.py](paired.py) では変更前後の両 CLI を起動したまま、1要求ずつ先行側と資料順を入れ替えた。各4組を除外して100組を測った。short と long は [E3](../label-scan/README.md) の通常資料。表は独立した追試で、上の125標本には混ぜていない。

| 資料 | 変更前 | 変更後 | 変更後が速い組 |
| --- | ---: | ---: | ---: |
| d0 | 450.792 / 594.167 | 437.916 / 611.667 | 66/100 |
| d1 | 444.500 / 589.250 | 443.000 / 581.084 | 51/100 |
| d80 | 502.167 / 681.541 | 449.666 / 591.541 | 88/100 |
| d320 | 710.875 / 881.583 | 481.917 / 645.000 | 98/100 |
| invalid | 714.292 / 948.625 | 717.250 / 916.375 | 55/100 |
| late | 727.209 / 914.250 | 486.167 / 637.125 | 100/100 |
| short | 1065.041 / 1298.875 | 1051.000 / 1366.625 | 55/100 |
| long | 986.542 / 1214.417 | 982.291 / 1250.667 | 48/100 |

d320 の追試で p95 は26.8%短縮した。通常の短行・長行と日付なしでは p95 が上昇。繰り返される有効値の処理だけを簡略化し、通常資料で一律の向上や言語切替の合格を主張しない。無効日の繰返しは毎回検査する。

### 暦、文字列変換、境界の費用

[Density.swift](Density.swift) は5条件の順を巡回し、各5回の慣らし後に30回測定。暦は事前に抽出した全日付文字列への UTC 接尾辞付加と `ProductWire.utc` の往復。詰替えは Swift の整列、UTF-8 配列とページ長の作成。Rust は既に詰めた入力からスカラー変換・抽出・結果9語まで。Swift は復号・検査済み入力から型付き結果まで。空呼出しは Rust 境界と空入力処理・結果領域の費用を含む256回平均。結果は戻り値、件数または和で確認した。

| 資料 | UTF-8 詰替え | 全件の暦検査 | Rust 準備済み | 変更後 Swift 抽出 | 空呼出し |
| --- | ---: | ---: | ---: | ---: | ---: |
| d0 | 1.208 / 10.417 | 0.083 / 0.583 | 8.667 / 24.250 | 96.125 / 169.042 | 0.063 / 0.144 |
| d1 | 1.208 / 5.542 | 1.791 / 15.250 | 8.834 / 21.875 | 87.666 / 145.042 | 0.065 / 0.157 |
| d80 | 1.208 / 4.583 | 74.000 / 137.167 | 9.416 / 45.458 | 101.083 / 181.375 | 0.057 / 0.329 |
| d320 | 1.375 / 4.875 | 262.166 / 403.375 | 11.500 / 32.875 | 124.459 / 276.083 | 0.052 / 0.113 |
| invalid | 1.416 / 2.792 | 226.000 / 312.916 | 10.500 / 24.000 | 355.625 / 495.750 | 0.054 / 0.122 |
| late | 3.125 / 5.375 | 407.417 / 433.209 | 21.083 / 30.333 | 209.458 / 216.709 | 0.111 / 0.113 |

各列は独立した測定。単純に足し引きして内訳を断定しない。有効値320件で全件の暦検査は詰替えや空呼出しに比べ大きい。暦規則の置換や実行時の他言語依存を加えずに重複再検査を省く根拠とした。

## 未分割のページからの差分検査

[E4](README.md#kernels)でホスト側にあった改行・コロンの検出と接頭辞ごとの位置変換を、[Page.mbt](Page.mbt) と [Page.bend](Page.bend) のページ1回の走査に移した。各 UTF-16 単位直後のスカラー状態と区切りの印を返す。Wasm は線形メモリのバイト範囲 `[4096,266240)` を入力、`[266240,790528)` を境界表に使う。インポートなし。Bend2 は固定版の JS リストを使い、逆順の表を復元する。BendTT の `--verdict` は Evidence と Page の両方に成功した。これは抽出仕様の正しさの証明ではない。

[Node ホスト](pages.mjs)が要求を復号し、ページ数・長さ・重複・予算を確認して、各ページを UTF-16 単位のまま渡す。ラベルの照合、空白、暦、値 ID 割当てと結果の組立ては JS、矛盾集約は両処理系。両者とも482件中、要求エラー9件はホストで拒否、残り473件から確定欄610件を原文へ復元し、矛盾141件を含む出力が Swift と一致。壊れた対、上限超過、対の途中の位置も拒否した。実験用の項目別イベント上限は131,072件。超過時は停止する。通信の重複キー、未知項目、交換応答検査等を含む v1 ポートではない。

各30標本。表作成は先頭1ページの単位列から境界表まで（コピーまたはリストの構築・復元込み）。応答は JS が JSON 文字列を受け取り、10ページの抽出結果または理由を JSON 文字列化するまで。常駐 CLI のパイプやエンベロープ検査を含まず、上の CLI 時間とは直接比較できない。

| 資料 | Wasm 表作成 | Wasm 応答 | Bend2 表作成 | Bend2 応答 |
| --- | ---: | ---: | ---: | ---: |
| d0 | 1.084 / 3.292 | 62.291 / 149.417 | 10.750 / 25.000 | 177.125 / 307.000 |
| d1 | 1.042 / 2.000 | 66.875 / 176.333 | 10.625 / 11.708 | 160.291 / 331.916 |
| d80 | 1.000 / 1.417 | 83.167 / 226.917 | 10.709 / 29.959 | 215.375 / 444.583 |
| d320 | 1.083 / 1.458 | 163.125 / 383.959 | 10.834 / 38.417 | 285.292 / 769.208 |
| invalid | 1.042 / 4.083 | 142.625 / 351.500 | 10.667 / 26.625 | 262.459 / 580.667 |
| late | 1.042 / 3.500 | 149.916 / 318.625 | 10.708 / 38.792 | 256.750 / 546.958 |

両方とも検証用に限定した。Bend2 の出力表現依存、Wasm のメモリ管理、ホストの検査負担がある。JS による前処理時間と単位別呼出しも集計に含めた。初期化は [E4](README.md#kernels) に分離。ネイティブ Bend2、Wasm GC、実資料は試していない。

**Blood**　今回の Swift 実行ファイルの `xcrun vtool -show-build` は `minos 14.0`。[既存の別製品での v0.0.26 測定](../../docs/references.md#languages) の配布記録を読み戻すと、14.0 指定でも21オブジェクトすべて15.0、14.4 指定で21個すべて14.4。現行の14.0を維持できない。今回の共有ツールに Blood はなく、再取得していない。Mochiwaza の Blood 版・性能・旧 OS 動作は未検査。

<a id="replay"></a>
## 再現

研究 run-id は `mochiwaza-suisui-apply-20261230-1707-1d4447da`。集計は `/Volumes/Satechi/Codex/Research/mochiwaza-suisui-apply-20261230-1707-1d4447da/results/`、検証領域は `/Volumes/Satechi/Codex/Verify/v-110563771d4447da`。検証領域は完了後の再実行に使わない。

- `apply.json` に5条件、段階別、ページ検査の各標本、初回・最大RSS、最初の6定理の検査、BendTT、ハッシュ、配布照合を保存した。SHA-256 は `507d3e9155a5aa8128a1f8d5e4e2d714133c61d66b00bf5078d68299a860a18c`。
- `paired.json` に交互測定の標本、元記録のハッシュ、追加した `repeatValid` を含む7定理と最終検査器のハッシュを保存した。SHA-256 は `3ecb245388d6723d4f632b0b7e4dc801783de48f7cea66133f761cbd7bf60275`。再実行時は初回から7定理を検査する。
- 変更前カーネルの SHA-256 は `b3b3ee07b19bacc8a395f32f6b47524fe05e8afb22e6d118d3a3f349b8098fcc`、変更後は `35e72b6c86fad1c3c1c011973c7aa9f646fc1a20e288cc3bfd46e6dcbf0f6fc8`。今回の基準バイナリは変更前に同じ release コマンドでビルドした。リポジトリに旧コード・バイナリを同梱していない。

リポジトリ直下で [E4 のツール構成](README.md#replay) に BendTT（Lean 4.34.0 製）を加えた読取専用ルートを `T` に指定する。Lean 4.37.1、MoonBit v1.0.0-rc3+59b6157b9、Bend2 2.0.41、Bun 1.5.0、Node 24.22.1、Python 3.13.5。任意で信頼済みの変更前 CLI のパスを `BEFORE`、別試験の targets.txt を `BLOOD_TARGETS` に指定し環境に渡す。未指定なら該当比較を除き、現行版・試作・証明を検査する。既存の集計は上書きしない。

```sh
set -eu
: "${T:?Set T to the read-only tool root}"
export T
V=$(~/.local/bin/verify-tmp new) || exit 1
export R="/Volumes/Satechi/Codex/Research/mochiwaza-apply-$(basename "$V")/results"
printf '%s\n' "$V" "$R"
~/.local/bin/verify-tmp run "$V" zsh -f -s <<'RUN'
set -eu -o pipefail
export MOON_HOME="$T/moon" PATH="$T/lean/bin:$T/moon/bin:$T/bun/bin:$PATH"
export BENDTT="$T/bendtt" BEND_NO_TELEMETRY=1 DO_NOT_TRACK=1 BUN_CONFIG_NO_INSTALL=1
export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" LAB_SITE="${LAB_SITE:-$HOME/.local/lib/python3.13/site-packages}"
export D="$VERIFY_TMP/tmp" S="$PWD/research/proof"
export HOME="$D/home" XDG_CACHE_HOME="$D/cache" XDG_CONFIG_HOME="$D/config" CLANG_MODULE_CACHE_PATH="$D/clang"
export BUN_INSTALL_CACHE_DIR="$D/bun" BUN_RUNTIME_TRANSPILER_CACHE_PATH=0 CARGO_HOME="$D/cargo" RAYON_NUM_THREADS=1
mkdir -p "$HOME" "$XDG_CACHE_HOME"
swift test --jobs 1 --disable-automatic-resolution --scratch-path "$D/build" --cache-path "$D/cache" --build-system native
swift build -c release --product mochiwaza --jobs 1 --disable-automatic-resolution --scratch-path "$D/build" --cache-path "$D/cache" --build-system native
python3 -B script/products/contracts.py
PYTHONPATH="$LAB_SITE" python3 -B verify.py "$D/build/release/mochiwaza"
python3 -B "$S/verify_rules.py" "$(mktemp -d "$D/job.XXXXXXXX")" | tee "$VERIFY_LOGS/rules.log"
cp "$VERIFY_LOGS/rules.log" "$VERIFY_LOGS/final-rules.log"
B="$MOON_HOME/lib/core/_build/wasm/release/bundle"
moonc build-package "$S/Evidence.mbt" "$S/Page.mbt" -pkg lab -target wasm -i "$B/builtin/builtin.mi:moonbitlang/core/builtin" -i "$B/prelude/prelude.mi:prelude" -o "$D/lab.core"
moonc link-core "$B/builtin/builtin.core" "$D/lab.core" -target wasm -main lab -exported_functions advance,combine,positions,decisions,page -heap-start-address 790528 -export-memory-name memory -o "$D/lab.wasm"
for name in Evidence Page; do
  bun --no-env-file --no-install "$T/bend/bend2/main.ts" "$S/$name.bend" --verdict 2>&1 | tee "$VERIFY_LOGS/$name.log"
  bun --no-env-file --no-install "$T/bend/bend2/main.ts" "$S/$name.bend" -o "$D/$name.mjs"
done
python3 -B "$S/build.py"
for engine in swift lazy scan; do
  PYTHONPATH="$LAB_SITE" MOCHI_LAB="$engine" python3 -B verify.py "$D/trial"
done
swiftc -j 1 -O -whole-module-optimization -swift-version 6 -module-cache-path "$D/clang" -import-objc-header "$S/Bridge.h" Sources/Mochiwaza/*.swift "$S/Density.swift" "$D/librows.a" -o "$D/density"
args=()
if [[ -n "${BEFORE:-}" ]]; then args+=(--before "$BEFORE"); fi
if [[ -n "${BLOOD_TARGETS:-}" ]]; then args+=(--blood-targets "$BLOOD_TARGETS"); fi
python3 -B "$S/apply.py" "${args[@]}"
if [[ -n "${BEFORE:-}" ]]; then python3 -B "$S/paired.py" "$BEFORE"; fi
shasum -a 256 "$R"/*.json
RUN
```

SwiftPM の `--build-system native` には非推奨警告が出た。検証用の生成物・リンクを確認し、全プロセスが終了して作業中のファイルや機密情報がなく継続利用もなければ `~/.local/bin/verify-tmp finish "$V"` で完了記録を作る。
