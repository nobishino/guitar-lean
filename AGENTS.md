# guitar-lean の開発

- 説明とコメントは日本語で書く。Lean の版は lean-toolchain に合わせる。
- 指板と生成条件は LeanGuitar/GuitarPhrases.lean、コストと最適化は LeanGuitar/GuitarOptimization.lean に置く。CLI は生成器を直接利用する。
- 証明を sorry や追加の公理で置き換えない。生成条件や探索を変えたら健全性・完全性・最適性の定理がどこまで成り立つか再確認する。
- JSON 形式を変えたら docs/guitar-json.md と tests/test_guitar_json.py も更新する。
- README の検証手順を実行し、実行できなかった項目は報告する。
