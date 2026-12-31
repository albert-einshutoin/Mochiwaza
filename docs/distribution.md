# Mochiwaza の配布準備

対象は macOS 14 以降のビルドしたCPU向けCLI。Swiftライブラリはソースを SwiftPM で直接組み込む。今回の開発版は `0.1.0-dev.1`。別の製品・実行サービス・Python・モデルの同梱は不要。外部公開、署名、公証、他CPUや最小OS実機での検証はこの手順に含まない。

## 候補を作る側

- 製品版は `Product.version`、操作版は `agents/extract_meeting/v1`。開発版の番号は未公開の初期値。配布前に製品版を確定して文書と合わせる。既存の読取側が拒否する変更には別の操作版が必要。
- 開発環境で `bash scripts/ci.sh dist` を実行する。完全検証後に新規フォルダを表示する。標準の作業先は `.build/ci`。専用の一時領域を使う環境ではその領域を優先する。
- `mochiwaza-<製品版>-macos-<CPU>.tar.gz` と隣の `.sha256` が対象。CLI、MITライセンス、この説明、スキーマ、適合例、例題以外を入れない。圧縮後に全ファイルを読み戻し、アーカイブ中のCLIで例題の答えを検査する。生成時刻を含むため毎回同じハッシュになる保証はない。
- 公開を別途判断する際は配布元の確認、署名・公証、対象OSとCPUでの起動、最終配布物のハッシュ再発行を行う。このローカル手順は公開を伴わない。

## 検査済みの候補を試す側

信頼できる経路で渡された候補について、同じフォルダで次を実行する。ハッシュだけでは配布元の真正性を確認できない。OSの実行制限は解除しない。

```sh
archive=mochiwaza-0.1.0-dev.1-macos-arm64.tar.gz
shasum -a 256 -c "$archive.sha256" &&
mkdir mochiwaza-check &&
tar -xzf "$archive" -C mochiwaza-check &&
cd mochiwaza-check &&
./mochiwaza --version &&
./mochiwaza < examples/request.jsonl
```

CPU に合わせてファイル名を変更する。例題の答えは `contracts/v1/cases.json` の `jp`。CLI はローカルの UTF-8 JSON Lines で選択済みテキストを読む。ホストが単一会議・対象範囲・権限・版を照合し、照合できなければ利用を止める。`complete` だけでは受領や送信を決定できない。
