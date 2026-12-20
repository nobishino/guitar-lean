# guitar-lean

レギュラーチューニングのギターで弾く B♭ マイナーペンタトニックのフレーズを、Lean 4 で生成・検証する。隣接する3弦と3ボックスの組み合わせを指定し、指定音数で運指コストが最小の解を1つ選ぶ。

## 実行

Elan と Python 3 を用意する。Lean のバージョンは [lean-toolchain](lean-toolchain) で指定している。Python はテストだけで使う。

```sh
lake build
.lake/build/bin/guitar-json c11 11 > phrase.json
python3 tests/test_guitar_json.py
```

`c11` は B1〜B3 と1〜3弦、最後の `11` は音数を表す。全探索のため、まず短い例から試す。終了コード 1 は解なし、2 は引数不正。成功時の出力は [JSON v1 仕様と TAB 描画手順](docs/guitar-json.md) を参照。

## コードと証明を読む

1. [GuitarPhrases.lean](LeanGuitar/GuitarPhrases.lean) で音高と指板を定義し、音楽的条件と運指条件を `ValidFingered` にまとめる。`generate` が探索し、`generate_sound` が健全性を示す。
2. [GuitarOptimization.lean](LeanGuitar/GuitarOptimization.lean) の `fingeringCost` は、現在の20通りの割り当てでは同じ弦を続けて弾く区間ごとにポジション移動回数を二乗して足す。`generateOptimal` は最小コストの候補を選び、同点なら列挙順の先頭を返す。
3. `generate_complete` は、指定した割り当てと音数で仕様を満たすすべてのフレーズが列挙されることを示す。`generateOptimal_globally_minimal` は、解が返れば、そのコストが同じ条件を満たすどの解のコスト以下でもあることを示す。
4. [GuitarJson.lean](GuitarJson.lean) が生成器を直接呼び出す。JSON への変換や TAB への描画、実際の演奏者にとっての弾きやすさは形式証明の対象外。

## 検証

```sh
lake build
for file in LeanGuitar/*.lean LeanGuitar.lean GuitarJson.lean; do
  lake env lean -DwarningAsError=true "$file" || exit 1
done
python3 tests/test_guitar_json.py
```

## 由来

[lean-study の移行時点](https://github.com/nobishii-agents/lean-study/tree/7fe698cbe7794c63bac0306c11cab8e42cedd01b) からギター関連のコードを分離した。移行前の履歴はリンク先で参照できる。
