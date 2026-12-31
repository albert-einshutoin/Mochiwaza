# E8　公開会議資料の日付と根拠

2026-12-31 JST　[設計](../docs/design.md#date-review) · [次の判定](../docs/roadmap.md#date-review) · [入力と出典](public-meetings.json) · [比較器](public_meetings.py) · [Swift計測入口](DateProbe.swift)

## 入力の由来と採点

公開11 URLから日英各10件を選んだ。見出しの非機微な日付部分だけを手で転記した。日付の規則を決めるために読んだ例であり、未知の資料での精度を推定する標本には使えない。表は列名とセルを半角空白1個で結合した。元の列やPDFの座標は復元しない。行の装飾・箇条書きの記号を除き、`prefix + literal` をホストから来る1ページの全文とする。日付の表記や曜日は変更していない。全URLと行ごとの対応は[データ](public-meetings.json)の `sources` と `rows` に固定した。原本の更新で再取得時の表示は変わり得る。

| 由来 | 件数 | 読み取った特徴 |
| --- | ---: | --- |
| [神戸市の開催記録](https://www.city.kobe.lg.jp/a38463/kenko/fukushi/koreshafukushi/am06/20200410.html) | 6行 | 開催日、全角コロン、西暦年月日と曜日。月の位置も「年」になっている3行は原文のまま保留。 |
| [デジタル庁](https://www.digital.go.jp/councils/local-governments-common-standards/75e16507-ba43-4907-91aa-41950bea63aa)・[和泉市](https://www.city.osaka-izumi.lg.jp/kakukano/kousitu/kikaku/6ji_soukei/dai_6_ji_soukei/sougoukeikakushingikai/22578.html) | 各1行 | 和暦と西暦の併記は人には読めるが対象外。更新日だけの行は会議日を示さない。 |
| [神戸市の開催一覧](https://www.city.kobe.lg.jp/a46210/shise/committee/hokenfukushikyoku/unkyo/index.html)・[横浜市立大学の一覧](https://www-user.yokohama-cu.ac.jp/~ynext/trial/irb_center/) | 各1セル | それぞれ西暦付き、月日のみ。表外の年度は補わない。 |
| 英国 HS2 取締役会議事録の1ページ目 [1月](https://assets.publishing.service.gov.uk/media/6627877d838212a903a7e57d/240131_HS2_Board_Minutes_Redacted.pdf#page=1)・[3月](https://assets.publishing.service.gov.uk/media/669e789849b9c0597fdb01fb/240327_HS2_Board_Minutes_Redacted.pdf#page=1)・[8月](https://assets.publishing.service.gov.uk/media/6a18307fb95db968c8f3bbb7/250829_HS2_Board_Minutes_Redacted.pdf#page=1)・[10月7日](https://assets.publishing.service.gov.uk/media/6a1830ac59fb7a60f827f454/251007_HS2_Board_Minutes_Redacted.pdf#page=1)・[10月29日](https://assets.publishing.service.gov.uk/media/6a1830cc050971fbebf3bbbc/251029_HS2_Board_Minutes_Redacted.pdf#page=1) | 5行 | Meeting date、曜日とコンマ、日・英語月名・年。 |
| [Pennine Care NHS の理事会日程](https://www.penninecare.nhs.uk/boardmeetings) | 5セル | 2026年2・3・5・7・9月。曜日にコンマなし。開催実績や議事録の有無は判定していない。 |

**正解は手で付けた確認用の期待値。** 公開元が提供した評価ラベルはない。期待値は候補14、日本語の判読不能5、会議日の欠落1。和暦併記も人が西暦を読めるという基準なら、候補を取れたのは14/15件。候補の正解にはISO日付、原文そのままの値、ページ、Unicodeスカラーの半開区間すべての一致を要求する。候補以外は理由の一致を要求する。単位は1要求。入力20件を再使用した反復は件数に足さない。

## 公表結果と比較の限界

- **O6**　[Google TextFSM](https://github.com/google/textfsm)はテンプレートから列を取り出す。[上流実装の ParseText と _CheckLine](https://raw.githubusercontent.com/google/textfsm/master/textfsm/parser.py)と、[配布 wheel 2.1.2](https://pypi.org/project/textfsm/2.1.2/#files)内の `textfsm/parser.py` の行走査を確認。固定コミットの raw URL は今回取得できず、実行版の同定には[wheel の SHA-256](textfsm_wheel.py)を使った。実行版の Reset、ParseText、_CheckLine は614、897、956行から。確認した公式説明・配布情報には日英の会議日と原文範囲の公開スコアや同条件の処理時間は見当たらなかった。
- **O7**　[ripgrep 15.1.0 の公表値](https://github.com/BurntSushi/ripgrep/blob/15.1.0/README.md)は Intel i9-12900K 5.2 GHz、ビルドしたLinuxカーネルのツリーで `rg -n -w '[A-Z]+_SUSPEND'` が536一致、0.082秒。語検索の値を会議日判定の性能には換算できない。[JSONプリンタ](https://raw.githubusercontent.com/BurntSushi/ripgrep/15.1.0/crates/printer/src/json.rs)が出す位置はバイト単位。今回は行番号と元の行頭、ラベル長からスカラー位置を計算した。
- **O1**　[Docling 技術報告の表1](https://arxiv.org/pdf/2408.09869#page=5)は論文3本とIBM Redbooks 2冊の225ページ、OCR無効、M3 Max、4スレッドで native 177秒・1.27頁/秒、pypdfium 103秒・2.18頁/秒。PDFから表・読み順を得る前段の評価。今回の入力は変換済みであり、Docling の再実行や表復元精度の比較は行っていない。

## 手元の対比較

v1 の規則は [契約](../docs/contract.md)どおり維持した。変更前の release CLI を別保存し、変更後のCLIと80件の全応答をJSONとして照合し、差は0件。以下の改善は[明示的な確認用API](../Sources/Mochiwaza/MeetingDateReview.swift)を使ったときに限る。

| 入力 | v1 が日付欄に返した結果 | Swiftの確認用API | TextFSM＋補助処理、ripgrep＋補助処理 |
| --- | --- | --- | --- |
| 公開行13 | 欠落13 | 候補8、判読不能4、欠落1 | 各13件ともSwiftと一致 |
| 公開表から結合7 | 欠落7 | 候補6、判読不能1 | 各7件とも一致 |
| 異なるISO行を前後に追加した合成38 | 追加した日付だけを38件で返した | 矛盾28、判読不能10、候補0 | 各38件とも一致 |
| 同日をISOで後置した合成14 | 暦日は14件一致。先の別表記を指す根拠は0件 | 先の原文と位置14件一致 | 各14件とも一致 |
| 独立な合成対照8 | 確認用期待値と4件一致 | 候補2、判読不能4、欠落2 | 各8件とも一致 |

公開例に誤確定の観測はない。合成38件は更新日を除く19件に別日を足し、順序を2通りにした。正解を保留とした場合に有効な片側だけを示す件数が38→0。日時の捏造や過去の別会議が実際に混ざる頻度は測れない。合成では絵文字、結合文字、CRLFも位置の計算に含めた。別途、[E6](reliability.py)の単一会議4件（jaalias、enalias、jahidden、enhidden）でも確認用APIは別名の候補2件の値と位置を復元し、隠れた矛盾2件を保留した。対象の選別が必要な previous と two はこの4件から除外した。

**比較対象を日付だけに固定。** 同一のUTF-8 JSON Lines、全件1要求1ページ、予算1、モデル・ネットワークなし。公開4,225バイト、合成15,763バイト。各群の入力と回答列は各1 MiB以内。比較用子プロセスの期限は20秒、rg単体は10秒。TextFSMはページごとに Reset、接頭辞と値をRecordし行と再照合。rgは1群1プロセスで `--no-config -j1 --json -n`、LFで区切りページを復元。両者の行と位置は公開19件、合成110件で一致。両方に同じPythonの暦・曜日検査、重複除去、矛盾・欠落判定を実装した。OSS単体の機能と混同しない。入力はあらかじめ有効なものに限定し、Swiftだけが内部でもv1の要求全体を検査する。OSSでは不正な通信、全改行、入力権限やページ集合を検証できるとはしていない。

### 1群あたりの経過時間（ミリ秒）

| 方式 | 公開20件 起動込み中央値 | 公開20件 定常 p50 / p95 | 合成60件 起動込み中央値 | 合成60件 定常 p50 / p95 |
| --- | ---: | ---: | ---: | ---: |
| Swift 確認用API | 20.648 | 5.877 / 9.976 | 50.323 | 62.532 / 151.709 |
| TextFSM＋Python | 585.608 | 1.212 / 46.812 | 637.128 | 3.163 / 13.611 |
| ripgrep＋Python | 486.907 | 12.809 / 21.058 | 384.514 | 14.826 / 27.290 |

macOS arm64、Swift 6.4.4（最適化あり）、Python 3.13.5。実行順を循環し各方式を先頭に1回ずつ置いた。起動込みは別プロセスで1群を1回ずつ処理する3回の中央値で、読込み、テンプレート準備、プロセス終了、入出力を含む。定常は別の3プロセスでそれぞれ初回1群を除外し10群ずつ、昇順15・29番目。メモリ上の入力バイト列の分割・復号から回答列のJSON化まで。rgは定常にも毎回の起動を含む。全回答を読み戻し、時間外に採点した。資料選別、手で決めた規則の作成、ビルドと取得は共通で計時外。v1と確認を連続で実行した時間、電力、RSSは未測定。

TextFSM構成の定常中央値が両群で小さかった。Swift合成の定常中央値は起動込みを超えており、別時点の共用Macの負荷差を排除できない。これらを差し引いた初期化費や一般的な優位は推定しない。次は未使用の発行元、誤った曜日、複数会議、表変換の欠落を含め、同一の要求検査と実行環境で再計測する。採否は[ロードマップ](../docs/roadmap.md#date-review)に記す。

## 再現

[検査依存](../requirements-dev.txt)が使える環境で、[E7と同じwheelと実行版](standalone.md#replay)を用意する。変更前CLIを検証開始時に `$d/before` に別保存した。再現時は保存済みの旧CLIの絶対パスを `BEFORE` に指定する。旧CLIがないときは明示的に `BEFORE=current` とする。現行CLIを両方に渡すためv1と確認用APIの比較だけを再現でき、変更前後の証拠にはならない。

```sh
set -eu
: "${WHEEL:?TextFSM wheel}" "${RG:?ripgrep 15.1.0}" "${BEFORE:?baseline CLI}"
export WHEEL RG BEFORE
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" bash -eu -o pipefail -c '
  d="$VERIFY_TMP/tmp"
  export HOME="$d/home" XDG_CACHE_HOME="$d/cache" XDG_CONFIG_HOME="$d/config" CLANG_MODULE_CACHE_PATH="$d/clang"
  mkdir -p "$HOME" "$XDG_CACHE_HOME"
  swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$d/build" --cache-path "$d/cache"
  swift build -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$d/build" --cache-path "$d/cache" --product mochiwaza
  cli="$d/build/release/mochiwaza"
  if [ "$BEFORE" = current ]; then BEFORE="$cli"; fi
  python3 -B script/products/contracts.py
  python3 -B verify.py "$cli"
  python3 -B -m unittest scripts.test_cli
  for name in DateProbe ExchangeProbe; do
    swiftc -j 1 -O -whole-module-optimization -swift-version 6 -parse-as-library -module-cache-path "$d/probe-cache" Sources/Mochiwaza/*.swift "research/$name.swift" -o "$d/$name"
  done
  python3 -B -m research.public_meetings "$BEFORE" "$cli" "$d/DateProbe" "$WHEEL" "$RG" > "$VERIFY_LOGS/paired-8.json"
  python3 -B -m research.reliability "$cli" "$d/ExchangeProbe" > "$VERIFY_LOGS/paired6.json"
  python3 -B -m research.compare "$cli" "$WHEEL" "$RG" > "$VERIFY_LOGS/comparison7.json"
  python3 -B scripts/check.py
'
```

実行時はSwiftPMの native 指定に非推奨警告。最初はSwiftPMのリンク経由で同じモジュールキャッシュを二重参照したため、上記では別キャッシュを使用。Swiftの追加試験で定数への代入を修正し、最終15件成功。生成照合、適合12件、通信11件、CLI境界3件、交換で不正528件拒否、E7の候補544行を再確認。既存の Lean 検査の対象となるv1規則は不変。Lean処理系はなく追加APIの形式証明も行っていない。CI・ホスト・外部操作は対象外。

検証領域は `/Volumes/Satechi/Codex/Verify/v-6727bbf338524c6b`。保存先は `/Volumes/Satechi/Codex/Research/mochiwaza-e8-v-6727bbf338524c6b/results/`。計時配列（ns）と集計は `paired-8.json`、再検査は `aliases.json`、`paired6.json`、`comparison7.json`、版・検査・ハッシュは `checks.json`。既存結果の上書きはしない。
