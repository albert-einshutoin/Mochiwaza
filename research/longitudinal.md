# E9　会議履歴と見出しの復元

2026-12-31 JST · [設計](../docs/design.md#e9) · [判定条件](../docs/roadmap.md#e9) · [入力](meeting-history.jsonl) · [抽出器](meeting_history.py) · [再生器](longitudinal.py)

## 何を完了と数えたか

| 記録 | 期間と観測 | 限界 |
| --- | --- | --- |
| [米連邦準備制度の会合・声明・議事要旨](https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm) | 2021年1月26日から2026年12月30日の公表までの定例2日会合48件。最終日から議事要旨公表まで19日が1件、20日が2件、21日が45件。中央値21日。2026年12月15日時点を再生すると47/48件が公表済み。12月9日分は21日後の12月30日公表で最終48/48件。 | 公表は外部の事実。完了時刻は日まで。公表後の一覧を日付で打ち切った再構成で、当時の画面や障害発生率は分からない。公式説明は通常3週間。実際の公表日を用いた。 |
| [Pennine Care NHS 理事会日程](https://www.penninecare.nhs.uk/boardmeetings) | 2024年2月7日から2026年11月4日まで23行。取得時点で議事録リンクあり22、なし1。予定表だけの2027年は除外。 | リンクなしは不明。中止・未完了・未受領と推定しない。リンク先の本文、開催実績や掲載日は検査していない。 |

**資料と正解の分離。** 公開HTMLは読取りだけで、保存した特徴は日付・時刻・列名・掲載有無。発行元の異なる2系列を混ぜて業務完結率を算出しない。米国は年見出しと月・日の範囲から最終日を導出し、声明と議事要旨それぞれのリンク識別日と照合した。同じページ上の別記載であり独立機関の監査ではない。英国は実際の表の先頭2列を見出しごと取得し、曜日と議題リンクの表示日・月も照合。英国の年は表から取った。

**比較単位。** 抽出器にとっての完了は、単一会議の要求でISO日付、原文、ページ、スカラー半開区間がすべて正しいこと。根拠位置は渡した文字列の位置。ホストの選択を模した前処理で英国は表の各行に列名を付けた。米国の元ページは月別の区画で、`Meeting date` と `Released` は比較器が生成した列名。後者は打切日までの公表日だけを記載。実際の複数会議から対象を自動選択した試験には数えない。米国の47件と英国の22件は、それぞれ日付抽出と外部の公表・掲載が両立した件数でもある。残り2件の日付も抽出できたが、公表済みとはしていない。

## 同じ入力での結果

[Swiftの確認](../Sources/Mochiwaza/MeetingExtraction.swift)と [Google TextFSM](https://github.com/google/textfsm/wiki/TextFSM) 2.1.2 を実行。前回と同じ[配布物のハッシュ](textfsm_wheel.py)を照合。TextFSMには対象2形式の列順に合わせたテンプレートを用意し、Pythonの独立した暦・曜日検査、行数検査、位置復元、矛盾の集計を加えた。生のTextFSMにはこれらの判定はない。Swiftは入力の識別子・スキーマ・全ページの予算も内部検査する。どの方式にも同じ有効な要求だけを渡した。通信の耐性をOSSに帰属させない。

| 71件ずつの同一入力 | v1単独 | E8の追加確認 | E9の追加確認 | TextFSM＋補助処理 |
| --- | ---: | ---: | ---: | ---: |
| 1行に連結した明示ラベルで日付・位置が正しい | 0 | 71 | 71 | 71 |
| 見出し行と値行をタブで分けた表で日付・位置が正しい | 0 | 0 | 71 | 71 |
| 合成で値行を切断、判読不能で保留 | 0 | 71 | 71 | 71 |
| 合成で同じ値行を二重化、判読不能で保留 | 0 | 71 | 71 | 71 |
| 合成で通常行に別のISO日付を前置、矛盾で保留 | 0 | 0 | 71 | 71 |
| 合成で表に異なる日を追加、矛盾で保留 | 0 | 0 | 71 | 71 |
| 別プロセスで完全な表を再提示して日付と位置を復元 | 対象外 | 0 | 71 | 71 |

v1単独は通常行を加えた71件だけで日付を返し、確認用途では片側の誤確定になる。残りは欠落。v1契約の適合性とは別の指標である。E8では表を読めず、矛盾も判読不能になった。E9とTextFSM構成は合成284件で誤候補0、正規の表で過剰保留0。合成の途切れは内容の欠落で、通信切断や永続キューの復旧ではない。同一範囲・版の完全な原文を再提示できるという条件がある。交換応答の中断は[別のCLI試験](../scripts/test_cli.py)で検査する。権限・承認の判断、送信、実際の長期自動運転は行っていないため、誤許可、本人の確認時間、業務自動完結率は測れない。

### 時間・CPU・メモリ・容量

macOS arm64、Swift 6.4.4の最適化ビルド、Python 3.13.5。ローカル、1ジョブ、同じ入力順、1要求1ページ予算1。本文はJSON Linesで通常行14,689バイト、表16,059バイト。各群の入出力とも1 MiB以内。両成功方式の表の回答列は各4,334バイト。前処理と事実照合、コンパイル、配布物取得は共通で除外。各子プロセスの上限30秒。実行順を循環し各方式を先頭に1回ずつ、毎回11群の全回答を読み戻した。

| 71件1群 | 定常 p50 / p95（ms） | 起動込み経過 / CPU（µs／正解1件） | 最大RSS（バイト） |
| --- | ---: | ---: | ---: |
| 連結 E8 | 41.918 / 89.656 | 628.5 / 236.0 | 8,634,368 |
| 連結 E9 | 2.984 / 4.027 | 139.6 / 50.8 | 8,011,776 |
| 連結 TextFSM構成 | 2.247 / 63.237 | 899.4 / 314.8 | 32,931,840 |
| 表 E8 | 31.736 / 113.365 | 正解0件のため算出不能 | 7,962,624 |
| 表 E9 | 1.559 / 3.327 | 46.5 / 39.1 | 8,060,928 |
| 表 TextFSM構成 | 4.868 / 54.007 | 768.6 / 305.7 | 33,193,984 |

定常は復号から結果JSON化まで。初回を各1群除き30点の昇順15・29番目。起動込みは毎回の準備・終了、テンプレートの照合・構築、JSON転送込みで、3回の経過合計と待機済み子プロセスのユーザー＋システムCPU合計を正解数×33で割った。RSSはmacOSの `/usr/bin/time -lp` の最大。共有機の負荷と周波数は固定していない。別の2方式再生（20点）の表中央値はE9が2.449 ms、TextFSM構成が5.762 ms。連結の中央値は2.461 / 3.660 msで順位が入れ替わった。常時の優位は判定しない。

最初の表対応版は71件を復元したが表の定常中央値118.580 ms。列名まで毎回日付として検査し、英語を正規表現で照合していた。列名の先行識別と空要素を捨てない英語の分割、検査済みの完全一致に限定した省略を採用。16列を超える行の末尾の日付を見落とし、先の通常行を確定する反例も修正。最初の版は別時点の診断値で、単一変更の速度効果を推定しない。release CLIは367,560→387,496バイト。TextFSMのwheelは44,578バイトで、Python本体と補助処理を含まない。料金を発生させるAPI・クラウド計算は0件。外部API従量料金は0円。電力、端末償却、人件費、統合先の費用は未測定で、総費用や投資回収率は算出しない。

## 実OCRの結果

[前回のデータ](public-meetings.json)の英国HS2取締役会議事録 hs1〜hs5 の公開PDFをハッシュで固定。[PDFKitの描画とVision](HeadingOCR.m)は1ページ目で「Meeting date」のラベルだけを検索し、同じ高さの横帯を1倍・2倍で描画する。値は認識器に与えず、検索に使った文字層で欠落を補わない。画像の保存・撮影はしない。文字層のないスキャンでの行の発見は未検証。

- [Apple Vision](https://developer.apple.com/documentation/vision/vnrecognizetextrequest) は英語・補正なし。Swift版が認識時に異常終了し、Objective-Cで4構成を独立実行。両解像度とも fast は配列範囲エラーで異常終了、accurate は60.65秒と88.80秒の後にエラーコード1。先頭資料で中止したため精度を0点とせず比較不能とした。環境依存性を切り分けられていない。
- [tesserocr 2.13.0](https://pypi.org/project/tesserocr/2.13.0/) 内の Tesseract 5.5.4 と [tessdata_fast 4.1.0](https://github.com/tesseract-ocr/tessdata_fast/tree/4.1.0) の英語モデルを隔離利用。単一ブロック（PSM 6）・単一行（PSM 7）の[レイアウト指定](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)を同じ画素に適用した。[実行器](ocr_replay.py)は1群5件の先頭・末尾の空白を除いた行全体、日付とスカラー範囲を確認。文字層・転記からOCR失敗を修正しなかった。

| 画素 | PSM 6、7それぞれの行完全一致・正しい候補 | 誤候補 | 5件の認識時間合計（6 / 7） |
| --- | --- | --- | --- |
| 1倍、264,960バイト | 各3/5 | 各0 | 95.4 / 109.8 ms |
| 2倍、1,059,840バイト | 各5/5 | 各0 | 97.5 / 242.6 ms |

1倍で失敗したhs3・hs5は2倍でどちらも回復。E8とE9とも同じ成績。各設定1群の認識時間で、別計測の描画・初期化は除いた。モデル4,113,088バイト、wheel 3,632,270バイト。2倍描画を検証用に採用。5件だけでは実運用の再試行条件を決められず、文書変換・OCRの自動起動は製品に組み込まない。
## 再現

[検査依存](../requirements-dev.txt)を解決した環境で、[E7のwheel](standalone.md#replay)への絶対パスを `WHEEL` で渡す。既定では[固定特徴](meeting-history.jsonl)だけを使用。公開ページの再照合にはBeautiful Soup 4を使用。原本の更新は別の標本として扱う。作業コピー、第三者のソースや秘密を検証先に置かない。

```sh
set -eu
: "${WHEEL:?TextFSM wheel}"
export WHEEL
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" bash -eu -o pipefail -c '
  d="$VERIFY_TMP/tmp"
  export HOME="$d/home" XDG_CACHE_HOME="$d/cache" XDG_CONFIG_HOME="$d/config" CLANG_MODULE_CACHE_PATH="$d/clang"
  mkdir -p "$HOME" "$XDG_CACHE_HOME"
  swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$d/build" --cache-path "$d/cache"
  swift build -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$d/build" --cache-path "$d/cache" --product mochiwaza
  cli="$d/build/release/mochiwaza"
  swiftc -j 1 -swift-version 6 -typecheck -module-cache-path "$d/probe-cache" Sources/Mochiwaza/{ProductWire,MeetingExtraction,MeetingExtractionContract}.swift
  for name in DateProbe ExchangeProbe; do
    swiftc -j 1 -O -whole-module-optimization -swift-version 6 -parse-as-library -module-cache-path "$d/probe-cache" Sources/Mochiwaza/*.swift "research/$name.swift" -o "$d/$name"
  done
  python3 -B script/products/contracts.py
  python3 -B verify.py "$cli"
  python3 -B -m unittest scripts.test_cli
  python3 -B -m research.reliability "$cli" "$d/ExchangeProbe" > "$VERIFY_LOGS/reliability.json"
  python3 -B -m research.longitudinal calendar "$d/DateProbe"
  python3 -B -m research.longitudinal current "$cli" "$d/DateProbe" "$WHEEL" > "$VERIFY_LOGS/current.json"
  python3 -B scripts/check.py
'
```

変更前の同じビルドでCLIとDateProbeを別保存した場合は、上の `current` の行を `python3 -B -m research.longitudinal "$OLD_CLI" "$cli" "$OLD_PROBE" "$d/DateProbe" "$WHEEL" > "$VERIFY_LOGS/long.json"` に替える。旧版がない場合は2方式だけを比較し、前後差を記録しない。最初の3方式測定後にこの2方式入口を追加し、同じ正解数と保留件数を確認した。

**任意の原本・OCR再検査。** 上の環境内で[公開URL](meeting_history.py)のHTMLを `$d/fed`、`$d/nhs` として取得すれば `python3 -B -m research.meeting_history "$d" | cmp - research/meeting-history.jsonl` で照合できる。OCRは[データ](public-meetings.json)の hs1〜hs5 をそれぞれ `$d/hs1` 〜 `$d/hs5` とする。固定した[英語モデル](https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/eng.traineddata)を `$d/eng.traineddata`、[Mac用wheel](https://files.pythonhosted.org/packages/07/ca/2108ae8a173048080bf0e282d72c94faa58e81466320757b3988b1272981/tesserocr-2.13.0-cp313-cp313-macosx_15_0_arm64.whl)を `$d/ocr.whl` とし、同じ検証環境内で実行する。macOS 15以降 arm64、CPython 3.13用の検証依存で、製品には不要。

```sh
printf '%s  %s\n' 99ab3cca8197b15a5bea31bd1bcabf60577f7ec5252c20b0a7eb7ffbcd72a1c3 "$d/ocr.whl" 7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2 "$d/eng.traineddata" | shasum -a 256 -c -
unzip -q "$d/ocr.whl" 'tesserocr/*' -d "$d/tess"
clang -fobjc-arc -O2 -fmodules-cache-path="$d/clang" -framework Vision -framework PDFKit -framework Foundation -framework CoreGraphics research/HeadingOCR.m -o "$d/ocr-native"
export OMP_THREAD_LIMIT=1 PYTHONPATH="$d/tess:${PYTHONPATH-}"
python3 -B -m research.ocr_replay "$d" "$d/DateProbe" > "$VERIFY_LOGS/ocr9.json"
```

Visionの失敗記録は `VECLIB_MAXIMUM_THREADS=1 /usr/bin/time -lp "$d/ocr-native" 2 accurate "$d"/hs{1..5}` の倍率を1・2、モードをaccurate・fastに変え、各回を別プロセスで90秒上限にしたもの。再現対象はエラー調査に限る。

## 検査と引渡し

Swift 18件、生成契約、適合12件、通信11件、CLI境界3件、交換不正528件の拒否、E8の80件、2024年366日×正しい4書式・誤曜日1書式の1,830件を確認。履歴再生426要求とE8の80要求でv1の全応答が変更前と一致。ホストの取込3 Swiftファイルだけでも型検査した。SwiftPMのnative指定には非推奨警告。従来のv1集約規則は不変で、Leanの処理系はなく追加確認を形式証明していない。CI・Suisuiの統合試験は単体結果に含まない。

[取込対象](standalone.md#suisui-に渡す変更)の変更は [MeetingExtraction.swift](../Sources/Mochiwaza/MeetingExtraction.swift) のみ。SHA-256は `ced609fec1f0d7ff8ed8da501426601ffc1aed538cf1410eaebc233cb7b8b38d`、E7と同じ順序・長さ接頭辞で5ファイル連結 `f1aed8ca53075c40cb5cc721985294ebd6fe414bd7c9266d607a73ad8743d261`。

検証用領域は `/Volumes/Satechi/Codex/Verify/v-511582bf796a4348`、集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e9-v-511582bf796a4348/results/`。最初の表対応版は first-table.json、3方式は long.json、旧版なしの再測定は current.json、OCRは ocr8.json と ocr9.json、交換は reliability.json、検査・環境・失敗は regression.json と checks.json に分離。
