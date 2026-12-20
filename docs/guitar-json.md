# ギターフレーズ JSON v2

[GuitarOptimization](../LeanGuitar/GuitarOptimization.lean) の `generateOptimal` が選んだ運指付きフレーズを [GuitarJson.lean](../GuitarJson.lean) で書き出す。外部ライブラリは不要。

```sh
lake build guitar-json
.lake/build/bin/guitar-json c11 13 > phrase.json
.lake/build/bin/guitar-json c11 13 --shift-only > previous.json
```

ビルドと実行を分けると、ビルドログがファイルに混ざらない。第1引数は `cXY`。X は開始ボックス番号（1〜5）、Y は使用する3弦のうち最も細い弦の番号（1〜4）。例えば `c11` は B1〜B3、1〜3弦。第2引数は正の音数。長さは固定していない。全候補を列挙するため、長くすると時間とメモリの消費が急増し得る。

成功時は終了コード 0 で、標準出力に UTF-8 の JSON オブジェクトを1件出す。解なしは 1、引数不正は 2。いずれの失敗時も説明は標準エラーに出し、標準出力は空になる。終了コード 0 のときだけ描画に進む。

## 評価方法

標準は移動と反復の合計を最小化する。末尾に `--shift-only` を付けると従来の移動コストだけで選ぶ。どちらも有効性の条件と列挙順は同じ。同点では先頭の解を選ぶ。

v1 の `cost` は移動だけを表した。v2 では移動コストを `shiftCost` で読む。運指モデルの変更により旧版と数値が一致するとは限らない。両モードとも出力は v2 で、音の配列と描画方法は v1 と共通。

## データの読み方

| キー | 型 | 意味 |
|---|---|---|
| version | 整数 | 2。未知の版なら処理を止める |
| config | 文字列 | 入力した割り当て cXY |
| length | 正の整数 | 音数。入力値および notes の要素数と一致する |
| mode | 文字列 | 標準は combined、移動のみなら shift-only |
| cost | 0以上の整数 | combined では shiftCost + repetitionCost、shift-only では shiftCost |
| shiftCost | 0以上の整数 | 同一弦区間ごとの課金対象移動回数の二乗和と弦変更時の課金対象移動回数の和（下記参照） |
| repetitionCost | 0以上の整数 | 同じ (string, fret) の出現ペアすべての反復点の合計 |
| notes | 配列 | 左から演奏順。1要素が単音1つ。重複も保持する |

### shiftCost の計算方法

隣接音 a, b の position が異なり、かつ finger の組が (pinky, index) でない場合だけ課金対象の移動とする。小指を支点とした人差し指の伸縮は同一弦・弦変更のどちらでも無料。移動距離ではなく回数を数える。

同一弦の各最大連続区間について課金対象移動回数 m の二乗を加算し、弦変更時の課金対象移動ごとに1点を加算する。弦変更は無料でも区間を区切る。同一弦の開放弦は区間を区切らない。空列・単音は0点。

| 遷移（弦, fret, finger, position） | 課金 |
|---|---|
| (2, 11, index, 11) → (2, 9, index, 9) | あり |
| (2, 13, pinky, 11) → (2, 10, index, 10) | なし |
| (2, 13, pinky, 11) → (3, 10, index, 10) | なし（区間は区切る） |
| (2, 11, index, 11) → (3, 0, openString, 8) | 1点 |

最後の例はコスト計算単体の例であり、現在の20割り当ての有効フレーズではない。

```python
def shift_cost(notes):
    total = moves = 0
    for a, b in zip(notes, notes[1:]):
        charged = (
            a["position"] != b["position"]
            and (a["finger"], b["finger"]) != ("pinky", "index")
        )
        if a["string"] != b["string"]:
            total += moves ** 2 + int(charged)
            moves = 0
        elif charged:
            moves += 1
    return total + moves ** 2
```

この規則はリリース v0.1.0 の実装に既に含まれていた。旧仕様書には伸縮免除の記述が欠けていた。JSON形式・評価関数・version は変更しない。

### repetitionCost

反復点は出現した音順の差が1〜2なら3点、3〜4なら2点、5以上なら1点。間に別の弦が入っても数える。指やポジションは無視する。例えば2、4、8音目に同じ場所を使うと、差が2、6、4の3組で 3 + 1 + 2 = 6 点になる。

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

index は fret = position、pinky は fret = position + 2 または + 3。openString は fret = 0 で、現在の20割り当てには出現しない。チューニングは1弦から E4、B3、G3、D3、A2、E2。音価、拍子、テンポ、奏法記号は含まない。

## AIに渡す描画指示

1. JSON をプログラムで読み込み、必須項目と型、音数、弦番号、運指とフレットの対応を検査する。不整合は報告して止める。手作業での転記や運指の再計算はしない。
2. SVG などをコードで描画する。上から1〜6弦の6本を常に表示し、配列順に左から等間隔で1音1列とする。各列の string 番目の線に fret を十進表記で1つだけ置く。2桁でも1列に収め、折り返し後も順序を保つ。指・ポジションを表示する場合は別段に置く。拍や休符を推測しない。
3. 保存した SVG を読み直し、実際の数字のテキストとその座標から、段、列、弦番号、フレットを復元する。元データを埋め込んだ属性だけで検査しない。全列の (string, fret) が notes と順序を含め一致することを照合する。指とポジションを表示した場合はそれらも照合する。
4. 最終画像で数字の重なりや欠けを確認する。検査した音数と差異の件数を報告し、未実施の検査は明記する。

Lean の完全性と最適性の証明は生成結果まで。JSON への変換、SVG の配置、画像への描画は形式証明の範囲外。

## 出力テスト

ビルド後にリポジトリのルートで `python3 tests/test_guitar_json.py` を実行する。c11 の11・13・15音について音数・弦・運指・音程・コスト内訳を検査し、13・15音で両モードを比較する。あわせて、解なしと引数不正の終了コードも確認する。

CIでは生成済みの全20件について、アップロード前に `python3 tests/test_guitar_json.py --directory generated-json` を実行し、notesから独立に再計算した shiftCost、repetitionCost、cost を照合する。リリースZIPを展開したディレクトリにも同じ検査を実行できる。
