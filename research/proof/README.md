# E4　原文から応答までの比較と矛盾の証明

[設計判断](../../docs/design.md#担当と連携) · [ロードマップ](../../docs/roadmap.md#language-gates) · [一次資料](../../docs/references.md#e4) · [再現手順](#replay)

2026-12-30 JST、`suisui-proof-20261230-1349`。**Swift を維持する。** 日付が多い資料では Rust の効果が大きい一方、通常の短行・長行で既定の切替条件を満たさなかった。MoonBit/Wasm と Bend2 は根拠の位置計算と矛盾の集約を実行した。Lean の証明は仕様の回帰検査に使う。

## 原文から応答まで

[計測器](measure.py) は [E3](../label-scan/README.md) の281件に、異なる有効日付の後に無効日付が続く資料、絵文字列・結合文字・混在改行の資料、日付が多い資料を加えた。全条件で適合例12件と通信11件に合格し、試作3条件は本番 release CLI の284応答と各284件一致した。比較単位は JSON の復号値。値、順序、スカラーの半開範囲、理由、状態、識別子、失敗を含む。キーの並びやエスケープの違いは比較しない。適合例は284件に含む。

- 本番は無変更の SwiftPM release。別に [build.py](build.py) が [ProductWire](../../Sources/Mochiwaza/ProductWire.swift)・生成契約・抽出・CLI のソースをメモリ上で連結し、組立て先だけを [Alternate](Bridge.swift) に替える。1つの試作バイナリで対照の Swift、Rust の遅延分割、Rust の1回走査を切り替える。すべて同じ局所ポートの入力・予算検査、エンコード上限、出力検査を通る。交換先は起動しない。
- Rust は [E3 の抽出規則](../label-scan/kernel.rs)を再利用し、行配列の収集を省いた。[C 境界](Bridge.h)でページ順の UTF-8 本文とページ番号・各バイト長を渡す。[Rust](Bridge.rs) が UTF-8 からスカラーへ変換し、ラベル、暦日、重複、判読不能、矛盾を判断する。Swift が返された3組の番号と範囲または理由から原文の値を切り出して応答を作る。FFI は同一プロセス内の短期借用と非重複バッファを前提にする。未検証の外部入力に直接公開できない。
- 失敗9件は `limit` 3件、`invalid` 6件。予算超過、番号重複、両方の違反、65ページ、65,537スカラー等を含む。成功側は0〜64ページ、非連番、絵文字、CRLF・VT・FF・NEL・LS・PS、版の重複、日英ラベル、異なる暦日、年ゼロ・改暦日前後等を含む。矛盾の非消失は E2 の216通りでも検査した。Swift と一致しても文書の意味や日付規則そのものの正しさは未保証。

### 応答時間

単位は **µs、p50 / p95**。4条件の順を巡回して各4プロセスを直列に起動。各プロセスで資料順も巡回し、条件・資料ごとに3回のウォームアップと25回の計測を行った。表は計100標本の50番目と95番目。最初の起動時には別に jp を1回処理した。すべての応答を計時後に検査した。

| 条件 | jp | 短行10頁 | 長行10頁 | 短い64頁 | 日付多数10頁 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 本番 Swift release | 39.667 / 47.000 | 884.750 / 942.667 | 825.167 / 1070.542 | 228.417 / 271.209 | 600.250 / 658.917 |
| 試作内 Swift | 40.541 / 53.791 | 890.750 / 968.083 | 819.542 / 880.417 | 217.417 / 254.958 | 625.041 / 753.333 |
| Rust 遅延分割 | 38.292 / 42.833 | 786.125 / 868.667 | 725.500 / 816.792 | 206.917 / 243.584 | 308.042 / 344.500 |
| Rust 1回走査 | 37.625 / 49.125 | 789.958 / 880.333 | 731.709 / 785.125 | 219.334 / 287.084 | 317.958 / 371.500 |

要求は LF 込みで順に223、16,734、16,104、1,882、5,941バイト。短行・長行は原文が各10,520スカラーで、空白と LF の JSON 表現が異なる。日付多数は10ページの各ページに同じ日付31行、最後のページだけ異なる日付と無効日付を追加した。時間は事前生成した同一要求を書き始めてから応答の LF まで。ホスト側の要求生成、受信した JSON の検査、PDF、OCR、外部交換は含まない。

- 同一試作の Swift に対する遅延分割の p95 短縮は短行10.3%、長行7.2%。1回走査は9.1%、10.8%。4回それぞれの p95（25標本の24番目）で20%短縮を満たした回数は両方式とも短行0/4・長行0/4。日付多数は両方式とも4/4。日付検査の差や境界の変換費を単独の原因とは特定できない。本番比でも両方式とも短行は0/4。最も速い比較対象を使う採用条件には届かない。
- 同じ順の4条件で最大RSSは8,863,744、8,847,360、8,372,224、8,372,224バイト。起動から初回応答までは6.02〜7.31 ms（`/usr/bin/time -l` とパイプの準備込み）。本番実行ファイル333,272バイト、三方式を含む試作1,640,952バイト。配布物全体の差ではない。ほかの案件が並行しており、長行の本番 p95 は各回0.846〜1.125 msと動いた。単純な順位や僅差で採用しない。

<a id="kernels"></a>
## MoonBit/Wasm と Bend2 の共通処理

[MoonBit](Evidence.mbt) は Wasm の線形メモリを使う。エクスポートしたメモリのバイト範囲 `[4096,266240)` に最大131,072個の16ビット値を置き、ヒープ開始点を266,240に固定。インポート0件を検査した。[Bend2](Evidence.bend) は公式コンパイラの ES モジュール出力。両方を同じ [Node.js ホスト](measure.mjs) で実行した。旧 Bend、HVM、ネイティブ、GPU、Wasm GC は計測対象外。

1. ホストは [E3 の Python 規則](../label-scan/compare.py)でページを並べ、ラベル・日付・長さを検査する。各出現の UTF-16 位置と、同じスカラー列に同じ番号を割り当てた項目内 ID を作る。Swift 応答を解析入力に流用しない。9件の要求エラーは共通処理に入れず、上記の CLI だけで検査する。
2. 両言語の `positions` は UTF-16 接頭辞のスカラー数の2倍を返す。最下位ビットは上位サロゲートの保留を示す。未完の対、孤立した下位、上限超過は131075。CRLF は2、絵文字1個は1、結合文字は独立して数える。各ページ全体と、採用する根拠の両端の接頭辞を別々に変換した。
3. `decisions` は0を無関係、1を判読不能、2以上を有効値 ID として、最初の ID の2倍に判読不能ビットを加えた状態を保つ。別の ID が来たら2（矛盾）に固定する。ホストがその項目の最初の該当位置を選び、値と状態を組み立て、原文復元と Swift 応答の一致を検査する。
4. 275資料・799ページ、1,415出現から825項目を照合。553件の確定欄と272件の未解決欄（矛盾86件）で両言語とも差異0。さらに不正なサロゲート6例と65,537スカラーを拒否した。ホストの ID 生成やラベル処理を両言語で独立実装したわけではない。

### 呼出し、変換、処理の分離

単位は **µs、バッチ内の1処理あたりの p50 / p95**。各行で6方式の実行順を巡回し、3バッチを慣らし、30バッチを記録した。全戻り値の和を正解と比較する。呼出しごとの個別レイテンシ分布とは異なる。「単位別」は1単位ずつホストから遷移関数を呼ぶ。「準備済」は同じ入力を一括処理する。Bend2 は生成された JS のループがリストを変更しないことを確認した上で、この対照のみ再利用した。「コピー込」「構築込」は毎回 TypedArray から Wasm に転送するか Bend2 のリストを新たに作る。

| 入力 | 単位数 | バッチ | Wasm 単位別 | Wasm 準備済 | Wasm コピー込 | Bend2 単位別 | Bend2 準備済 | Bend2 構築込 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| jp | 23 | 256 | 0.097 / 0.164 | 0.028 / 0.039 | 0.036 / 0.044 | 0.325 / 0.381 | 0.068 / 0.097 | 0.523 / 1.776 |
| short_page | 1116 | 16 | 6.664 / 7.508 | 1.430 / 1.534 | 1.357 / 1.490 | 14.167 / 20.247 | 2.289 / 2.484 | 16.529 / 25.406 |
| mixed | 8192 | 4 | 45.313 / 49.490 | 10.552 / 11.406 | 10.646 / 11.531 | 107.084 / 123.052 | 17.333 / 18.073 | 115.604 / 144.302 |
| pair_bad | 3 | 512 | 0.038 / 0.047 | 0.013 / 0.032 | 0.022 / 0.049 | 0.049 / 0.689 | 0.020 / 0.640 | 0.064 / 1.427 |
| tail64 | 64 | 128 | 0.543 / 0.621 | 0.089 / 0.098 | 0.099 / 0.101 | 0.937 / 1.068 | 0.157 / 0.163 | 0.714 / 1.352 |
| tail1024 | 1024 | 16 | 8.737 / 9.922 | 1.310 / 1.789 | 1.333 / 1.388 | 15.289 / 17.315 | 2.195 / 2.495 | 10.909 / 18.398 |

先頭3行は UTF-16 の位置計算。最後の3行は重複の末尾に異なる値と判読不能を追加する系列。JS 文字列から Uint16Array への準備だけの p50 / p95 は順に0.050 / 0.069、1.576 / 1.760、12.365 / 15.958 µs。入力長と末尾を読み戻した概算で、上の表には加算していない。8,192単位では Wasm 呼出しの一括化に効果が見えたが、JS 側の配列準備も無視できない。コピー込みが準備済みより短い列もあり、分位の差を転送時間とはみなさない。

初期化は1回だけ観測した。Wasm 614バイトの読込2.379 ms、コンパイル0.124 ms、インスタンス化0.035 ms。Bend2 の JS 7,403バイトの動的 import は0.481 ms。ファイルキャッシュ、JIT、実行時や配布構成の差を除けず、初期化速度の優劣は未判定。

<a id="proof"></a>
## Lean 4 で検査した性質

| ファイルと定理 | 機械検査した主張 | `#print axioms` |
| --- | --- | --- |
| [Conflict.lean](Conflict.lean) の `persistent` | 矛盾状態から始めれば、任意の後続イベント列の処理後も矛盾。 | なし |
| 同 `twoValues` | 任意の初期状態・前置列・中間列・後置列に対して異なる有効 ID が2つあれば最終状態は矛盾。 | `propext`, `Quot.sound` |
| 同 `bounds` | スカラー列が「前・空でない値・後」に分解できれば、開始 < 終了 ≤ 原文長。開始は前の長さ、終了は前と値の長さの和。 | `propext` |
| [Packed.lean](Packed.lean) の `refineStep`, `refineRun`, `packedConflict` | 抽象状態を整数に符号化して遷移させた結果は、遷移後に符号化した結果に等しい。全イベント列で一致し、異なる2値を含むと2になる。 | `propext`, `Classical.choice`, `Quot.sound` |

両ファイルとも `sorry`・`admit`・自作公理なし。Lean 4.37.1 と同梱の Init / Std を使った。破壊試験は `conflict` の後の `unreadable` で矛盾を消す規則に差し替え、同じ証明を標準入力で再検査した。`persistent` と `retain` が型不一致で棄却された。保存した失敗ログで Lean がエラー回復用に出す `sorryAx` は破壊版だけのもの。

**適用範囲**　[Swift](../../Sources/Mochiwaza/MeetingExtraction.swift) の `first` と `problems` を1項目に射影し、無関係・判読不能・有効値のイベントに分けた。実装が矛盾後も保持する代表値は外から観測できないので、モデルでは矛盾状態にまとめた。Lean の自然数 ID に2を加えるのが試作の有効値コード。数学上の自然数での証明であり、実験ではコードを16ビットに限り、最大状態は131071で32ビットに収まる。値 ID の一意性、暦日、行の切出し、サロゲート処理、原文と範囲の由来、固定幅演算とコンパイラ、Swift 全体の正しさは未証明。

**生成物の有限検査**　[check.mjs](check.mjs) は両言語でイベント集合 `{0,1,2,3,65535}` の長さ0〜6の全19,531列を独立した集合による正解と照合した。位置は状態 `{0,1,131070,131071,131072,131075}` ごとに全65,536単位、計393,216遷移を比較した。最大長のサロゲート対列、末尾で切れた対、BMP の65,536・65,537単位の4境界を追加し、差異0。これらは有限検査である。

<a id="replay"></a>
## 再現手順

今回の研究 run-id は `mochiwaza-suisui-proof-20261230-1349-78734141`。記録は `/Volumes/Satechi/Codex/Research/mochiwaza-suisui-proof-20261230-1349-78734141/results/`。検証用一時領域は `/Volumes/Satechi/Codex/Verify/v-e70dd4ea78734141`。再実行では別の領域を使う。

| 記録 | 内容 | SHA-256 |
| --- | --- | --- |
| `evidence.json` | 4条件の標本・p50/p95・初回・RSS、両処理系の初期化と標本、適合・証明・破壊試験のログ、入力・応答・実装のハッシュ | `7e69ea092e2254f955a976133b7fb34f3dfdec89bf329b0ca9320744354984fa` |
| `checked.json` | 追加の整数表現の証明、生成物の有限検査、元記録・追加ファイルのハッシュ | `4d8bcbfb1dd75cf059fc4d175e3bc1963a4775c20ed65ff9a8779e123b7cf9c0` |

Apple M4、arm64 macOS 27、Swift 6.4.4、rustc 1.96.0、Python 3.13.5、jsonschema 4.26.0、Node 24.22.1。外部通信なし。再現には、同じ構成の読取専用ツールのルートを `T` に指定する。下位には `lean`（4.37.1）、`moon`（moonc v1.0.0-rc3+59b6157b9、wasm の core bundle 済み）、`bun`（1.5.0）、`bend`（Bend 2.0.41、[固定版](https://github.com/bendlang/bend/tree/6dda2093ab084e21529e1906b3d0e55b8b5ebe50)）を用意した。システムの PATH に上記の Swift、Rust、Python、Node がある前提。リポジトリ直下から実行する。SwiftPM の `--build-system native` はこの版で非推奨警告が出る。

```sh
set -eu
: "${T:?Set T to the read-only tool root}"
export T
V=$(~/.local/bin/verify-tmp new) || exit 1
export R="/Volumes/Satechi/Codex/Research/mochiwaza-proof-$(basename "$V")/results"
printf '%s\n' "$V" "$R"
~/.local/bin/verify-tmp run "$V" zsh -f -s <<'RUN'
set -eu -o pipefail
export D="$VERIFY_TMP/tmp" S="$PWD/research/proof"
export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" MOON_HOME="$T/moon"
export PATH="$T/lean/bin:$T/moon/bin:$T/bun/bin:$PATH"
export LAB_SITE="${LAB_SITE:-$HOME/.local/lib/python3.13/site-packages}"
export HOME="$D/home" XDG_CACHE_HOME="$D/cache" CLANG_MODULE_CACHE_PATH="$D/clang"
export XDG_CONFIG_HOME="$D/config" BUN_INSTALL_CACHE_DIR="$D/bun"
export BEND_NO_TELEMETRY=1
export BUN_RUNTIME_TRANSPILER_CACHE_PATH=0 CARGO_HOME="$D/cargo" RAYON_NUM_THREADS=1
mkdir -p "$HOME" "$XDG_CACHE_HOME"
B="$MOON_HOME/lib/core/_build/wasm/release/bundle"
moonc build-package "$S/Evidence.mbt" -pkg lab -target wasm -i "$B/builtin/builtin.mi:moonbitlang/core/builtin" -i "$B/prelude/prelude.mi:prelude" -o "$D/lab.core"
moonc link-core "$B/builtin/builtin.core" "$D/lab.core" -target wasm -main lab -exported_functions advance,combine,positions,decisions -heap-start-address 266240 -export-memory-name memory -o "$D/lab.wasm"
bun --no-env-file --no-install "$T/bend/bend2/main.ts" "$S/Evidence.bend" -o "$D/bend.mjs"
(
  cd "$S"
  export LEAN_PATH="$D"
  lean -j1 -o "$D/Conflict.olean" Conflict.lean | tee "$VERIFY_LOGS/lean.log"
  lean -j1 Packed.lean | tee "$VERIFY_LOGS/packed.log"
)
if sed 's/| .conflict, _ => .conflict/| .conflict, .unreadable => .openField none true\n  | .conflict, _ => .conflict/' "$S/Conflict.lean" | lean -j1 --stdin > "$VERIFY_LOGS/broken.log" 2>&1; then exit 1; fi
grep 'Type mismatch' "$VERIFY_LOGS/broken.log"
swift build -c release --product mochiwaza --jobs 1 --disable-automatic-resolution \
  --scratch-path "$D/build" --cache-path "$D/cache" --build-system native
PYTHONPATH="$LAB_SITE" python3 -B verify.py "$D/build/release/mochiwaza" | tee "$VERIFY_LOGS/release.log"
python3 -B "$S/build.py"
for engine in swift lazy scan; do
  PYTHONPATH="$LAB_SITE" MOCHI_LAB="$engine" python3 -B verify.py "$D/trial" | tee "$VERIFY_LOGS/$engine.log"
done
python3 -B "$S/measure.py" | tee "$VERIFY_LOGS/final.log"
node --single-threaded "$S/check.mjs"
shasum -a 256 "$R"/*.json
RUN
```

集計は新しいパスのみに作成する。実行時間と生成物のハッシュは環境に依存する。結果の保管、プロセスの終了、機密情報・作業コピー・継続利用がないことを確認後に限り `~/.local/bin/verify-tmp finish "$V"` を実行する。

## BendTT による追加検査

2026-12-30、Suisui 側で `research/proof/Evidence.bend`（SHA-256 先頭 `e2f59bde6dc9475d`）を再検査した。Bend 2.0.41 の[指定版](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/bend2/safe.ts#L1629-L1674)に合わせて、単体の証明に使った Lean 4.37.1 と別に Lean 4.34.0 で BendTT を構築。`BEND_NO_TELEMETRY=1` で更新確認を止め、`--verdict` が `ALL PROOFS CHECK` を返した。 元の試作には業務条件を述べる `law` 宣言がない。ここで確認したのは定義の検査であり、業務条件は Lean のモデルと実行試験で別途検査した。生成した JavaScript の正しさまでは証明していない。

再現する場合は製品ルートから、隔離した HOME と指定版の `lean`、`leanc`、Bun 1.5.0 を使い、`BEND_NO_TELEMETRY=1 bun --no-env-file --no-install "$T/bend/bend2/main.ts" research/proof/Evidence.bend --verdict` を実行する。記録は Satechi の `Codex/Research/suisui-proof-20261230-qkisiqvR/results/bendtt.txt`。
