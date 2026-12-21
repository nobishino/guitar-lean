# ギターフレーズ JSON v3

[GuitarOptimization](../LeanGuitar/GuitarOptimization.lean) の `generateOptimal` が選んだ運指付きフレーズ、または `example13` の具体例を [GuitarJson.lean](../GuitarJson.lean) で書き出す。外部ライブラリは不要。

```sh
lake build guitar-json
.lake/build/bin/guitar-json c11 13 > phrase.json
.lake/build/bin/guitar-json c11 13 --shift-only > previous.json
```

ビルドと実行を分けると、ビルドログがファイルに混ざらない。第1引数は `cXY`。X は開始ボックス番号（1〜5）、Y は使用する3弦のうち最も細い弦の番号（1〜4）。例えば `c11` は B1〜B3、1〜3弦。第2引数は正の音数。長さは固定していない。全候補を列挙するため、長くすると時間とメモリの消費が急増し得る。

成功時は終了コード 0 で、標準出力に UTF-8 の JSON オブジェクトを1件出す。解なしは 1、引数不正は 2。いずれの失敗時も説明は標準エラーに出し、標準出力は空になる。終了コード 0 のときだけ描画に進む。

## 12キーで13音の例をすぐに試す

```sh
.lake/build/bin/guitar-json c11 13 --root e --example > e-c11.json
python3 tools/render_phrase.py --root e e-c11.json
```

`--root` は `c cs d eb e f fs g gs a bb b`（省略時は `bb`）。JSON v3の形式を保つため、生成と描画で同じキーを指定します。開放弦を含む最低位置を使います。

`--example` は13音限定で、Leanで検証した具体例を返します。通常の最適化や `--shift-only` では候補を全列挙します。開放弦は1状態ですが、音数を増やすと探索量は急増します。`--shift-only` との併用はできません。

## 評価方法

標準は移動と反復の合計を最小化する。末尾に `--shift-only` を付けると従来の移動コストだけで選ぶ。どちらも有効性の条件と列挙順は同じ。同点では先頭の解を選ぶ。

評価関数は生成器の内部仕様であり、JSONには評価方式や点数を含めない。`--shift-only` は比較実験用のCLIオプションとして維持する。配布ZIPは標準の評価方式で生成する。

v3 は v2 から mode、cost、shiftCost、repetitionCost を削除した非互換変更。notes の形式は変更しない。v0.1.0 の旧JSONは [当時の仕様](https://github.com/nobishino/guitar-lean/blob/v0.1.0/docs/guitar-json.md) を参照（伸縮免除の記載漏れについては HISTORY を参照）。利用者は version を確認し、評価関数を再実装しない。

## データの読み方

| キー | 型 | 意味 |
|---|---|---|
| version | 整数 | 3。未知の版なら処理を止める |
| config | 文字列 | 入力した割り当て cXY |
| length | 正の整数 | 音数。入力値および notes の要素数と一致する |
| notes | 配列 | 左から演奏順。1要素が単音1つ。重複も保持する |

各音の形式例（1音分の説明用）

```json
{"string":2,"fret":11,"finger":"pinky","position":9}
```

| キー | 型 | 意味 |
|---|---|---|
| string | 1〜6の整数 | 実際の弦番号。1が最も細い弦 |
| fret | 0以上の整数 | ナットから数えたフレット番号。0は開放弦 |
| finger | 文字列 | index は人差し指、pinky は薬指・小指をまとめた区分、openString は開放弦 |
| position | 正の整数 | 人差し指の基準フレット。TABの数字には fret を使う |

index は fret = position、pinky は fret = position + 2 または + 3。openString は fret = 0。生成器は位置指定なしを position = 1 で表し、この値を移動の採点には使わない。レンダラーは旧版の開放弦データ（position が1〜19）も読み込める。B♭の20割り当てには出現しない。チューニングは1弦から E4、B3、G3、D3、A2、E2。音価、拍子、テンポ、奏法記号は含まない。

## AIに渡す描画指示

1. JSON をプログラムで読み込み、必須項目と型、音数、弦番号、運指とフレットの対応を検査する。不整合は報告して止める。手作業での転記や運指の再計算はしない。
2. SVG などをコードで描画する。上から1〜6弦の6本を常に表示し、配列順に左から等間隔で1音1列とする。各列の string 番目の線に fret を十進表記で1つだけ置く。2桁でも1列に収め、折り返し後も順序を保つ。指・ポジションを表示する場合は別段に置く。拍や休符を推測しない。
3. 保存した SVG を読み直し、実際の数字のテキストとその座標から、段、列、弦番号、フレットを復元する。元データを埋め込んだ属性だけで検査しない。全列の (string, fret) が notes と順序を含め一致することを照合する。指とポジションを表示した場合はそれらも照合する。
4. 最終画像で数字の重なりや欠けを確認する。検査した音数と差異の件数を報告し、未実施の検査は明記する。

Lean の完全性と最適性の証明は生成結果まで。JSON への変換、SVG の配置、画像への描画は形式証明の範囲外。

## 出力テスト

ビルド後にリポジトリのルートで `python3 tests/test_guitar_json.py` を実行する。c11 の11・13・15音についてスキーマ・音数・弦・運指・音程を検査し、13・15音で両CLI方式の出力を確認する。あわせて、解なしと引数不正の終了コードも確認する。

各CLI呼び出しについて、キー・config・音数・モード（`--root` や通常最適化が既定値かどうかも含む）・終了コード・経過秒を標準エラーに `[time]` で始まる1行として記録し、最後に遅い順の上位10件と全体の実時間を要約する。失敗したときも、それまでの計測結果を出してから終了する。

CIの20件は `python3 tools/generate_phrases.py --out-dir generated-json` で生成する。この生成と上の出力テストは互いに依存しないので、CIでは `tools/run_parallel.py` で同時に実行し、ログを `[json-test]`・`[generate]` で区別して両方の終了コードを確認する。config ごとの所要時間と終了コードを標準エラーに記録し、JSONには混ぜない。1件でも失敗すると対象の config を出して非ゼロで終了し、失敗した config の JSON は書き込まない。

CIでは生成済みの全20件について、アップロード前に `python3 tests/test_guitar_json.py --directory generated-json` を実行し、スキーマと演奏情報を検査する。評価関数の回帰検査はLean側で行う。リリースZIPを展開したディレクトリにも同じ検査を実行できる。
