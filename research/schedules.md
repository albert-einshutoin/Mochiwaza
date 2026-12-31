# E10　会期日程の画像と根拠

[E11の追加検査](vertical-days.md)で51号の1日と12日を復元した。以下のOCR結果はE10時点の記録。

2026-12-31 JST · [設計](../docs/design.md#e10) · [次の条件](../docs/roadmap.md#e10) · [OCR](schedule_ocr.py) · [採点とSHA-256](schedule_eval.py) · [追加確認](schedule_review.py)

## 評価の分離

[前回](longitudinal.md)は英語PDFの文字層で日付欄を特定できた。今回は手元のMacで実際にTesseractを動かした。横書きは文字層のない公開JPEG全体、縦書きは指定済みの会期日程部分を画像で渡した。調整は規則と分割設定のみ。モデルの追加学習なし。掲載予定の読み取りが目的で、実際の開催・受領・長期業務の結果は測っていない。

| 段階 | 鹿児島市議会の横書き表 | 笛吹市議会だよりの縦書き |
| --- | --- | --- |
| 調整 | [2025年9月](https://kgohara.hateblo.jp/entry/20250902) [sep.jpg](https://cdn-ak.f.st-hatena.com/images/fotolife/i/igohara/20250903/20250903053655.jpg) | [50号2頁 vert.pdf](https://www.komei.or.jp/km/fuefuki-nakagawa-hideya/files/2018/01/1ef4c9702b0405ad4ce6caaabf07cda6.pdf#page=2) |
| 初回評価 | [2025年12月](https://kgohara.hateblo.jp/entry/20251202) [dec.jpg](https://cdn-ak.f.st-hatena.com/images/fotolife/i/igohara/20251202/20251202050718.jpg)、[2024年12月](https://kgohara.hateblo.jp/entry/20241127) [hold.jpg](https://cdn-ak.f.st-hatena.com/images/fotolife/i/igohara/20241201/20241201190259.jpg) | [49号7頁 held.pdf](https://www.komei.or.jp/km/fuefuki-nakagawa-hideya/files/2018/01/a53853533a3d28147851c12526df9207.pdf#page=7) |
| 修正後の最終評価 | [2024年6月](https://kgohara.hateblo.jp/entry/20240605) [june.jpg](https://cdn-ak.f.st-hatena.com/images/fotolife/i/igohara/20240605/20240605165416.jpg)、[2026年12月変更後](https://kgohara.hateblo.jp/entry/20261203) [change.jpg](https://cdn-ak.f.st-hatena.com/images/fotolife/i/igohara/20261205/20261205110659.jpg) | [51号3頁 jp.pdf](https://www.komei.or.jp/km/fuefuki-nakagawa-hideya/files/2018/01/6d42eaeffb0d80f40ec9dd6efc7d3c6b.pdf#page=3) |

PDFKitの対象ページ文字数は50号0、49号783、51号1,300。別号の2件は文字層付きで画素入力だけを比較した。51号では掲載ページの指定に見出し検索も使用。自動的に資料全体から表を探す試験は含めない。非日程の対照は[国立公文書館の縦書き資料](https://www.archives.go.jp/owning/mini_img/3-4.html)の [vert.jpg](https://www.archives.go.jp/owning/mini_img/3-4.jpg)。全縦書き方式で日候補0件。

初回の処理を固定してから評価画像を開き、目視で点を決め、OCRを実行した。失敗を調べた初回資料は以後調整扱い。横書きと縦書きでそれぞれ修正を固定してから新しい別会期の画像を採点した。各方式とも同じ元画像、同じ領域、単一ジョブ、同じ抽出対象。正解一覧はOCRに渡さない。評価者は実装者と同じで、同一系列の別号に限る。未使用の発行元への一般化は未検証。

## 横書きの日欄、空欄、結合

5列の罫線を画素の投影から求め、行内で消える縦罫線から横結合を記録。備考は認識しない。月、日、曜、日程を同じ枠で切り出す。結合範囲は分割せず本文を補わない。64行、長辺3,000画素、400万画素まで。線不足や判定できない境界は未解決。Tesseractの[標準分割](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)を共通のセル切出し付きで比較した。E9の英語用処理から2倍とPSM 6・7の設定を移し、日本語モデルに替えた。E9単体や他社製品全体の得点としては扱わない。

初回2枚で2倍PSM 6は日36/36、空欄20/50。3倍、コントラスト補正、余白、日欄PSM 7、日程PSM 6の `cells` は空欄50/50になったが、日33/36に低下した。そこで2倍PSM 6に空欄検査だけを加えた。内側3画素を除いた濃度120未満の画素数が5以下なら空欄としてOCRを省略する。初回分の再検査は日36/36、空欄50/50。白紙判定で薄い字を落とす可能性がある。

**最終評価**　下表は初回分を除外した2枚。日欄には休日・休会も含む。単位は日付の「日」の数字で、年月日全体ではない。空欄は月33、日程15。時間は画像1件あたりの平均ミリ秒。

| 方式 | 日と位置 /35 | 正しく空欄 /48 | 本会議 /11 | 10日の2会議 | 実時間 / CPU |
| --- | ---: | ---: | ---: | --- | ---: |
| 2倍 PSM 6 | 35 | 21 | 11 | 両方 | 248.02 / 239.30 |
| 2倍 PSM 7 | 35 | 9 | 10 | 不一致 | 538.67 / 517.16 |
| 3倍 cells | 33 | 48 | 11 | 両方 | 243.54 / 224.00 |
| 2倍 blank-aware | 35 | 48 | 11 | 両方 | 213.13 / 188.15 |

全方式で余分な日・本会議、非空の日程の空欄化は各0件。明示月2件、各表末尾の横結合2組ずつは一致。改訂後10日は「本会議」と「常任委員会」の順まで空白を除いて照合。日程欄全文や結合セル内の文意、縦結合、どの会議を指すかの自動判定は対象外。調整資料の18日にも別の2会議がある。

## 縦書きの数字と単位

右から左に列を分けた共通入力で、縦書きモデル `jpn_vert` のPSM 5と、数字を英語モデルの数字限定PSM 7、直後の単位を日本語PSM 6で読む `glyphs` を実行。後者は数字の平均信頼度50以上で単位が「日」の場合だけ日欄を記録する。推定確率としては校正していない。列64、列あたり24塊まで。範囲表記は印刷された両端だけを数える。

- 調整用の文字層なし50号はPSM 5で12件中4件が数字と列で一致し、その中で枠に対象が1個だけ入るものは1件。余計な出力2件。glyphsは12件一致、余計な出力0件。
- 初回49号は3/7から5/7へ。13日と19日が「月」に接触して1塊になった。高さ30画素以上かつ次の塊の1.7〜2.3倍なら下半分を検査する `pairs` を追加し、同じ49号は7/7。これは調整後の再検査。
- **最終51号** はPSM 5が3/7で余分2件、glyphsとpairsはいずれも5/7で余分0件。一致した各枠は対象を1個に絞れた。1日は数字を読めず、12日は「2」で信頼度0のため保留。PSM 5が読んだ1日も提案方式で失っている。規則を継ぎ合わせて正解を増やすことはしない。実時間 / CPUは順に404.27 / 376.84、412.61 / 372.48、342.99 / 335.87 ms。接触文字分割は比較用に残し、自動採用を見送る。

## 原本位置と処理費

[認識器](schedule_ocr.py)の出力は全件 `reviewOnly`。原本SHA-256、ページ、描画のハッシュを[採点器](schedule_eval.py)が関連付ける。枠は左上原点の半開区間。JPEGは元画素、PDFは144 dpiで描いたページの座標へ切出しの縦オフセットを加算する。文字位置は各OCR出力を改行で連結した文字列の0起点Unicodeスカラー半開区間。OCR出力の再抽出、数字の一致、1対1で手動の点を含むこと、枠に別の日の点が入らないことを順に検査する。文字輪郭の完全一致やPDF文字列の位置は保証しない。空の月を補わず、1行の日付・会議から1件を勝手に選ばない。

macOS 27.0 arm64、CPython 3.13.5、NumPy 2.3.1、Pillow 11.3.0、Tesseract 5.5.4、Poppler 26.11.0。各画像で方式を正順と逆順に1回ずつ実行し、文字列ハッシュ・位置・採点の一致を確認。時間は画像復号後から、モデル初期化、領域処理、OCRと文字位置生成を含む。同じプロセス内の計測で、取得・PDF描画・採点・Swiftは除く。最終横書きPSM 6と空欄検査付きの実時間範囲は224.4〜270.8 / 167.2〜264.3 ms。4測定ずつで共有負荷もあり、速度優位は断定しない。モデル容量は日本語2,471,260、縦書き3,037,480、英語4,113,088バイト。課金API、Vision、長期稼働費、確認時間の比較は行っていない。

## Swiftの追加確認と統合

[検査用変換](schedule_review.py)で横書き5枚の月・日・曜・日程列をタブ区切りに整形。備考本文を空にした。識別用の日を挿入した行は合成。変換後の位置を原本の位置として返さない。

| 入力 | v1 | E9の追加確認 | E10の追加確認 |
| --- | --- | --- | --- |
| 日程表のみ5件 | missing | missing | unreadable |
| 無関係なISO日を前置5件 | candidate | candidate | unreadable |
| 通常行に異なる2日を追記5件 | conflict | conflict | conflict |
| 既知の開催日列に別日、他列が月と日1件 | candidate | conflict | conflict |

初版では日程表らしい行を読み飛ばし、最後の1件をunreadableにした。保留フラグを立てても日付列を検査し続けるよう修正。[回帰試験](../Tests/MochiwazaTests/MeetingDateReviewTests.swift)には空白入り見出し、欠けた月日、別ページ、混在拒否、似た語も含めた。E8の80件とE9の426件は旧・新とも期待値と一致。これらは公開資料由来と合成を含む。

Swift 6.4.4のrelease試験19件、ビルド、取込3ファイルの型検査、生成契約、適合12件、通信11件、CLI境界3件、暦1,830件、E6の不正応答528件拒否と正常128件を確認。意味上の対象選択8例は別。既知のv1の見落としを解消したとは扱わない。native指定に非推奨警告。CI、ホスト統合、実運用の検証は含めない。

**E10初回の記録**　[取込対象5ファイル](standalone.md#suisui-に渡す変更)の変更は [MeetingExtraction.swift](../Sources/Mochiwaza/MeetingExtraction.swift) だけ。修正前のSHA-256は `3e3119acd18936837859dc13c3b314ba0bdeaf8821c4f7711e8d0a3f6b3a3100`。同順序・長さ付き連結は `14966b0172565ea261e955609287326859d4029a868f83bcdc1acaeadafe6613`。ホストは追加確認の保留でv1の日付をそのまま採らず、未知の表や複数会議では範囲を再確認する。画像やOCR依存は取込対象外。

<a id="mixed-header"></a>
## E10追加検査　日程と開催日が同じ見出し行にある場合

上の最終行はデータ行に月・日という文字がある例。見出し行に共存する場合は検査できていなかった。`Date:2025-09-02\n開催日\t月\t日\n2025-09-03\t9\t3` は初回版で `unreadable` を再現。通常表の列名検査が月・日を拒否していた。日程表の保留を維持したまま、全列が既知で役割が一意のときだけ明示日付列を追うようにした。例は `conflict` に変わった。9と3を合成した判定は行わない。

**合成対比較**　[DateProbe](DateProbe.swift)に同じ1ページ要求を渡した。明示列は「開催日」「Meeting date」「Meeting Date」の3種。日程の組は「月・日」「月日・曜」「年 月 日・日程」「曜日・会議日程」「曜・日　程」。3列の順列6通りで各90件。直後の同幅行に2025-09-03を置き、通常行に2025-09-02を前置した90件だけが保留から矛盾になった。明示列を同日に変更、通常行を削除、末尾に未知列・別の明示列・日程の先頭列の重複をそれぞれ追加した5群450件は全件保留。v1は通常行がある450件でその日を返し、単独90件で欠落。追加確認の対象範囲でのみ改善した。

**検査**　下記と同じ専用領域の環境で `swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$d/build" --cache-path "$d/cache"` を実行。[該当試験](../Tests/MochiwazaTests/MeetingDateReviewTests.swift)は `--filter testScheduleWithOneExplicitDateColumnOnlyContributesConflicts` で選択できる。Swift全20件、releaseビルド、取込3ファイルの型検査、生成契約、適合12件、通信11件、CLI境界3件、E6交換664件、暦1,830件を確認。E8・E9の506件も両版で期待通り。今回の変更は追加確認だけでOCR再測定は含まない。

**修正後の取込値**　変更はMeetingExtraction.swiftのみ。SHA-256は `08a95b776977d3e8010c27e2164c0e267c9af10245fde4d4502dc834213f1582`、5ファイル連結は `1e5da7fee59b871ff717370c936071926328551cdfae12a39a540c3a10ce13b9`。集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e10-p2-v-03c143b92ca24987/results/comparison.json`。初回の再読検査でPythonのタプルとJSONの配列を比較したため、JSON化して再実行し保存済みの文字列・値ともに一致した。

## 再現

このMacでは空きを確認し、リポジトリ直下で次の手順を使う。公開資料だけを上表のファイル名で用意する。画像はリポジトリに含めない。モデルは[tessdata_fast 4.1.0](https://github.com/tesseract-ocr/tessdata_fast/tree/4.1.0)の `jpn`、`jpn_vert`、`eng`。[Mac向けtesserocr 2.13.0](https://files.pythonhosted.org/packages/07/ca/2108ae8a173048080bf0e282d72c94faa58e81466320757b3988b1272981/tesserocr-2.13.0-cp313-cp313-macosx_15_0_arm64.whl)と上記のPython環境は検証専用。署名済み製品への同梱なし。

```bash
df -h /Volumes/Satechi
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
# verify-tmp run 内で公開資料、各 .traineddata と ocr.whl を "$V/tmp" へ取得する。
~/.local/bin/verify-tmp run "$V" bash -eu -o pipefail -s <<'RUN'
d="$VERIFY_TMP/tmp"
export OMP_THREAD_LIMIT=1 VECLIB_MAXIMUM_THREADS=1 OPENBLAS_NUM_THREADS=1
export PYTHONPATH="$d/tess:$HOME/.local/lib/python3.13/site-packages"
export HOME="$d/home" XDG_CACHE_HOME="$d/cache" XDG_CONFIG_HOME="$d/config" CLANG_MODULE_CACHE_PATH="$d/clang"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
printf '%s  %s\n' 99ab3cca8197b15a5bea31bd1bcabf60577f7ec5252c20b0a7eb7ffbcd72a1c3 "$d/ocr.whl" | shasum -a 256 -c -
unzip -q "$d/ocr.whl" 'tesserocr/*' -d "$d/tess"
pdftoppm -f 2 -l 2 -r 144 -singlefile -png -y 1220 -H 464 "$d/vert.pdf" "$d/vertical"
pdftoppm -f 7 -l 7 -r 144 -singlefile -png -y 1120 -H 564 "$d/held.pdf" "$d/held"
pdftoppm -f 3 -l 3 -r 144 -singlefile -png -y 58 -H 505 "$d/jp.pdf" "$d/third"
python3 -B -m research.schedule_eval "$d" > "$VERIFY_LOGS/paired.json"
swift build -c release --jobs 1 --disable-automatic-resolution --scratch-path "$d/build" --cache-path "$d/cache" --product mochiwaza
swiftc -j 1 -O -whole-module-optimization -swift-version 6 -parse-as-library -module-cache-path "$d/probe-cache" Sources/Mochiwaza/*.swift research/DateProbe.swift -o "$d/dates"
python3 -B -m research.schedule_review "$d" "$d/build/release/mochiwaza" "$d/dates"
RUN
```

評価器は原本・描画・モデルの照合値が異なると停止する。前版の比較には変更前の[E9](longitudinal.md)で同じDateProbeをビルドした実行ファイルを最終コマンドの末尾に追加する。旧版なしでは現行の期待値とv1だけを確認する。白紙、サイズ・領域、スカラー範囲、別日の点の混入も検査する。単体・契約の実行方法は[E9の再現手順](longitudinal.md)と同じ。

実測保存先は `/Volumes/Satechi/Codex/Research/mochiwaza-e10-v-20880a1f77a441dc/results/`。manifest.jsonに原本・処理の識別値、first.json、second.json、paired.jsonに各段階の位置・計測・採点、review.jsonに追加確認の前後を保存した。原資料とOCR全文は含めず、原本と同じ環境から再生成して文字列ハッシュを照合する。検証領域は `v-20880a1f77a441dc`。
