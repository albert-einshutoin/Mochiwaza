# Mochiwaza 参考資料（Agents）

[概要](../README.md) · [v1 契約](contract.md) · [設計](design.md) · [ロードマップ](roadmap.md) · [参考資料](references.md)

2026-12-30（JST）調査。会議資料の抽出器を交換しても、**どの欄から何を読み、何が食い違い、どこへ戻れば確かめられるか**を検証できるようにする。資料の選択理由・許可はホストが記録し、文案の採否は別に測る。

既存11件を O1–O5、L1–L3、T1–T3 で追跡する。採用は設計原則への採用、限定採用は記した範囲のみ、不採用は今回の技能から除外、保留は追加証拠が必要なもの。外部製品の導入や優位性を意味しない。[現行](contract.md)は選択済みページテキストに対する規則抽出。矛盾の実測は [E1・E2](#e1)、言語と走査方式は [E3](#e3)、応答までの比較と機械検査は [E4](#e4)、実装への反映は [E5](#e5)、将来の判定は[ロードマップ](roadmap.md)に分けた。

## OSS

固定版のソースを読んだ。O1–O5 の各版のコードは MIT。重み・学習資料・依存物の再配布条件は別途確認する。これら5製品や ALCE のモデルは実行していない。

| ID・固定版と実装 | 判断と理由 | 同じ入力で何を比べるか |
| --- | --- | --- |
| O1 [Docling](https://github.com/docling-project/docling) [v2.31.0 StandardPdfPipeline.__init__](https://github.com/docling-project/docling/blob/v2.31.0/docling/pipeline/standard_pdf_pipeline.py#L63-L91)・[TableStructureModel.__call__](https://github.com/docling-project/docling/blob/v2.31.0/docling/models/table_structure_model.py#L222-L273) | **限定採用**。前処理、OCR、配置、表、ページ組立を分ける。表は予測セルと文字を対応付ける経路と、矩形から文字を取る経路があり、境界誤りで隣の値を拾う。変換器はホスト側の比較対象に留める。 | 同一PDF・同一抽出規則で標準変換、文字層のみ、必要ページだけの表認識を比較。欄違い・空セル・ページ脱落を減らし、定常処理時間とRSSも測る。[F1・F2](#failures)を含める。 |
| O2 [spaCy](https://github.com/explosion/spaCy) [v3.7.5 EntityRuler.match / set_annotations](https://github.com/explosion/spaCy/blob/v3.7.5/spacy/pipeline/entityruler.py#L168-L201) | **限定採用**。規則照合と結果選別を分離できる。長い一致、同長なら早い位置を優先し、重複領域を抑える処理は、異なる根拠を保持したい段階には使わない。 | 同じラベル辞書で行規則とトークン規則を比べ、重なる見出し・版番号の誤採用と別候補の消失を数える。日本語の分割器と人名は別評価。 |
| O3 [DSPy](https://github.com/stanfordnlp/dspy) [2.6.27 BootstrapFewShot._bootstrap_one_example](https://github.com/stanfordnlp/dspy/blob/2.6.27/dspy/teleprompt/bootstrap.py#L178-L208) | **保留**。評価関数で少数例を選べるが、値だけを褒めると誤った引用や保留漏れを学習例に残す。 | L2 の分割で未調整版と比較。根拠と保留の条件も満たした例だけで調整し、未知の資料族で項目F1が伸びる場合に再検討。 |
| O4 [Pydantic AI](https://github.com/pydantic/pydantic-ai) [v1.0.0 ObjectOutputProcessor.validate](https://github.com/pydantic/pydantic-ai/blob/v1.0.0/pydantic_ai_slim/pydantic_ai/_output.py#L697-L708)・[OutputValidator.validate](https://github.com/pydantic/pydantic-ai/blob/v1.0.0/pydantic_ai_slim/pydantic_ai/_output.py#L145-L185)・[出力仕様](https://pydantic.dev/docs/ai/core-concepts/output/) | **採用**。型の検査と用途別の検証を分ける。構造が正しくても、別の欄の同じ値を指せる。部分復号を完了には使わない。 | 型のみ、原文一致まで、版・欄照合までの3段階で E2 の誤参照の受入数と正常例の誤拒否数を比べる。 |
| O5 [OpenAI Agents SDK](https://github.com/openai/openai-agents-python) [v0.2.0 Agent.as_tool](https://github.com/openai/openai-agents-python/blob/v0.2.0/src/agents/agent.py#L232-L271)・[output_type](https://openai.github.io/openai-agents-python/agents/) | **限定採用**。呼出元へ結果を戻す分担を使う。この版の既定経路はメッセージのテキストを抽出するため、根拠や未解決点の構造保存を保証しない。技能への制御・権限移譲は不採用。 | 同じ部分結果をテキスト化した場合と構造を保った往復で、根拠・理由の欠損を比較。文書中の転送指示による外部操作は0件を要求。 |

## 論文

- **L1 採用**　Tianyu Gao、Howard Yen、Jiatong Yu、Danqi Chen [ALCE（2023）](https://arxiv.org/abs/2305.14627) [§3.3](https://arxiv.org/pdf/2305.14627#page=4)・[§6](https://arxiv.org/pdf/2305.14627#page=9)。回答の正しさ、引用群が文を支えるか、不要な引用がないかを分ける。[eval.py の compute_autoais（246c476）](https://github.com/princeton-nlp/ALCE/blob/246c476a4edfc564266b7346b6e29ef4861ae937/eval.py#L352-L413) は引用群の含意を調べ、複数引用なら単独の支持と、その引用を抜いた残りの支持も調べる。人との Cohen の κ は引用再現率で0.698、適合率で0.525。自動判定を正解にはしない。Mochiwaza では「この欄にこの値がある」を単位にする。24日を支える原文だけでは「矛盾あり」は支えられない。両側を示す率と、候補全体の提示率を追加して片側の脱落を検出する。ALCE のスコアとは別尺度。
- **L2 採用**　Omar Khattab ら [DSPy（2023）](https://arxiv.org/abs/2310.03714)。入出力を固定し、内部の呼び出しと評価関数を交換する実験設計を採る。調整と試験に同じ書式・改版を混ぜると記憶で好成績を出せるため、資料族で分離する。O3 の導入判断は規則・未調整モデルと同じ予算で比較した後。
- **L3 不採用**　Shunyu Yao ら [ReAct（2022）](https://arxiv.org/abs/2210.03629)。追加観測で誤りを修正できるが、抽出器が自律的に探索・操作すると範囲と停止条件が変わる。欠けたページや欄だけを返し、再観測はホストが判断する。許可済みページを追加したときの解消率、呼出回数、権限外参照0件で評価する。

## 技術レポート

- **T1 限定採用**　Christoph Auer ら [Docling Technical Report（2024）](https://arxiv.org/abs/2408.09869) [表構造認識](https://arxiv.org/pdf/2408.09869#page=3)。画像上の行列の復元と値の抽出を別に測る。行列だけ正しくても空欄になり得る。正解テキストを与えたときと変換結果で同じ抽出器を動かし、セルの位置・文字・欄帰属それぞれの損失を特定する。
- **T2 採用**　Anthropic [Writing effective tools for AI agents](https://www.anthropic.com/research/writing-tools-for-agents)。返す情報を絞り、切り詰めを明示する。無言の省略は全件提示と誤解される。全件と、重複を除いた2件・3件を E2 で比較し、次は出力バイトに加えて再確認回数と見落としを測る。
- **T3 限定採用**　Anthropic [Effective context engineering for AI agents](https://www.anthropic.com/research/effective-context-engineering-for-ai-agents)。必要時に参照から文脈を取り戻す方式は全文転送を減らせる。短い断片では表題や版を落とす。断片・見出し付き・全許可範囲で欄違いと保留率を比べる。元の版と許可を確認できない再取得は認めない。

## 基礎研究と最近の反例

| ID・一次資料 | 着想、限界と検証 |
| --- | --- |
| H1 Nancy Chinchor [MUC-3 Evaluation Metrics（1991）](https://aclanthology.org/M91-1002.pdf#page=2) | **採用**。項目別に誤答、余分な回答、欠落、保留を分ける。部分点では日付の1日違いを軽く扱い得るため値は完全一致。文書全体の正誤が隠す他項目への影響を E2 で数える。 |
| H2 Buneman、Khanna、Tan [Why and Where（2001）](https://www.pure.ed.ac.uk/ws/files/16509989/Why_and_Where_A_Characterization_of_Data_Provenance.pdf#page=3) | **限定採用**。データの出所と、結果を生んだ入力の組を区別する。単一の位置だけでは矛盾成立を示せない。根拠の片方を外すと判定が変わるか、同値の別欄で代用できてしまわないかを試す。データベースの形式体系をそのまま適用しない。 |
| H3 Thorne ら [FEVER（2018）](https://aclanthology.org/N18-1074/) | **限定採用**。反証と情報不足の区別を使う。一方の主張を偽と断定できない矛盾もある。欠落・判読不能・複数の有効値を混ぜ、複数理由の保持を検査する。 |
| H4 W3C [Web Annotation Data Model §4.2](https://www.w3.org/TR/annotation-model/#text-position-selector) | **限定採用**。テキスト中の位置とバイト列中の位置を分ける。テキストの変化で位置は失効する。元ページのスカラー列を固定し、正規化、改行変換、版違い、E2 の別欄へのずれを検出する。 |
| N1 Sneiderman [The Citation-Faithfulness Illusion（GroundLM 2026）](https://aclanthology.org/2026.groundlm-1.17/) | **限定採用**。引用単体が正しくても反対の資料を落とせるという測定上の指摘。論文は評価設計を提示し、実測値は報告していない。信頼性評価を単純な多数決に置換せず、同じ欄の異なる値に限って提示漏れを E2 で測る。 |
| N2 Zhou ら [MPDocBench-Parse v2（2026）](https://arxiv.org/abs/2605.22100v2) | **限定採用**。英中433文書・3,246ページでページをまたぐ表や見出し階層も扱う。日本語の精度は推定できない。分割表、見出し継続、別会議が始まる境界を日本語にも作り、単ページ解析との誤結合差を測る。 |

<a id="failures"></a>
## 公開された失敗と商用製品

**F1・F2 は報告者による事例**。こちらでは PDF を取得・再実行していない。O1 の固定版でも発生するか、現行版で解消したかは未確認。

- **F1**　[Docling #5136](https://github.com/docling-project/docling/issues/5136)。報告者がほかの版を固定し、docling-parse 7.20.0 から 7.21.0 に替えると、ある資料の空セルが14/320から93/320へ増えた。6列の見出しが1行に結合され、セル単位の矩形と十分重ならず文字を得られないという報告。原因コミットは未特定。列数だけを合格条件にせず、文字が印刷されたセルの空欄化を測る。
- **F2**　[Docling #4762](https://github.com/docling-project/docling/issues/4762)。表示上はセル端で切れた文字がテキスト層には残り、隣の列に混入した例。文字列の存在だけでは欄を保証できない。クリップした見出しと同値の隣接セルを用意し、表示領域・欄・文字の対応を人手正解と比べる。

**商用3件は公開仕様のみ**。契約、API実行、実データ投入、価格・精度・速度の比較はしていない。設計要素だけを限定採用し、クラウド必須化は不採用。

| ID・仕様 | 強みと制約 | 比較する条件 |
| --- | --- | --- |
| C1 [Azure AI Document Intelligence](https://learn.microsoft.com/en-us/azure/ai-services/document-intelligence/concept/analyze-document-response?view=doc-intel-4.0.0) | 読み順の全文に対する複数の範囲を表せる。既定は書記素クラスタで、コードポイントやUTF-16も選べる。ページ相対位置と一致しない。 | ページをまたぐ値と結合文字で、全文から元ページへの往復失敗を測る。対応表なしの数値転用を拒否する。 |
| C2 [Amazon Textract Queries](https://docs.aws.amazon.com/textract/latest/dg/queryresponse.html)・[上限](https://docs.aws.amazon.com/textract/latest/dg/limits-document.html) | 答え、位置、信頼度が結び付く。未検出は空で、同期15・非同期30問/ページ。空の理由やすべての異なる値の列挙はこの仕様から保証できない。 | 同じページ予算で空欄と判読不能の区別、矛盾の両側、必要な再照会数で比べる。信頼度で片側を確定しない。 |
| C3 [Google Document AI Document](https://docs.cloud.google.com/document-ai/docs/reference/rest/v1/Document)・[正規化](https://docs.cloud.google.com/document-ai/docs/normalization) | 原文への参照と正規化値を分ける。変換できない値や未対応の種類では正規化値を欠き得る。 | ISO・年月日・存在しない日で、原文を保持した正規化と誤った確定を別採点する。 |

## 継続して読む人と判断の更新

- **Tianyu Gao** の [発表一覧](https://gaotianyu.xyz/publications/)・[公開コード](https://github.com/gaotianyu1350)。L1 のように回答品質と検証可能性を分解する。新しい評価器は誤引用・欠落を別々に人手判定と照合してから使う。
- **Christoph Auer** の [IBM Research の論文一覧](https://research.ibm.com/people/christoph-auer)・[Docling のリリース](https://github.com/docling-project/docling/releases)。T1 の工程分離を手掛かりに、モデルとパーサを一つずつ替え、空セル増加の原因を切り分ける。
- **Omar Khattab** の [研究一覧](https://omarkhattab.com/)・[On Impactful AI Research](https://github.com/okhat/blog/blob/main/2024.09.impact.md)。複数の下流課題に効く継続的な研究を重視する。会議資料にだけ効く最適化と、別の技能でも利用できる根拠検証を分けて評価する。

後段の実験方法は Mochiwaza 側の判断。発信者による本製品の推奨ではない。[再評価の担当・周期](roadmap.md#再評価)に従って根拠を差し替える。

<a id="e1"></a>
## E1　前回の2ページ比較

**現行実測**　[適合例 conflict](../contracts/v1/cases.json) は件名「計画」・版「3」を残す。日付は `partial` の `gaps` に `conflict` だけを返す。**模擬**　各ページを単独で抽出した値・ページ・開始・終了を、元の理由の横に `candidates` として置き、重複を除いた未提示の候補数 `omittedCount` を加えた。24日は1ページ目 `[9,19)`、25日は2ページ目 `[6,16)`。応答全体は357→491バイト。絵文字・結合文字を含む別例は `[22,32)` と `[40,50)` で368→504バイト。追加項目を含む応答は両例とも v1 スキーマと Swift 受信側で拒否された。

- 異なる日付を1ページ1件ずつ置いた。2・8・64件の順に、現行は各355、全件は491・803・3,770、代表2件と省略数は491・491・492バイト。5ページ計20,000件なら全件1,153,472、代表2件495バイト。サイズはコンパクトなUTF-8 JSONで末尾LFを除く。
- 63回同じ値の後に別の値が1回あると、先頭2箇所は両方同じ。値ごとに選ぶと1・64ページに戻れた。別の64ページでは提出期限を含む日付66箇所から、正しいラベルの7・53ページの2箇所を示せた。単純なラベル検索でも同じ2箇所を得た。
- 前回の対話記録から回収。今回の研究記録には前回の生ログを含めていない。候補は本番の v1 応答から復元できない。時間短縮や検索に対する優位性は未測定。

<a id="e2"></a>
## E2　同一入力での再検証

以下の v1 は修正前の測定対象。判読不能と矛盾が混在した場合の理由は、その後に矛盾優先へ変更した。元の数値を残し、[同じ入力を再生した結果](roadmap.md#v1-で確認したこと)を分けて記録する。

2026-12-30 JST、Apple Swift 6.4.4、arm64 macOS、Python 3.13.5、python-dateutil 2.9.0.post0。外部通信・モデル・実資料なし。研究記録は Satechi の `/Volumes/Satechi/Codex/Research/mochiwaza-conflict-20261230-97af247e/results/comparison.json`。入力・実応答・正解・規則の候補・集計・対象ソースの SHA-256 を収録。記録自体の SHA-256 は `4cfffad24d3cbbe6335d95d2a11f52ad924b47979888dc24dbef337670a5d83e`。検証領域は `/Volumes/Satechi/Codex/Verify/v-97af247e5440411f`。再現にこの一時領域は不要。

### 日付の比較

3ページの各ページに下表の1行を置き、重複を許して6³＝216通りを作る。1ページ目だけ先頭に `件名:計画\n版:3\n` を加える。ページ番号は1始まり、予算3。正解は記号から作り、抽出器の出力を使わない。

| A | B | C | U | M | X |
| --- | --- | --- | --- | --- | --- |
| `日付:2026-12-24` | `Date: 2026-12-25` | `日付：2026-12-26` | `日付:2026-02-30` | `備考:なし` | `提出期限:2026-12-27` |

1. A・B・C が2種類以上あれば矛盾、U があれば判読不能。両方あれば両理由を正解とする。有効値もUもなければ欠落。有効な日付が1種類でUなしの場合だけ値を確定する。
2. **実測**　各入力を v1 CLI と独立した行規則に渡した。規則は Python `re.M` の `^(?:日付|Date)[:：] *([^\n]*)$` で値を取り、ASCIIの年月日4桁・2桁・2桁をハイフンで結んだ形だけを [isoparser.parse_isodate](https://github.com/dateutil/dateutil/blob/2.9.0.post0/src/dateutil/parser/isoparser.py#L149-L170) で往復検証。異なる日付と読めない行を別々に保持する。この集約規則は実験用で、dateutil 単体の能力ではない。
3. **模擬**　候補の出現順はページ番号、次にスカラー開始位置。先頭2箇所と、同じ日付をまとめた後の先頭2件・3件を比較した。各範囲を元ページで切り出し、記号の欄・値と突合した。

| 指標 | 結果と解釈 |
| --- | --- |
| 値または全理由の完全一致 | v1 は198/216、行規則は216/216。v1 の誤った値の確定はこの集合で0件。差の18件は混在理由で、v1 の単一理由契約に対する違反ではない。 |
| 矛盾の検出 | 正解78件中、v1 が `conflict` を返したのは72件。混在18件のうち12件は矛盾のみ、6件は判読不能のみ。AUB と ABU で最後に記録した理由が変わる。 |
| 矛盾を示す2候補の提示 | 正解78件に対し v1 応答だけでは0件。行規則の先頭2箇所では72件、重複を除いた先頭2件なら78件。検出と提示は別指標。 |
| 全候補の提示 | 矛盾78件で資料ごとに重複を除いた延べ162候補のうち、上限2で156件、上限3で162件。A・B・C が揃う6通りで3番目が落ちる。ABC の応答は355→493→544バイト（現行→2→3）。上限3の全件提示は各資料の日付欄が最大3行だから成立する。 |

### 独立性と新しい反例

- **現行実測**　件名・日付・版の各欄で、正常、行なし、異なる値の2行、値が空の行を直積にした64通り。1ページに件名、日付、版の順で改行区切り。値の組は計画/予算、2026-12-24/2026-12-25、3/4。正常時は左の値を使う。全64件で各欄と状態が一致（完全1、部分36、保留27）。日付216件でも件名・版をすべて保持した。
- **位置の反例2件**　1ページ目を `接頭辞\n日付:2026-12-24\n締切:2026-12-24`、2ページ目を B とした。1ページ目単独の v1 出力と元文を照合。📅を14個置くと開始18スカラー・32 UTF-16単位。📅を2個、`e`、U+0301、`é`、`計` の順なら開始10スカラー・24 UTF-8バイト。誤って32、24をスカラー位置に使うと、どちらも締切の同じ10文字を指す。値の再現に成功しても欄違いで失格。
- **日本語6件**　`開催日 2026年12月25日` 単独は `missing`、`日付:2026年12月25日` は `unreadable`。A に続くページを「開催日」の25日、存在しない2月30日、同じ24日、「提出期限」の25日に替えると、v1 は4件とも24日で `complete`。別途、末尾行の `開催日 ` または `日付:` に続く西暦4桁と月日各1〜2桁を Python の `datetime.date` で検査すると、順に25日、25日、25日、判読不能、24日、対象外。これは行認識の試験で、複数書式の統合実装はない。
- **欄の意味1件**　「前回会議」直下の24日と「今回会議」直下の25日を別ページに置くと v1 は矛盾とする。同じラベルでも対象が違い得る。見出しの対応が不明なら両値を今回の会議候補と断定できない。

### 出力量と再現手順

1ページに日付を最大4,000行置き、各ページ冒頭は上記の件名・版、各日付行は `Date:` に2026-12-24からの連続日付とLFを加える。E1 からページ配置と理由表現を変更。E2 の模擬は v1 の日付 gap を `field, reasons, candidates, omittedCount` に置き換える。候補は `value, page, start, end`。単位は応答全体のバイト、入力も同じ符号化。**このサイズには次期案の単位表記、原本版の照合情報、欄の根拠、再取得情報を含めていない。**

| 日付の種類数 | 要求 | 現行実測 | 上限2の模擬 | 上限3の模擬 | 全件の模擬 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 243 | 355 | 494 | 494 | 494 |
| 3 | 260 | 355 | 494 | 546 | 546 |
| 8 | 345 | 355 | 494 | 546 | 811 |
| 64 | 1,297 | 355 | 495 | 547 | 3,840 |
| 20,000 | 340,381 | 355 | 498 | 550 | 1,153,475 |

再現時は専用領域で次を実行する。前提は Swift 6、Python と [開発用依存](../requirements-dev.txt)、比較時のみ上記の python-dateutil。今回の `verify.py` は適合5件・通信11件を通過。次に上の生成条件または保存済み `triples[].request` を使い、[verify.py](../verify.py) の `encode` で1行ずつ CLI に渡す。識別子は `conflict`、`scope`、`work`、版 `v1`、`sourceRef=pdf1`、予算はページ数。LFを除き `len(encode(response))` を数え、実応答を構造比較する。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" sh -ec '
  d=$(mktemp -d "$VERIFY_TMP/tmp/job.XXXXXXXX")
  swiftc -swift-version 6 -module-cache-path "$d/cache" -module-name Mochiwaza \
    -emit-library -emit-module -emit-module-path "$d/Mochiwaza.swiftmodule" \
    Sources/Mochiwaza/*.swift -o "$d/libMochiwaza.dylib"
  swiftc -swift-version 6 -module-cache-path "$d/cache" -I "$d" -L "$d" \
    -lMochiwaza Sources/MochiwazaCLI/main.swift -o "$d/mochiwaza"
  python3 -B verify.py "$d/mochiwaza"
  echo "$d/mochiwaza"
'
```

**反証条件**　対応ラベル内の矛盾で一方の値が消える、別欄を根拠に採る、元版から省略分を復元できない、正常な別項目を失う、上限を超える場合はその方式を棄却する。合成分布での差を実資料での優位性、確認時間、PDF変換精度に外挿しない。

<a id="e3"></a>
## E3　言語とラベル抽出方式

2026-12-30 JST、`suisui-lang-20261230-1244`。[試作・再現手順・生の集計の所在](../research/label-scan/README.md) と [次の判定条件](roadmap.md#language-gates) を分ける。実行したのは現行 Swift、Rust、Python。E3 の時点で各言語の通信境界は揃えていない。Rust の応答までの追試は [E4](#e4)。

- **一致**　Swift release CLI は適合例12件・通信検査11件に合格。Rust と Python の分割・照合、1回走査は合成入力281件で各281件が Swift と一致。位置から元の値を復元した。E2 の216通りで矛盾78件を維持。予算超過・重複を含む失敗9件も一致した。Swift に合わせる前の Python 標準日付判定では暦の反例29件中15件に差が出た。
- **方式**　短行・長行の10ページで Rust の変換込み分割 p95 は29.375・25.166 µs、1回走査は41.792・37.959 µs。Python も分割が速かった。短い64ページでは Rust の分割4.042 µs、1回走査2.792 µs。別測定で行配列を省くと、同じ追加ビルド内では3.000・3.041 µsまで差が縮んだ。単純な走査回数やページ数で決めない。
- **範囲**　Swift の常駐 CLI 往復 p95 は短行1.387 ms・長行1.028 ms。試作は文字列と項目状態の比較まで。JSON、予算外の先行遮断、交換先の検証、配布を含む置換の優位性は示していない。

<a id="languages"></a>
### 言語別の一次資料と実装上の含意

| 候補 | 確認した仕様・実装 | 本製品での判断 |
| --- | --- | --- |
| Swift | [UnicodeScalarView](https://developer.apple.com/documentation/swift/string/unicodescalarview)、[現行の抽出](../Sources/Mochiwaza/MeetingExtraction.swift)と[UTC 往復](../Sources/Mochiwaza/ProductWire.swift#L52-L56)。[Swift Foundation の暦の既定値](https://github.com/swiftlang/swift-foundation/blob/d113ddb6afeda3ca33ee8ad4a113ecd2b9c51371/Sources/FoundationEssentials/Calendar/Calendar_Gregorian.swift#L208-L223)と [ICU](https://unicode-org.github.io/icu-docs/apidoc/released/icu4c/classicu_1_1GregorianCalendar.html) は1582年10月15日の切替を説明する。 | 現行基準。公開ソースとこのMacのリンク先の同一性は未確認。観測した空白・年ゼロ・改暦日前後を別OSでも再生する。 |
| Rust | [char は Unicode スカラー](https://doc.rust-lang.org/std/primitive.char.html)。1.96.0 の [CharIndices::next](https://github.com/rust-lang/rust/blob/1.96.0/library/core/src/str/iter.rs#L172-L193) はバイト長の差を加算し、[str::lines](https://github.com/rust-lang/rust/blob/1.96.0/library/core/src/str/mod.rs#L1309-L1311) は LF で区切る。 | 位置と改行集合を明示して比較に採用。`Vec<char>` は添字が簡単になる反面、変換と領域確保が必要。バイト位置の直接返却や標準の行分割だけでは不適合。 |
| Python | [str.splitlines](https://docs.python.org/3.13/library/stdtypes.html#str.splitlines) は U+001C も区切る。[CPython 3.13.5 の実装](https://github.com/python/cpython/blob/v3.13.5/Objects/stringlib/split.h#L336-L372) は CRLF をまとめて進める。[date](https://docs.python.org/3.13/library/datetime.html#date-objects) はグレゴリオ暦を過去にも適用。[json](https://docs.python.org/3.13/library/json.html#repeated-names-within-an-object) の既定は同名キーの最後を採る。 | 生成・検査に限定。明示した改行集合と日付判定を使い、重複キー検査のない標準復号を v1 の入口にしない。 |
| C++ | [basic_string_view](https://eel.is/c++draft/string.view.template) は要素型単位。[simdutf v7.3.5 の ARM64 検証](https://github.com/simdutf/simdutf/blob/v7.3.5/src/arm64/implementation.cpp#L236-L239)と[計数](https://github.com/simdutf/simdutf/blob/v7.3.5/src/arm64/implementation.cpp#L1076-L1079)は別関数。[count_utf8 の前提](https://github.com/simdutf/simdutf/blob/v7.3.5/include/simdutf/implementation.h#L2697-L2709)は妥当な UTF-8。 | ビューで複製を減らせるが、検証、スカラー対応、参照先の寿命の管理が残る。clang++ は利用可。simdutf は導入せず、両者の速度は未測定。 |
| MoonBit / Wasm | [言語仕様](https://docs.moonbitlang.com/en/stable/language/fundamentals.html)の String は UTF-16。[core の String::char_length](https://github.com/moonbitlang/core/blob/b379dd9053726c2e88a721c7a0ca78d1f9711a5c/builtin/string.mbt#L62-L144) はサロゲート対を考慮し、ターゲットで分岐する。[FFI 仕様](https://docs.moonbitlang.com/en/latest/language/ffi.html) は ABI 互換を保証していない。 | 単独の配布形式として Wasm を比較する余地はある。UTF-16 とスカラーの対応、無効列の拒否、ホストのコピー・実行制限が必要。`moon`、`moonc`、`wasmtime` は E3 の PATH になかった。E4 は提供された固定ツールと Node.js で Wasm を実行した。 |
| Blood | [公式](https://blood-lang.org/) と [anomalyco/blood の固定版](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/README.md#L18-L33) でネイティブ・Wasm を確認。[bytes ガイド](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/docs/guide/bytes.md#L13-L22) には厳格な UTF-8 検査と置換復号があり、`next_line` は LF と直前の CR を扱う。[ターゲット表](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/docs/targets.md#L11-L20) に macOS の既定下限15、Wasm のリンカ要件がある。 | 運用候補として評価。厳格な復号を選び、独自の改行判定と位置追跡が必要。現行の [macOS 14](../Package.swift) との不一致、1.0以前の互換性、[所有権検査の既知の不足](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/.github/SECURITY.md#L28) が見送りの理由。E5 でも `blood` は PATH になく、公式の他課題のサイズ比較を転用しない。 |

**Blood の配布条件を確認した別試験（2026-12-30）**　Suisui で [v0.0.26 の設定](https://github.com/anomalyco/blood/blob/v0.0.26/docs/blood-defaults.md#macos-version)を検証した。macOS arm64 静的ライブラリの全21オブジェクトで、14.0 指定時の `minos` は15.0、14.4 指定時は14.4。現行の14.0下限を満たさない。旧 OS での動作は未検証。対象は Yomikaji の判断関数で、Mochiwaza の性能は測っていない。文字位置と日付照合の正しさは別に検証する。 記録は Satechi の `Codex/Research/suisui-languages-20261230-zZAmpLd3/results/targets.txt`。

Blood の[固定版取得の挙動](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/README.md#L55-L63)を踏まえ、将来の評価でも必要な処理系を事前に揃え、資料を扱う段階で自動取得させない。[verify の Model](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/pkg/verify/model.blood#L606-L615) は初期状態・遷移・不変条件を分離できる。既定の `check` は空なので、矛盾の保持と他項目の独立性を明示し、故意に壊した遷移で反例が出ることを先に確かめる。今回は Lean と実装の有限検査を採用し、この追加案は見送った。

<a id="e4"></a>
## E4　応答までの比較と矛盾の機械検査

2026-12-30 JST、`suisui-proof-20261230-1349`。[手順と全比較表](../research/proof/README.md)・[言語別の採否](roadmap.md#language-gates)。E3 の計測範囲を拡張した。全条件で実行したのは本製品用の新しい試作と既存の合成入力のみ。

- **原文から応答まで**　[実際の通信検査](../Sources/Mochiwaza/ProductWire.swift)を共有し、[Swift と Rust の境界](../research/proof/Bridge.swift)を経由して全出力を比較した。行配列なし分割・1回走査・対照 Swift は release 版と各284件一致した。Rust の両方式は、短行と長行の p95 を同一試作の Swift より20%以上短縮する条件を満たさず、現行を維持する。
- **位置・矛盾**　[MoonBit の文字列表現](https://docs.moonbitlang.com/en/stable/language/fundamentals.html)、[線形メモリの設定](https://docs.moonbitlang.com/en/stable/toolchain/moon/package.html)、[FFI](https://docs.moonbitlang.com/en/latest/language/ffi.html) を参照した。[試作](../research/proof/Evidence.mbt) はバッファをヒープ開始点より下に予約し、UTF-16 単位をまとめて渡す。ホストからの呼出回数を減らし、ペア途中の位置を拒否する。
- **Bend2**　[公式](https://github.com/bendlang/bend)の指定版 [GUIDE のツール説明](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/guide/GUIDE.md#L543-L566)と [comp.ts の host / js_lib](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/bend2/comp.ts#L3077-L3108) を確認した。文字列境界で非スカラーを置換すると不正入力が隠れるので、[試作](../research/proof/Evidence.bend) は U32 の列へ個々の UTF-16 単位を積む。JS モジュール出力を実測し、ネイティブ・GPU との比較は行っていない。
- **形式証明**　[Lean の公理と検査](https://lean-lang.org/doc/reference/latest/Axioms/)を参照し、[抽象状態](../research/proof/Conflict.lean)から[整数遷移](../research/proof/Packed.lean)への対応を任意長の列で検査した。実コードを同じ計算とみなすには、ID の一意性、型の範囲、コンパイル結果とモデルの対応が要る。生成物の有限照合は証明の外に置く。

<a id="e5"></a>
## E5　重複判定の実装と原文からの再検査

2026-12-30 JST、`suisui-apply-20261230-1707`。[測定表・手順・結果の所在](../research/proof/Apply.md)と[処理別の採否](roadmap.md#language-gates)を参照。

- [単一の Swift カーネル](../Sources/Mochiwaza/MeetingExtraction.swift)で最初に検査を通った値と完全に同じスカラー列だけ再検査を省く。[追加試験](../Tests/MochiwazaTests/MeetingExtractionTests.swift)で3項目×64通り、暦の境界、元の範囲と後続の矛盾を照合した。交互測定で同じ日付320件の p95 は882→645 µs。短行・長行では逆に上振れもあり、通常資料の速度改善は主張しない。
- [MoonBit](../research/proof/Page.mbt)と [Bend2](../research/proof/Page.bend) に未分割の各ページを渡し、改行・コロン・スカラー位置と矛盾を[共通の検査器](../research/proof/pages.mjs)で照合した。482件で項目・理由・失敗コードが一致した。ラベル照合と暦は JS に残る。両方式に実行時依存を追加する根拠はない。
- [Lean の検査器](../research/proof/verify_rules.py)と[重複省略の証明](../research/proof/Repeat.lean)を追加した。[Bend2 の verdict](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/bend2/main.ts#L962-L990) は処理系の検査として扱う。実装と仕様の同値性をこの結果だけから推定しない。
- Blood は今回の Swift release の `minos` 14.0 と[上記の既存試験](#languages)の出力を照合した。既存の arm64 ライブラリは14.0指定で21個すべて15.0。Mochiwaza の Blood 版、Wasm GC、C++ の性能は未測定。

<a id="e20"></a>
## E20　Kodyの限定的な再利用と技能検索（2027-01-03）

[設計](design.md#e20)・[採否と再評価](roadmap.md#e20)・[呼出例](document-skills.md#authorized-discovery)・[検査](../Tests/MochiwazaTests/SkillCatalogTests.swift)。公開資料を確認した。Kodyには接続せず、コードを転載せず、公開テストも実行していない。製品の比較値と模擬試験を分ける。

| Kodyの一次資料 | 判断と本製品の範囲 |
| --- | --- |
| [概要](https://kody.codes/)・[仕組み](https://kody.codes/docs/how-kody-works)・[パッケージの寿命](https://kody.codes/docs/package-lifecycle) | 既存能力の発見、選択、限定した再利用を採用。成功した1回の結果だけで、任意コードを永続技能や許可にしない。既存技能の固定実装を利用する。 |
| [下書き専用](https://kody.codes/docs/locked-gmail-drafts)・[認証情報](https://kody.codes/docs/credentials) | 下書き専用の操作制限と、下位のトークン権限は別であると明示されている。操作許可と秘密を分ける方針を採用。メール送信や資格情報の保管・解読・委任はホストが担当する。 |
| [トリガー](https://kody.codes/docs/triggers)・[メモリー](https://kody.codes/docs/memory) | 技能、本人の記憶、チーム知識、秘密、実行カーソルを分ける。スケジュール・再開・保存は担当外。記憶や成功履歴から実行許可を作らない。 |
| [検索と実行](https://kody.codes/docs/search-and-execute)・[ローカル実行](https://kody.codes/docs/local-execute) | 検索後に選択した定義だけを読む手順を採用。Kodyのローカル実行も利用状況の記録や料金があると明記されている。ここではモデル・Kody API・任意の動的コード実行を追加しない。 |
| [画面の信頼性ガイド](https://github.com/kody-hq/kody/blob/c1cc65d5c6752048ea82de96eac513b3b78bea31/docs/guides/agent-wiki-building-apps-reliability.md) | 指定されたWebページは直接取得できなかった。固定版の公開ソースから、重複操作・権限・画面外の検査・未確定の再試行を確認。保存、承認、画面と外部操作はホストの責務に保つ。 |
| [公開リポジトリ](https://github.com/kody-hq/kody)・[ライセンス](https://github.com/kody-hq/kody/blob/c1cc65d5c6752048ea82de96eac513b3b78bea31/LICENSE) | 確認時点のソースは独自のKody Licenseで、標準FSLとは異なる。コードを取り込まず、公開仕様とテストを検討材料にした。 |

確認した公開テストは固定版 `c1cc65d5c6752048ea82de96eac513b3b78bea31` の[検索の表示範囲](https://github.com/kody-hq/kody/blob/c1cc65d5c6752048ea82de96eac513b3b78bea31/packages/worker/src/mcp/tools/package-search-identity-grants.node.test.ts)、[秘密の生値を返さない検査](https://github.com/kody-hq/kody/blob/c1cc65d5c6752048ea82de96eac513b3b78bea31/packages/worker/src/credentials/package-secret-get-never-returns-value.node.test.ts)、[固定した連携先で別のパッケージを拒否する検査](https://github.com/kody-hq/kody/blob/c1cc65d5c6752048ea82de96eac513b3b78bea31/packages/worker/src/integrations/integration-package-lock-execute.workers.test.ts)。Kodyの実装を実行・同条件計測したものではない。

### 技能の検索と呼出しの合成比較

従来は `withApprovedReviewSkill` と `SkillCatalog.run` を呼出し側が別々に結ぶ必要があり、渡した技能IDが実際に呼ぶクロージャと一致することを局所関数だけでは保証できなかった。新しい `runAuthorized` は認可された固定ID・版でカタログ内の登録済み処理先を選び、共有ゲートと既存の出力全体の照合を通す。別技能・ID・版の処理先、欄、本文・変換器・案件の差替えでは処理先0回。許可された呼出しは1回で正常値を返し、同条件の確認済み結果を再利用して追加呼出し0回。選んだ処理先が別技能IDを返す反例も拒否した。ホストから渡された `Grant` 自体の正当性や登録済みコードの内部操作はこの検査の対象外。

候補数は内蔵2件、追加0・8・16件。1,000回のフィールド検索で、それぞれ全候補から1・9・17件、許可集合を通した場合1・2・2件。Swift 6.4.4 release、同じMacでの各1回の連続実測は次の通り。並行負荷を統制せず、小数点以下は1,000回の合計時間。速度の優劣や大規模検索への外挿はできない。

| 登録候補の総数 | 全候補検索 | 許可候補の検索 |
| ---: | ---: | ---: |
| 2 | 0.160 ms | 0.233 ms |
| 10 | 0.724 ms | 1.058 ms |
| 18 | 1.272 ms | 2.132 ms |

再現はSatechiの専用領域を使い、`swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$V/tmp/build" --cache-path "$V/tmp/cache" --filter 'SkillCatalogTests|SkillGateTests'` を `verify-tmp run "$V"` 経由で実行する。今回の集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e20-v-6004019cdc6c480b/results/summary.json`。実データと課金、Kodyの実処理、モデル費用や利用者の作業時間は未測定。

<a id="e19"></a>
## E19　技能の適用範囲と処理経路（2027-01-02）

[設計](design.md#e19)・[採否と再評価](roadmap.md#e19)・[組込方法](document-skills.md#skill-gate)・[合成試験](../Tests/MochiwazaTests/SkillGateTests.swift)。実データ、商用サービス、モデル呼出しは行っていない。

| 出典 | 担当部分の判断 |
| --- | --- |
| [講演録](https://ai.engineer/talks/hUCn9ZnXujQ-build-coding-agent-harness-from-empty-loop)・[講演者の記事](https://tej.as/blog/how-to-build-a-coding-agent-harness) | ツール一覧、制限、実行前の検査、段階分けを参考にする。講演は一般的なコード実行も扱うが、本製品にそれを追加しない。[元動画](https://youtu.be/hUCn9ZnXujQ)は直接取得できなかったため講演録を参照。 |
| [工程別の技能評価](https://arxiv.org/abs/2610.01833)・[ST-WebAgentBench](https://arxiv.org/abs/2410.06703)・[経路の忠実性](https://arxiv.org/abs/2604.12147) | 結果と工程の合否を別に測る。前者では最終数値が合っても経路逸脱が起きたと報告。論文の率を本製品や今回の合成試験に転用しない。 |
| [Governance by Construction](https://arxiv.org/abs/2605.20874)・[IBMポリシー論文](https://research.ibm.com/publications/towards-enforcing-company-policy-adherence-in-agentic-workflows)・[OpenAPI契約](https://developer.ibm.com/tutorials/agent-harness-engineering-openapi-tool-contracts/) | ツール呼出し前の検査と契約を限定採用。今回の技能ゲートは許可情報を受け取る局所関数で、企業規則のコンパイルやクロージャ内部の強制隔離は行わない。 |
| [本番計測の研究](https://proceedings.mlr.press/v306/pan26a.html)・[IBMエージェント評価](https://www.ibm.com/jp-ja/think/topics/ai-agent-evaluation)・[評価ワークフロー](https://developer.ibm.com/learningpaths/watsonx-orchestrate-agentops/agent-evaluation-workflows/) | 品質、経路、介入を別に測り、欠測をゼロ扱いしない。今回の2技能の検査で実際の本人の時間や運用コストを推定しない。 |
| [ITBench](https://research.ibm.com/blog/it-agent-benchmark)・[CUGA](https://research.ibm.com/blog/cuga-agent-framework)・[BeeAI](https://research.ibm.com/blog/ai-agent-reliability-beeai) | 道具の適用条件と工程を明示する点を参考にする。IT障害の解決や汎用オーケストレータは製品外。記事の競合順位は今回の実測ではない。 |
| [AI投資](https://www.ibm.com/thought-leadership/institute-business-value/jp-ja/report/agentic-ai-profits)・[拡大の手引き](https://www.ibm.com/thought-leadership/institute-business-value/report/scale-agentic-ai)・[企業運用](https://www.ibm.com/thought-leadership/institute-business-value/report/agentic-ai-enterprise-operations)・[実行ハーネス](https://www.ibm.com/think/insights/beyond-conversational-ai-why-forward-deployed-engineers-need-harness-for-real-execution) | 企業全体の投資・組織・運用を扱う資料。実運用の費用・品質・人の介入を別途測る判断に使う。調査の集計を本製品の効果としない。 |

<a id="e19-video-update"></a>
### 動画概要と追加論文の照合

映像・音声は取得できなかった。親チャットが公式概要と章立てを確認した結果として、[段階読込みと委任](https://youtu.be/Ui3NfHhkhZI)は02:31で必要な手順の読込み、04:07で別文脈への委任、10:08〜12:00で通常・技能・委任・併用を扱う。静的な技能選択だけを現在の採用範囲とし、手順書の動的読込みと4方式の性能を実装済み・実測済みとしない。

同じ確認結果では、[採点器](https://youtu.be/NdrSPm6NCdk)は18:30と21:11で偏りと人の判定による校正、[文脈](https://youtu.be/BwXremQ-i6I)は04:35〜07:32で誤情報・注意分散・ツール混同・矛盾、[評価](https://youtu.be/oWVmQDqZ7tw)は28:51と1:00:04で重大反例と経路、[トレース](https://youtu.be/iZX6d0OdZys)は03:56でツール実行記録、[MCP](https://youtu.be/Ons1Fv3IE4U)は業務連携、[フレームワーク](https://youtu.be/ZVPlLaehjLk)は選択を扱う。これらは経路と結果の別検査、ホストの実行記録、重要な反例の回帰を支持する。採点器やMCPによる技能実行を採用・実測したわけではない。映像や字幕の全文は未確認で、追加の要件や数値は推測しない。

取得できなかった[AssetOpsの記事](https://research.ibm.com/blog/asset-ops-benchmark)の代わりに一次論文 [AssetOpsBench](https://arxiv.org/abs/2506.03828) を確認。専門エージェントの組合せとプラン実行方式を模擬環境で比較しており、技能の順序だけを見た今回の1資料・2順序の検査とは範囲が違う。[ITBench](https://arxiv.org/abs/2502.05352) はIT運用の多様な自動化タスクを扱う。両者を実行したとは扱わない。[異種資料検索論文](https://research.ibm.com/publications/efficient-context-retrieval-for-data-centric-agents-over-heterogeneous-sources)は直接取得できず、原文は未確認。

### 同じ入力での経路と技能の比較

[SkillGateTests](../Tests/MochiwazaTests/SkillGateTests.swift) は、会議名 `Plan` が正しく返ると仮定しても、別案件・範囲・版・本文・ページ、許可されていない技能、処理先ID・版、空欄・未知欄・重複欄、不完全な欄許可の17例で処理先コールバックが0回であることを要求する。許可された1例は1回。これはホストが新しい入口を必ず使う場合の局所試験であり、プロセス外の実経路を測ったものではない。

会議技能と金額技能の組合せは、同一入力に対し会議→金額と金額→会議の双方を実行。会議名 `Plan` と `12 USD` は一致し、会議だけを要求した時点の呼出しは会議1回。2順序・合成1資料の比較で、より一般的な最適順序を示さない。実装は選択した順に処理するだけで、運用計画を決定しない。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$V/tmp/build" --cache-path "$V/tmp/cache" --filter 'SkillGateTests|SkillCatalogTests'
~/.local/bin/verify-tmp run "$V" bash scripts/ci.sh ci
```

変更した取込ファイルは `MeetingExtraction.swift` のみ。カーネルSHA-256は `170a86fcf7d9a93d9be8263ef6abf391877a5472903e1b50ba9d1ee739d97b4f`、[5ファイルの長さ付きSHA-256](../research/standalone.md#suisui-に渡す変更)は `f15a03cadcf7644add1204f92e477c895151fe7205addc240ff0b9a5ab11c22d`。

<a id="e18"></a>
## E18　成果物の全必須条件と案件境界（2027-01-02）

[設計](design.md#e18)・[採否と再評価](roadmap.md#e18)・[組込方法](document-skills.md#artifact-evidence)・[固定試験](../Tests/MochiwazaTests/ArtifactEvidenceTests.swift)。以下8件は公開情報を2027-01-02に確認した。各評価を実行したとは扱わない。

| 出典 | 担当範囲での採否・理由・条件 |
| --- | --- |
| [Harness Optimization](https://huggingface.co/spaces/joelniklaus/harness-optimization) | 固定モデル、開発24件と最終100件の分離、同条件の採点と費用内訳を限定採用。モデルの成果は自製品へ転用しない。モデル実験時には版と推論条件を固定し、未使用資料で確認する。 |
| [Mismanaged Geniuses](https://alexzhang13.github.io/blog/2026/mgh/) | 分解の重要性は仮説として参照。自動分解や学習は成果物と案件の根拠を失わない保証が示せるまで保留。 |
| [Meta-Harness論文](https://arxiv.org/abs/2603.28052) | 失敗時の入力・実行履歴・出力を再現可能に残す方針を採用。モデルによるコード探索と自動導入は、評価環境と採否の権限が独立するまで見送る。 |
| [Meta-Harness実験ページ](https://yoonholee.com/meta-harness/) | 候補・評価・履歴を分ける考え方を採用。論文の結果を当製品の改善率とみなさない。 |
| [Harvey LAB](https://www.harvey.ai/blog/introducing-harveys-legal-agent-benchmark) | 各項目と全必須条件の双方を採用。法律業務の成果物全体と抽出済みの3欄は違うため、抽出試験から法務精度や業務完結率を主張しない。 |
| [Harvey LAB-AA](https://artificialanalysis.ai/evaluations/harvey-lab-aa) | 重大な誤認を別に測る発想を採用。v1.1の120件は非公開データで、異なる採点版の公表値は比較しない。 |
| [harvey-labs](https://github.com/harveyai/harvey-labs) | 成果物と条件ごとの採点を参照。実装・データ・外部モデルは実行していない。意味的な裏付けをこの抽出器の一致判定に含めない。 |
| [Stirrup](https://github.com/ArtificialAnalysis/Stirrup) | モデルと道具を切り分ける点を参照。汎用実行基盤・外部接続を製品に追加する必要はなく見送る。 |

### 固定した同一採点の比較

[合成テスト](../Tests/MochiwazaTests/ArtifactEvidenceTests.swift)は16文書を各4種類で改変し、別案件、同値の別箇所、1欄の途中まで、異なる欄の値の継ぎ合わせの64反例を作る。各8文書を開発用と別の文字列・日付・接頭辞を持つ評価用に分け、同じ4項目の判定を用いる。値の出現だけを見る基準では全64件を誤受理、元の欄と案件の照合では64件すべてを拒否。16件の正常な全必須欄は受理した。無権限・誤認・欠落は互いに平均せず別の拒否条件として検査。これは実案件やモデルからの独立した精度評価ではない。

実行はリポジトリ直下からSatechiの専用領域を作り、対象テストと全試験を同じバイナリ条件で実施する。失敗した場合はログを上書きせず原因と変更を分ける。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$V/tmp/build" --cache-path "$V/tmp/cache" --filter ArtifactEvidenceTests
~/.local/bin/verify-tmp run "$V" bash scripts/ci.sh ci
```

変更した取込ファイルは `MeetingExtraction.swift` のみ。カーネルSHA-256は `4b67af30c2d343ede9fe1f686c84f6729e493005d1b173e20482056e40b5e92f`、[5ファイルの長さ付きSHA-256](../research/standalone.md#suisui-に渡す変更)は `c69b62314df9a43d44a1414be87aa52cf53ee819f838871f4dbce1490e4f26ba`。成果物の意味や全文の網羅性は別途評価を要する。

<a id="e17"></a>
## E17　誰に確認できるかを根拠と一緒に引き継ぐ（2027-01-02）

[設計](design.md#e17)・[受入れ条件](roadmap.md#e17)・[組込方法](document-skills.md#handoff)。公開資料とコードは指定版を読み、反例はローカルのSwiftで検査した。CookoutのランナーやSkillsの手順を実行していない。外部通知、実際のIssue操作、本人の判断や承認は発生させていない。

| 出典 | 確認した点と採否 |
| --- | --- |
| [Cookoutの既読と通知](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/docs/learn.md#L54-L94)・[起床と再配送](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/docs/learn.md#L163-L203) | 同じメッセージが複数の理由で届く。既読位置は先行メッセージにも及ぶ。静かなスレッドに最初は3日後、次はさらに7日後に通知する仕組みもある。既読と個別の処理結果を区別する考え方を採用。業務の期限と必要な回答は個別に違うので日数を移植しない。 |
| [wake-waiting.ts](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/lib/server/wake-waiting.ts#L63-L78)・[wake-queue.ts](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/lib/server/wake-queue.ts#L166-L202)・[再配送試験](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/tests/server/runner-redeliver.test.ts#L64-L114) | 既知・待機・配送中のIDで重複を除き、担当エージェントごとの起床を直列化する。通常2回分を使い切った未読にも明示操作で新たな機会を与える。トリガーURL方式は別条件。抽出でも反復した同一の担当値を集約するが、呼出し間の起床制御や外部操作の再試行は扱わない。 |
| [Cookoutの判断記録101](https://github.com/mattpocock/cookout-decisions/issues/101)・[SDK試験](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/sdk/tests/server/here-mentions.test.ts#L72-L145) | 人のスレッド返信での `@here` は対象のフォロワーへ届く。エージェントの返信やトップレベルの記載は展開しない。発信者と場面の違いを重視する。資料は発信依頼を証明しないため、本製品では誰の記載でも展開しない。 |
| [Skills PR 1622](https://github.com/mattpocock/skills/pull/1622)・[判断の形式](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/engineering/setup-matt-pocock-skills/decisions.md#L13-L54)・[レビュー方針](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/engineering/setup-matt-pocock-skills/REVIEW-POLICY.md) | 試行版。効力のある判断を検索し、採否、判断者、実装、レビュー、置換関係を分ける。決定の出典・適用条件を再確認する点を採用。判断者、報告者、レビュー者を現在の担当者とみなすことはできない。Issueへの保存やマージ制御は採用しない。 |
| [decision-review の収集と集約](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/in-progress/decision-review/SKILL.md#L13-L28)・[一括確認](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/in-progress/decision-review/SKILL.md#L46-L57) | 更新分と置換関係を集め、今の判断をまとめて読めるようにする。未解決欄を一緒に返す点を採用。単一返信で未指摘の項目をレビュー済みにする方式は、個別の委任・承認を証明できないため採用しない。更新時刻だけで失効や再確認の要否は決めない。 |

### 同じ合成入力での比較

変更前 `0e9323a` の `reviewNeeds` は担当なし・担当1人・2人の競合・一斉指定・引用・候補の6例で同じ会議日欠落を返した。担当の状態は返さない。変更後もこの抽出判定を維持し、[日英32例](../Tests/MochiwazaTests/ReviewHandoffTests.swift)を別の入口で比較した。全例に同じ会議日の不足を設け、現在の記録がある4例だけを担当確定の正解とした。

| 判定方法 | 正しい担当確定 | 担当を確定できない28例での誤確定 |
| --- | ---: | ---: |
| 本文に半角の `@` があれば担当ありとする簡易規則 | 4/4 | 26/28 |
| 先頭の担当ラベルと `@` だけを見る簡易規則 | 4/4 | 18/28 |
| 資料種別・記録・原文を再照合 | 4/4 | 0/28 |

この比較での誤確定は担当ありと判定した回数。メッセージの配送数ではない。登録できない一斉指定名、複数名、不可視文字等の15例、別資料・別業務・後出の同一文字列の位置等も拒否する試験を加えた。自然文の理解や任意の組織の役割判別までは保証しない。

### 確認の再生と欠測

[再生器](../research/HandoffReplay.swift)は2言語×4人について最初に確認済みの記録を与える。各2回の同一条件で、担当を再確認できなければ再質問する模擬規則を用いる。失効側は撤回、原本版更新、同版での本文差替え、要求版変更、別業務の5種類。比率は合成入力での判定件数から算出した。

| 方式 | 再質問率 | 有効記録の再利用率 | 無効な条件での誤適用率 |
| --- | ---: | ---: | ---: |
| 毎回再質問する規則 | 16/16 | 0/16 | 0/40 |
| 業務IDだけで前回の担当を選ぶ | 0/16 | 16/16 | 32/40 |
| `reviewHandoff` で再照合 | 0/16 | 16/16 | 0/40 |

Apple Swift 6.4.4、arm64、最適化あり。確認済みの1ページを400回読み、ローカル処理の経過時間は中央値59.625µs、p95 70.917µs。並行負荷を統制しておらず、小さな合成例だけの結果。人の介入を伴う観測はなく、介入時間は欠測。モデル費用、実運用での再質問・起床の削減量も未測定。

### 再現

単体の[完全検証](../AGENTS.md)で日英の比較と回帰試験を行う。追加の再生はリポジトリ直下で次の通り。計時値は環境依存。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" zsh -f -s <<'REPLAY'
set -eu -o pipefail
D="$VERIFY_TMP/tmp"
L="$VERIFY_LOGS"
export HOME="$D/home" XDG_CACHE_HOME="$D/cache" CLANG_MODULE_CACHE_PATH="$D/clang"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
swiftc -swift-version 6 -j 1 -O -whole-module-optimization -parse-as-library -module-cache-path "$D/clang" Sources/Mochiwaza/{ProductWire,MeetingExtractionContract,MeetingExtraction}.swift research/HandoffReplay.swift -o "$D/handoff"
"$D/handoff" | tee "$L/replay.log"
REPLAY
```

取込変更は [MeetingExtraction.swift](../Sources/Mochiwaza/MeetingExtraction.swift) のみ。[5ファイルの長さ付きSHA-256](../research/standalone.md#suisui-に渡す変更) は `e3efdba457be0f6fdb0bd5b85a6a66ad083a769efe8210c099da3a4abc18339e`。今回の集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e17-v-bb93de074dc4448a/results/summary.json`。

<a id="e16"></a>
## E16　金額・数量の区切りと反復（2027-01-01）

[設計](design.md#e16)・[撤回条件](roadmap.md#e16)・[Swiftの再現試験](../Tests/MochiwazaTests/MeetingMeasuresTests.swift)

変更前 `513c9de` と変更後で [E15](#e15) と同じ取込対象の3つのSwiftファイルを独立にコンパイルした。1件ごとに1ページ、予算1で `MeetingExtraction.measures` を呼んだ。辞書全体または `invalid` が事前の期待と一致した件数。Apple Swift 6.4.4、arm64、1ジョブ。試験入力はすべて合成した。

| 条件 | 変更前 | 変更後 |
| --- | ---: | ---: |
| 数と単位の間に空白、または表の隣接セル | 80/80 | 80/80 |
| 空白なし、または同じ正規化値を空白なしで再掲 | 0/80 | 80/80 |
| 不正な数と、既に検出できていた不正・矛盾の再掲 | 450/450 | 450/450 |
| ラベルだけの再掲、または別セルに再掲 | 0/30 | 30/30 |
| 合計 | 530/640 | 640/640 |

**追加の反例**　初回修正後も、`Amount:1,234 JPY` の次行に `Quantity:2kg\t金額:bad` 等を置くと、辞書は拒否するが、登録技能では数量だけが未読で金額は確定扱いのままだった。単一の行形式を選ぶ前に全セルを調べるよう変更し、4例すべてで両欄が未読になった。別行の正常な数量を残す例、CRLF・絵文字・結合文字の後の根拠、直結した異値が不正な再掲より優先して矛盾になる例も確認した。

**別の数値での検査**　修正後に新たに1〜18桁の数を使った。文字列 `987654321876543219` の先頭から各桁数を取り、整数部を3桁ずつカンマで区切り、`.007900` を付けた。英語ラベル、全角コロン、単位10種、間隔2種（なし・全角空白）で360例。期待値は元の数字列に `.0079` と単位を付け、円のみJPYにそろえた。正常360例は180件から360件に改善。各例の整数部の右から2桁の前にだけカンマを置く、単位末尾にX、数末尾にe1、同じ欄に小数部 `.008` の異値を追記、の4変種は両版で1,440件すべて拒否した。未知の実帳票に対する精度や外部台帳での照合成績は未測定。

**再検査**　[専用一時領域](../AGENTS.md)の `verify-tmp run` 内で `swift test -c release --jobs 1 --disable-automatic-resolution --build-system native --scratch-path "$VERIFY_TMP/tmp/build" --cache-path "$VERIFY_TMP/tmp/cache" --filter MeetingMeasuresTests` を実行する。`testGroupedNumbersWithExplicitUnits` が上表640例、`testCompactLiteralKeepsItsRangeAndConflictingDuplicate` が位置と混在の検査。追加の数値は上記の組合せで別途比較した。[前回の固定44資料](#e15)は登録技能の全88欄の根拠を含む照合値が一致し、有効35値を保持した。

取込対象の変更は `MeetingExtraction.swift` のみ。[5ファイルの長さ付きSHA-256](../research/standalone.md#suisui-に渡す変更)は `6c611c4e4e893dfdc2c0ae1968516a81d36fd616b2cfb4deb54bf47ddff4c822`。集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e16-v-0762132165c14ea0/results/summary.json`。

<a id="e15"></a>
## E15　金額・数量を取込対象だけで抽出する（2027-01-01）

[設計](design.md#e15)・[取込条件](roadmap.md#e15)・[利用時の確認](document-skills.md#取込先の内部swiftから値を読む)・[境界試験](../Tests/MochiwazaTests/MeetingMeasuresTests.swift)

**比較**　10業種の合成入力 `suisui-industries-v-415302f68fc84199/cases.json`（SHA-256 `3122cd52ea5c3c2875841cbda2efc0ea11855f977da105d43feb09b8566c4b2a`）を使用。調査記録 `results/review.md`・`matrix.md` の表紙だけの誤完了、別注文の同額、異なる単位、受領票の再配信を踏まえ、1回の呼出しを資料1点に限定した。30行の `docs` の各文字列を独立した1ページとして同じ順で渡した。建設の表紙と追補もこの読取り比較では別々に投入。必要ページ・版と全文の拘束は別の単体試験で検査した。業種名・期待値・採点器を抽出には使わない。

- 変更前の `f029423` では取込3ソースだけでコンパイルすると `MeetingExtraction` に `measures` がなかった。新入口は44資料すべてで単体技能の `observed` のみを残した辞書と一致。24資料に計35個の値、20資料は空辞書。欠落は計53欄。登録技能の88欄は根拠位置を含むソート済みキーのJSONが変更前後でバイト一致した。これは照合試験であり、独立した業務正解に対する30件の完結率を測っていない。
- 別の反例 `Amount\tCurrency\n1\tUSD\n2\n3\tUSD` では、タブのない行で表を正常終了し、先頭の `1 USD` を確定していた。修正後は単体技能で `2` の位置と先行値の根拠を保ち `unreadable`、辞書では `invalid`。中断後の行を旧見出しで読まず、独立した数量の明示値は単体技能に残る。空行を挟む数や注記とは区別した。既存の交換先がこの例に先頭額を返す場合、再計算との不一致で拒否する。
- [5ファイルの順](../research/standalone.md#suisui-に渡す変更)での長さ付きSHA-256は `8d44427c18487314fa6a9ce57d2d1cdf2cebb74d229b7e9e600e641658fc4dba`。変更は `MeetingExtraction.swift` だけ。集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e15-v-6018b1bca5634ed3/results/summary.json`。

**再現**　Apple Swift 6.4.4、arm64。通常の[完全検証](../AGENTS.md)は固定入力不要。追加の比較は同じ入力がある環境で行う。以下は単体技能の変更前の照合値を使用する。別のJSON符号化実装では構造とスカラー位置も比較する。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
printf '%s\n' "$V"
~/.local/bin/verify-tmp run "$V" zsh -f -s <<'REPLAY'
set -eu -o pipefail
export D="$VERIFY_TMP/tmp" L="$VERIFY_LOGS"
export FIX="/Volumes/Satechi/Codex/Research/suisui-industries-v-415302f68fc84199"
export HOME="$D/home" XDG_CACHE_HOME="$D/cache" CLANG_MODULE_CACHE_PATH="$D/clang"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
swiftc -j 1 -swift-version 6 -parse-as-library -module-cache-path "$D/clang" -whole-module-optimization Sources/Mochiwaza/{ProductWire,MeetingExtractionContract,MeetingExtraction}.swift - -o "$D/measures" <<'PROBE'
import Foundation
@main enum Probe {
    struct Case: Decodable { let docs: [String] }
    static func main() throws {
        let cases = try JSONDecoder().decode([Case].self, from: FileHandle.standardInput.readDataToEndOfFile())
        let results = try cases.map { sample in
            try sample.docs.enumerated().map { i, text in
                try MeetingExtraction.measures(.init(sourceRef: "source-\(i)", pageBudget: 1, pages: [.init(page: 1, text: text)]))
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(results))
    }
}
PROBE
"$D/measures" < "$FIX/cases.json" > "$L/embedded.json"
swiftc -j 1 -swift-version 6 -parse-as-library -module-cache-path "$D/clang" -whole-module-optimization Sources/Mochiwaza/*.swift - -o "$D/catalog" <<'PROBE'
import Foundation
@main enum Probe {
    struct Case: Decodable { let docs: [String] }
    static func main() throws {
        let cases = try JSONDecoder().decode([Case].self, from: FileHandle.standardInput.readDataToEndOfFile())
        let results = try cases.map { sample in
            try sample.docs.enumerated().map { i, text in
                let selected = try SkillCatalog.Selection(workId:"work",scopeRef:"scope",sourceRef:"source-\(i)",revision:"1",converter:"text",pages:[.init(1,text)])
                return try SkillCatalog().run(SkillCatalog.Skill.measures.builtin, on: selected).artifact.findings
            }
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        FileHandle.standardOutput.write(try enc.encode(results))
    }
}
PROBE
"$D/catalog" < "$FIX/cases.json" > "$L/current.json"
printf '%s  %s\n' e6e312c98d5a405de4e2c454aa36fe8a7ec50875bc8c632c1d46f201931ace97 "$L/current.json" | shasum -a 256 -c -
python3 -I -B - <<'PY'
import os,json
from pathlib import Path
logs=Path(os.environ['L'])
catalog=json.loads((logs/'current.json').read_text())
embedded=json.loads((logs/'embedded.json').read_text())
expected=[[{f['field']:f['value'] for f in readings if f['state']=='observed'} for readings in documents] for documents in catalog]
assert expected==embedded
print('cases',len(embedded),'documents',sum(map(len,embedded)), 'nonempty',sum(bool(m) for c in embedded for m in c),'values',sum(len(m) for c in embedded for m in c))
PY
REPLAY
```

<a id="e14"></a>
## E14　技能の交換と複数資料の再確認（2027-01-01）

[設計](design.md#e14) · [判定条件](roadmap.md#e14) · [実装と呼出し](document-skills.md) · [テスト](../Tests/MochiwazaTests/SkillCatalogTests.swift)

### 一次資料と採否

- [Agent Skills 仕様](https://agentskills.io/specification)の名前と互換条件、[MCP のツール契約](https://modelcontextprotocol.io/specification/2025-06-18/server/tools)の列挙・構造化出力・呼出側の検査を参考にした。この用途は依存する操作と欄が確定しているので完全一致で検索・登録する。任意のフォルダの読込みやプロトコルサーバーは採用しない。両仕様への準拠や実装同士の速度比較は主張しない。
- [DoclingDocument の原本位置と表セル](https://docling-project.github.io/docling/reference/docling_document/)はページ、文字範囲、矩形、結合を別の情報として扱える。[W3C の Text Position Selector](https://www.w3.org/TR/annotation-model/#text-position-selector)も位置と原本の関係を扱う。変換器を取り替える際に文字単位の違いが残るため、本文・位置・引用を再照合する。画素位置と文字位置を混ぜず、横断するセルを暗黙に埋めない。Docling本体は今回実行していない。
- [PDFKit の文字層](https://developer.apple.com/documentation/pdfkit/pdfpage/string)と[Vision の文字認識](https://developer.apple.com/documentation/vision/vnrecognizetextrequest)は実行した。[Foundation Models の可用性](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/availability-swift.property)は `modelNotReady` だった。モデルの取得・推論はせず、交換先を模したコードの結果をモデル性能として扱わない。

### 比較と反例

変更前のCLIで金額・数量の行と英語の表は各 `abstain`。日付が異なる2資料は単独で各 `complete`。いずれも既存仕様通りで、技能の分離と別資料を指定した比較が必要だった。

| 入力と指標 | 対照 | 今回の観測 |
| --- | --- | --- |
| [既存の公開資料由来](../research/public-meetings.json)の日英見出し20件。保存した接頭辞と文字列を連結して日付の候補または理由を比較 | 通常 v1 は追加確認用の期待値と1/20一致 | 会議再確認は20/20。候補14、判読不能5、欠落1。明示値への昇格0。既存の日付確認を再利用した効果で、v1 の誤り率ではない |
| 合成した日英各80表。20個の数値に1行、同値、異値、通貨空欄を組み合わせ、金額と数量の状態・正規値を別採点 | 同じ処理の先頭行だけで240/320 | 全行で320/320。明示単位を持つ限定書式。未知の書式での精度は未測定 |
| 合成8枚。日英の件名・日付・金額・数量を1行ずつ別々のPDFに描画し、ページごとにUTF-8全文と許可原文を照合 | PDFKit 8/8一致 | Vision 3/8一致。空白・字形を補正せず不一致5件は交換前に拒否。正本のない画像での自動確定率とは異なる |

PDFは1枚ずつメモリ上で作成。初回はPDFDocumentの保持に問題があり、Visionの既定処理も実行エラーとなった。文書を保持し、1200×150画素、CPU指定、言語補正なしの accurate で再測定。生成を除き、描画を含む Vision は初回184 ms、続く7件は約38〜51 ms。PDFKit は約1.7〜2.1 ms。撮影・外部API・実データの送信なし。

専門レビュー後の反例は修正前に2試験で10アサーションが失敗した。数量欄に見出しの語が混ざると金額差が消え、幅の広い表で対象列を見失った。さらに、同じ資料に読めない行と有効な値があると別資料との異値を見落とした。見出しとして確定できない行でも独立した既知列を確認し、読めた値を比較専用に分離した。修正後は両試験が通り、合意には使わない。交換試験は異版、Unicode 正規化、矛盾位置の省略、未知・重複キー、サイズ超過、違うページ、不正区間、欄の欠落の9例を拒否。

### 処理時間と費用

Apple Swift 6.4.4、arm64、release、同一プロセス、1ジョブ。1ページに5項目を持つ合成文、10ページでは同じ内容を各ページに置く。各方式を交替し最初の10件を除いた各200件、合計2,400件。呼出しと検査を計時し、戻り値を毎回照合。次の各セルは実時間中央値 / p95 / 1正答あたりの平均プロセスCPU時間で、単位はµs。

| 技能 | ページ | 内蔵 | 交換 | 再利用 |
| --- | ---: | ---: | ---: | ---: |
| 会議 | 1 | 17.5 / 64.5 / 24 | 95.5 / 318.8 / 126 | 6.3 / 22.6 / 9 |
| 会議 | 10 | 63.3 / 189.7 / 82 | 196.6 / 516.1 / 250 | 17.6 / 54.5 / 23 |
| 金額・数量 | 1 | 8.9 / 30.1 / 12 | 70.0 / 202.0 / 89 | 6.1 / 23.6 / 9 |
| 金額・数量 | 10 | 36.3 / 106.1 / 49 | 143.7 / 340.0 / 160 | 17.3 / 44.8 / 22 |

交換は内蔵処理を登録した合成アダプタで、候補生成・JSON・独立の再計算を含む。内蔵成果物は会議498/517バイト、金額・数量400/419バイト。再利用は同じ処理先・全項目解決済みの同じ版に限定し、選択の再照合を含む。共有機の並行負荷があり、外部の製品やモデルへの速度優位は未評価。外部料金の発生なし。電力・端末償却・変換費・人の再確認時間はこの表に含めていない。

### 再現

[SkillReplay](../research/SkillReplay.swift) と [ConversionReplay](../research/ConversionReplay.swift) は検証専用。リポジトリ直下から次を実行する。検証先で利用できる Python の[依存](../requirements-dev.txt)と actionlint が必要。デバイスや処理系による可用性の差は未測定として残す。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" bash scripts/ci.sh ci
~/.local/bin/verify-tmp run "$V" bash -e -s <<'CHECK'
D="$VERIFY_TMP/tmp"
for name in SkillReplay ConversionReplay; do
  swiftc -j 1 -O -swift-version 6 -parse-as-library -module-cache-path "$D/clang" \
    -I "$D/build/release/Modules" "$D/build/release/Mochiwaza.build/"*.swift.o \
    "research/$name.swift" -o "$D/$name"
  "$D/$name" > "$VERIFY_LOGS/$name.log"
  cat "$VERIFY_LOGS/$name.log"
done
CHECK
```

集計は `/Volumes/Satechi/Codex/Research/mochiwaza-e14-v-baf40bb6391a44d2/results/summary.json`。[取込5ファイルの順序](../research/standalone.md#suisui-に渡す変更)での長さ付きSHA-256は `b9283e3af9265641588f18f03460694b498201f7730bd6be276658ec44f05ce2`。変更した共有ファイルは `MeetingExtraction.swift` のみ。既存の呼出例は [E13](#e13) を維持する。

<a id="e13"></a>
## E13　探索で確かめられなかった項目（2026-12-31）

[設計](design.md#e13)・[再評価条件](roadmap.md#e13)・[実行する比較と反例](../Tests/MochiwazaTests/MeetingReviewNeedsTests.swift)

| 一次資料 | 記事が報告したこと | この製品での判断 |
| --- | --- | --- |
| [LayerX の開発基盤](https://tech.layerx.co.jp/entry/why-we-built-our-background-agent) | クラウド上の開発環境を提供し、作業履歴を今後の改善につなぐ構想を示す。PR作成割合は普及の指標。 | 失敗をテストに残す。ホスト外での作業実行と履歴保存は扱わない。PR数を正解率に換算しない。 |
| [アラート対応](https://tech.layerx.co.jp/entry/haro-alert-loop) | 過去の調査の繰り返しや検索漏れから、事象の知識と巡回方法を分けた。同じ学びが2回出たら手順に反映し、設定変更等は人に委ねる。 | 同一項目の繰り返しはまとめる。別の原因の同定はできない。反復だけで抽出規則を変えると誤認も固定されるため自動変更を見送る。 |
| [探索的テスト](https://tech.layerx.co.jp/entry/haro-et-agent) | 画面操作とログ等による再検査を分け、未確認点を次回に渡す。47シナリオ・9ラウンド、13仕様中10件を画面で確認したとの報告。 | 観点の持越しを採用。今回の追加検査は同一原文の再読なので独立の事実確認ではない。記事のモデル別費用や成功率は流用しない。 |

### 比較した範囲

変更前に既存の局所ポートと追加日付確認で、日英各5件を再生した。欠落、正常、別見出しの判読不能、別見出しとの矛盾、通常ラベル同士の矛盾。別見出しの問題4件が v1 では `complete` でも追加確認で保留された。変更後も10件の状態・理由・追加確認は一致した。既存ホストにも追加確認と版照合があり、実際に4件の誤操作があったという意味ではない。

本比較は日英各12件。1会議の合成資料、許可ページ2・7を逆順で入力、予算2、要求版 snap-1、必要な版表示2。正解は先に指定した再確認項目・理由・再読する文字列。全72項目中30項目が未確認。3方式に同じ入力を与えた。**haro の実行は含まない**。

| 方式 | 未確認の項目名を回収 | 不要な項目 | 引き継げる根拠 |
| --- | ---: | ---: | --- |
| 現行 v1 の gaps だけ | 20/30 | 0 | 理由。該当する値の原文位置は含まない |
| 記事から作った比較用の規則 | 30/30 | 0 | 未確認の名前を集合に残す。v1 の gaps に既存の日付確認で候補なしの項目と指定版不一致を追加 |
| 新しい組込補助 | 30/30 | 0 | 30件の理由と必要ページ、位置28箇所を UTF-8 の原文まで再照合 |

位置は項目数とは別。矛盾は最初の異なる値2件、判読不能は代表行、版表示の不一致は該当値。v1 で欠落し別見出しにだけ候補があればその位置を参考に残す。無記載は位置0件で調べた範囲を示す。欠測は無記載に数えない。古い要求版、別資料、正規化による改変、必要ページ不足、重複、空集合、1 MiB超過の7件は例外。初版の異なる件名を100回の同値反復で隠せず、改版後は解消・再発を再計算した。

### 組込と再現

```swift
let needs = try MeetingExtraction.reviewNeeds(
    input, context: context, sourceRef: current.documentId,
    currentRevision: current.revision, requiredPages: [1: current.summary],
    requiredEdition: target.requiredRevision)
```

ホストが先に対象会議・業務ID・範囲・権限・現行版を確認する。上の1ページは例。許可した全ページを指定する。`needs.context` は呼出時の識別子と要求版。`needs.requiredPages` は調べた番号全体。`items[].evidence` はページ番号とスカラー範囲だけで、再読には同じ版の同じテキストが必要。次回も許可と版を確認して再計算する。件名や開催日の業務上の期待値、版表示と要求版の対応、受領・操作可否はホストが照合する。誤った原本の選定、未対応の見出し、同じ紙面に混在する別会議は解決しない。

macOS arm64、Swift 6.4.4、Python 3.13。リポジトリ直下で [専用領域](../AGENTS.md) を用意し、次を実行する。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" swift test -c release --jobs 1 --disable-automatic-resolution \
  --build-system native --scratch-path "$V/tmp/build" --cache-path "$V/tmp/cache" --filter MeetingReviewNeedsTests
~/.local/bin/verify-tmp run "$V" bash scripts/ci.sh ci
```

### 言語境界の判断

[Node-API](https://nodejs.org/api/n-api.html#implications-of-abi-stability) は Node.js 間の互換性に利点がある。外部ライブラリまで保証せず、[UTF-8 取得](https://nodejs.org/api/n-api.html#napi_get_value_string_utf8)でバッファ不足なら切り詰め得る。[Swift の C 互換関数](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0495-cdecl.md)は Swift 6.3 から利用可能だが、文字列や配列を含む今回の構造は直接渡せない。バッファの所有と寿命、長さ、失敗時の解放、版ごとの配布が増える。ポインタに依存する同一プロセス呼出しに隔離の役割は持たせない。

release CLI に [既存例](../examples/request.jsonl) を渡し、各行の末尾 LF を除いた要求・応答を数えた。UTF-8 で220・382バイト、UTF-16 で206・378単位。これは JSON を渡す場合のデータ量で、コピー回数や ABI の時間差を測った値ではない。既存 Swift ホストには新たな変換が不要。Node・C の直接利用先が特定されていないため両方とも見送り。共通計測は統合側に分ける。

<a id="e12"></a>
## E12　技能の指示と根拠を別にする

2026-12-31 に次の固定版の文書・コード・試験を確認した。実行した範囲は[工程の比較](../research/stages.md)の5箇所。上流テストの通過や製品全体の比較を意味しない。[採否](design.md#e12)と[再検査の条件](roadmap.md#e12)を参照。

### O6　Noodle 82d2921

- [工程の仕様](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/docs/concepts/scheduling.md#L62-L80)は `do`、`prompt`、`extra_prompt` を分ける。[内部型](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/internal/orderx/types.go#L31-L42)には `task_key` と `skill` がある。[工程の進行](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/orders.go#L78-L121)や[再開時の未引継ぎ工程の差戻し](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/reconcile.go#L198-L225)はホスト向け。技能指定と作業の分離だけを採用する。進行中の工程を選ぶ規則では根拠を認証できない。
- [登録簿の検証という説明](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/docs/concepts/scheduling.md#L11)には条件がある。[検査の委譲先](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/internal/orderx/orders.go#L203-L245)は不適合な工程を落とし、キーが空で指示があれば認める。[技能束の取得](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/dispatcher/skill_bundle.go#L19-L96)でも技能不在の警告とファイル読込失敗は異なる。[技能の試験](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/dispatcher/skill_bundle_test.go#L126-L158)と[進行の試験](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/orders_test.go#L693)を確認。全経路で技能が必須とは解釈しない。
- [起動準備](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/cook_spawn.go#L43-L82)と[本文生成](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/util.go#L14-L41)で計画・技能・指示・理由・補足・再開情報を組み合わせる。[補足の上限](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/internal/orderx/orders.go#L256-L282)は1,000 rune。[順序試験](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/util_test.go#L89-L112)の通り補足は独立の文脈として残る。要約や再開には有用でも、文字数上限は根拠選択にならない。抽出への一括注入は見送る。

### O7　TAKT 1157cb9

- [工程の facet](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/docs/workflows.ja.md#L64-L106) は役割、方針、知識、指示、編集設定、最低権限、出力を別々に宣言する。[解決の試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/facet-resolution.test.ts#L80-L107)は上書きと種別を区別する。この分担を固定契約で採用。設定ファイル探索は不要。[権限の説明](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/docs/workflows.ja.md#L1140)と[編集ツール判定](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/infra/providers/allowed-tool-edit-policy.ts#L43-L47)・[試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/allowed-tool-edit-policy.test.ts#L151-L158)から、編集名の除外を実権限の保証には使わない。
- [入力報告の仕様](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/docs/workflows.ja.md#L1027-L1076)と[宣言検証](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/report-input-contract.ts#L64-L107)を照合。[生成元と実行証拠](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/instruction/declared-report-inputs.ts#L80-L99)を要求し、[必須名・固定版の解決](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/instruction/declared-report-inputs.ts#L195-L245)では同名の複数候補や実行の食い違いを拒否する。[未完了・同名の古い版の試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/it-declared-report-inputs.test.ts#L258-L467)、[並列の衝突試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/it-report-input-contracts.test.ts#L608)も確認。必須集合の指定を採用し、原文も照合する。
- 固定版を持たない旧実行では公開本文を解決し、[継承入力の併合](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/engine/StepExecutor.ts#L1660-L1669)では上書きされない名前が残る。宣言が全入力の隔離を保証するとは扱わない。[長文の展開](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/instruction/prepared-instruction.ts#L42-L54)は8,000 UTF-16単位までで続きの参照を付ける。読戻し権限を持たない抽出では先頭だけを採用できない。

<a id="e11"></a>
## E11　縦書きの日付の桁落ち

[Tesseractの領域分割](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)の単一行と単一語を、数字の外側の余白を変えて同じ画素に適用した。信頼度は正解確率とみなさない。初回に[笛吹市議会だより52号](https://www.city.fuefuki.yamanashi.jp/documents/1120/59f2d0c626a0f.pdf#page=13)で桁落ちがあり、処理を修正。最終評価は[64号](https://www.city.fuefuki.yamanashi.jp/documents/6357/gikaidayori64_2.pdf#page=2)・[68号](https://www.city.fuefuki.yamanashi.jp/documents/6858/huehukisigikaidayorirokuzyuuhatigou.pdf#page=2)。[検証用の採否と記録](../research/vertical-days.md)を参照。

<a id="e10"></a>
## E10　日本語の会期日程

- **O9**　[Tesseractの分割指針](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)・[モード定義](https://github.com/tesseract-ocr/tesseract/blob/main/include/tesseract/publictypes.h)・[固定モデル](https://github.com/tesseract-ocr/tessdata_fast/tree/4.1.0)。PSM 6は複数行、7は単一行、5は縦配置の比較に使った。表の罫線検出と日付の解釈は共通の評価側で処理し、エンジン単体の公表性能としない。
- **D10**　鹿児島市議会の[会期日程](https://kgohara.hateblo.jp/entry/20240605)と[変更後](https://kgohara.hateblo.jp/entry/20261203)のJPEGで、月の省略と1セル内の複数会議を検査。[笛吹市議会だより50号](https://www.komei.or.jp/km/fuefuki-nakagawa-hideya/files/2018/01/1ef4c9702b0405ad4ce6caaabf07cda6.pdf#page=2)の文字層のないページを調整に、[51号](https://www.komei.or.jp/km/fuefuki-nakagawa-hideya/files/2018/01/6d42eaeffb0d80f40ec9dd6efc7d3c6b.pdf#page=3)の画素を最終評価に使用。[全資料と比較値](../research/schedules.md)を参照。開催や受領の実績には使わない。

<a id="e9"></a>
## E9　会合履歴と画像上の見出し

[連続6年の公表記録](https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm)と[英国の理事会一覧](https://www.penninecare.nhs.uk/boardmeetings)から[非機微な特徴だけを抽出](../research/meeting_history.py)。[固定入力](../research/meeting-history.jsonl)、[同じ条件での再生](../research/longitudinal.py)、[数値と制約](../research/longitudinal.md)、[判断](roadmap.md#e9)を追跡できる。

- **O6**　[TextFSM](https://github.com/google/textfsm/wiki/TextFSM) は2種の既知レイアウトで比較に採用。位置、暦、矛盾判定の補助処理まで含めて測定。契約全体の代替は見送る。
- **O8**　[Tesseractの領域分割](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)と[英語の軽量モデル](https://github.com/tesseract-ocr/tessdata_fast/tree/4.1.0)を[実OCR検査](../research/ocr_replay.py)に限定採用。[Vision](https://developer.apple.com/documentation/vision/vnrecognizetextrequest)と同じ[ラベル位置・画素条件](../research/HeadingOCR.m)を使用した。Visionは認識段階で失敗し、精度を比較できなかった。

<a id="e8"></a>
## E8　公開会議資料の見出しと日付

[11 URL・転記と結合の区別・公表値と実測](../research/public-meetings.md) · [20件と期待値](../research/public-meetings.json) · [合成60件と比較器](../research/public_meetings.py) · [採否](roadmap.md#date-review)

- O6 [TextFSM](https://github.com/google/textfsm) はテンプレート、O7 [ripgrep](https://github.com/BurntSushi/ripgrep/blob/15.1.0/README.md) は行検索の比較に使用。補助処理で原文位置と暦日判断を揃えた。候補行は公開19・合成110で両者一致。公式資料で確認したripgrepの536一致・0.082秒はソースコード検索の値で、会議日の速度比較には使えない。
- O1 [Docling 表1](https://arxiv.org/pdf/2408.09869#page=5)は変換前のPDF処理に関する参考値。表由来7件は手動で列を対応付けたため、自動で同じ位置や意味を復元できるか未確認。

## E7　独立した検査と競合の実行

[測定表・コマンド・配布物と制約](../research/standalone.md) · [比較コード](../research/compare.py) · [採否](roadmap.md#比較から決めたこと)

- **O6 比較に限定**　[Google TextFSM](https://github.com/google/textfsm) の [2.1.2 配布元](https://pypi.org/project/textfsm/#files) と [ParseText・_CheckLine](https://github.com/google/textfsm/blob/c6da293c45d6a172eedc15f868ad6e87c42ba13f/textfsm/parser.py#L897-L990) を照合。行ごとに候補を残せたが原文のスカラー範囲、会議への帰属と理由は今回のテンプレートから得られない。
- **O7 比較に限定**　[ripgrep 15.1.0 JSON 出力](https://raw.githubusercontent.com/BurntSushi/ripgrep/15.1.0/crates/printer/src/json.rs) のバイト位置を元ページのスカラー位置に直して照合。変換後の284件は一致したが、LF以外の行境界を含む一般の v1 の置換には追加処理が必要。
- [GitHub Actions の権限と参照固定](https://docs.github.com/en/actions/reference/security/secure-use)に従い、[checkout](https://github.com/actions/checkout/commit/d23441a48e516b6c34aea4fa41551a30e30af803) と [setup-python](https://github.com/actions/setup-python/commit/ece7cb06caefa5fff74198d8649806c4678c61a1) はコミット固定。[actionlint](https://github.com/rhysd/actionlint/releases/tag/v1.7.12) でローカルの構文を検査する。実際のホスト環境での実行は別検証。

## 統合の参照点

[旧ホストの計画入口](https://github.com/albert-einshutoin/Suisui/blob/1f0d6f8ce79211064861bae2649fecd482508f12/Sources/SuisuiCore/Planning/LLMProvider.swift#L3-L6) と [応答検査](https://github.com/albert-einshutoin/Suisui/blob/1f0d6f8ce79211064861bae2649fecd482508f12/Sources/SuisuiCore/Planning/ActionPlanResponseParser.swift#L15-L61) は旧記録の固定参照（1f0d6f8c）。今回は再検証していない。検査順だけを参考にし、計画用の型やDBには依存しない。従来の同名異版、かすれ、転送指示の3例を[統合試験](roadmap.md#統合試験)に残す。
