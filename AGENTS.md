# Mochiwaza の設計相談

日本語で回答する。新しいチャットでも、設計や仕様の相談は [設計書の「担当と連携」](docs/design.md) から再開する。前のチャットやSuisuiのチェックアウトは不要。

- 本製品が担う操作は `agents/extract_meeting/v1`。現在の挙動は [契約](docs/contract.md)、[スキーマ](contracts/v1/schema.json)、[適合例](contracts/v1/cases.json) と実装から答える。目的、分担、回答済みの前提を聞き直さない。
- 技術的に比較できる点は [設計書](docs/design.md) と [ロードマップ](docs/roadmap.md) を基に、反例・測定方法・推奨案を示す。未決の比較項目をそのまま質問一覧にしない。推奨案を合意や実装済み機能と混同しない。
- 未解決の判断が今の依頼に影響し、本人の選好や権限に依存するときだけ、具体例と選択の影響を添えて一度に一問に絞る。必要な承認は維持する。
- 設計書を更新するときは「担当と連携」に決定と理由を残し、解消した論点を外す。入出力や責任分担が変わる場合は、ホストとの互換性と影響範囲も記す。

## 単体の開発とCI

この表と [scripts/ci.sh](scripts/ci.sh) が検査入口の正本。macOS 14+、Swift 6、Python 3.13、[検査依存](requirements-dev.txt)、actionlint 1.7.12 を用意する。GitHub Actions は actionlint の導入前に Go 1.26.x を用意する。ローカルで actionlint が導入済みなら Go は不要。[導入](README.md)・[配布準備](docs/distribution.md)・[合成例の比較](research/standalone.md)を参照。ホストのチェックアウト・認証・実データは不要。

| 目的 | リポジトリ直下での実行 |
| --- | --- |
| 完全検証、main | `bash scripts/ci.sh ci`。選択器を経由せず、生成照合、リンク、選択器試験、actionlint、Swift release 試験とビルド、適合・通信、E6、配布物の起動まで。 |
| PR、予定表示のみ | `BASE_SHA=<比較元の40桁SHA> bash scripts/ci.sh ci-pr`。末尾を `ci-plan` にすると表示のみ。検査失敗の再選択はしない。 |
| 設計資料 | `bash scripts/ci.sh ci-docs`。ローカルリンク・見出し・コードフェンスを確認する。 |
| 信頼境界・CLI一往復 | `bash scripts/ci.sh ci-security`。全Swift試験と適合・通信、交換検査、範囲・矛盾の対比較。GUIはなくUI試験は対象外。 |
| 規則変更時の追加検査 | `bash scripts/ci.sh ci-proof`。Lean 4.37.1 で[7定理と破壊例](research/proof/Apply.md#rules)を検査。必須のときは処理系の不在を合格としない。 |
| 未署名の配布候補 | `bash scripts/ci.sh dist`。完全検証と同じ内容を実行しアーカイブと照合値を残す。公開しない。 |

[選択器](scripts/plan.py)は作業ツリーがクリーンで、merge-base から HEAD までの変更が既存の `docs/design.md`、`docs/references.md`、`docs/roadmap.md` の変更だけの場合に限り `ci-docs` を選ぶ。未指定・空・未知・差分取得失敗・削除・移動・追加・不正形式・基盤や契約の変更はすべて `ci`。リポジトリ外のパスを実行しない。

[GitHub Actions](.github/workflows/ci.yml) は main への push と全 PR で `verify` を実行。必要なチェックはこのジョブで、ブランチ保護の設定は別途管理する。権限は contents 読取りだけ。認証情報は保持せず、依存キャッシュは pip のみ。同一 PR の旧実行を停止する。macOS 専用のため `ci-act` は設けない。ローカル検証で hosted の成功、署名や公開を代替しない。

この Mac では空きを確認し、検証ごとに `V=$(~/.local/bin/verify-tmp new) || exit 1` で専用領域を作ってパスを記録する。例えば `~/.local/bin/verify-tmp run "$V" bash scripts/ci.sh ci` とする。生成物は `$V/tmp`、保存が必要な検証ログは `$V/logs` に置く。恒久成果物・作業コピー・秘密は置かない。完了点検後だけ `~/.local/bin/verify-tmp finish "$V"` を使う。別環境の既定作業先は `.build/ci`。
