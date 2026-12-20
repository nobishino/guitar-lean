# guitar-lean

**この11音、左手のポジション移動をもっと楽にできるでしょうか？**

![B♭マイナーペンタトニックの11音。上から1〜6弦。下段に運指と手の位置を表示](docs/figures/tab.svg)

ギターが手元にあれば、最初の4音を弾いてみてください。1弦の **6 → 9 → 11 → 9フレット** です。人差し指で6から9へ移動したら、9に人差し指を残したまま11に届きます。4音目も手の位置は9のままです。

この例では、濃い緑の **2音目と7音目** で手の位置が変わります。移動の負担を後で説明するルールで採点すると **2点**。低いほど好成績です。

このリポジトリでは、Lean 4 でフレーズを生成し、**同じ指板の範囲と音数で、条件を満たすどの候補も、選んだ解より低い点数にはならない**ことを証明しています。音の並びも運指も探索の対象です。同点の別解はあり得ます。

> Lean は、プログラムを書き、そのプログラムについての数学的な主張と証明も書ける言語です。ここでは「弾きやすい」を具体的な条件と点数に分けます。演奏者の好みやテンポによる難しさは、まだモデルに含めていません。

[自分で生成する](#実行) · [最初の定理を読む](#弦飛びの定理) · [最小性の証明を読む](#最小性の証明) · [コードの地図](#コードの地図)

## 実行

[Elan](https://github.com/leanprover/elan) を導入し、このリポジトリのルートで実行します。使う Lean の版は [lean-toolchain](lean-toolchain) に書かれています。Lake は Lean のビルドツールです。

```sh
lake build
.lake/build/bin/guitar-json c11 11 > phrase.json
cat phrase.json
```

![1弦から3弦の6〜14フレット。押さえられる12か所のうち今回使った7か所を濃色で示す](docs/figures/neck.svg)

- `c11` の最初の 1 は開始ボックス **B1**、次の 1 は範囲のいちばん細い弦 **1弦**。ここから連続する3ボックスと3本の弦を使います。
- 空白の後の `11` は **11音**。任意の正の音数を指定できます。長くすると探索量が急増するので、まずはこの例がおすすめです。
- コマンドの出力は [JSON](docs/guitar-json.md) です。冒頭の図はそのデータをTAB譜にしたものです。音価や拍子は指定していません。

**試してみよう。** 音数を `1` にするとどうなるでしょう？ 1音では3本の弦を使い切れないので解がありません。終了コードは成功なら 0、解なしなら 1、引数不正なら 2 です。

## TABの1列をLeanで表す

5音目を見てみましょう。2弦11フレットを、人差し指の位置を9に保って押さえます。

```json
{"string":2,"fret":11,"finger":"pinky","position":9}
```

```mermaid
flowchart TB
    A["FingeredNote  運指付きの1音"] --> B["note  指板上の場所"]
    A --> C["finger  使う指"]
    A --> D["hand  手の状態"]
    B --> E["guitarString = s2"]
    B --> F["fret = 11"]
    C --> G["pinky"]
    D --> H["position = 9"]
```

実際の [FingeredNote の定義](LeanGuitar/GuitarPhrases.lean#L376-L380) はこうなっています。

```lean
structure FingeredNote where
  note : Note
  finger : Finger
  hand : HandState
  deriving DecidableEq, Repr
```

`structure` は複数の値をまとめる書き方です。`note : Note` は「名前が note、型が Note の欄」と読みます。最後の行は、等しいかの判定やデバッグ表示を Lean に用意してもらう指定です。この型の値を演奏順に並べた `List FingeredNote` がフレーズです。

1弦6フレットと2弦11フレットは同じ高さの B♭ です。音高だけを記録すると、どちらを弾いたかが消えてしまいます。そこで [Note](LeanGuitar/GuitarPhrases.lean#L52-L59) に弦とフレットを記録し、必要なときに `pitch` で音高を計算します。

### 自分で計算してみる

ビルド後、リポジトリのルートに `Try.lean` を作り、次の3行を保存して `lake env lean Try.lean` を実行してみてください。

```lean
import LeanGuitar.GuitarPhrases
open LeanGuitar.Fretboard
#eval (pitch ⟨.s1, 6⟩, pitch ⟨.s2, 11⟩)
```

`⟨.s1, 6⟩` は「1弦6フレット」の `Note` です。`#eval` は式の計算結果を表示します。両方とも MIDI の音高番号 70 なので、結果は `(70, 70)`。2弦を12フレットに変えたら、どちらの数字がどう変わるでしょう？

## 候補に残る条件

### 音の進み方

![B♭、D♭、E♭、F、A♭、B♭の順に3、2、2、3、2半音。両方向に進める](docs/figures/scale.svg)

レギュラーチューニングで、B♭マイナーペンタトニックの**隣の音**へ上るか下ります。両端の先もオクターブをまたいで続きます。冒頭は B♭ → D♭ → E♭ → D♭。同じ音の連打や音飛ばしはできません。最初と最後は B♭ です。

### 3ボックスをどう数えるか

このモデルでは、1本の弦の上で隣り合うスケール音を2つ取ると、1ボックスのその弦での範囲になります。1弦だけを抜き出すと、次のように重なります。

![1弦のB1は6と9、B2は9と11、B3は11と13フレット](docs/figures/boxes.svg)

3ボックスを合わせると、各弦で4か所、3弦分で12か所です。条件は、指定した3本をすべて使い、さらに**低い側と高い側の端を少なくとも1回ずつ使う**ことです。両端は別の弦で構いません。冒頭の例では1音目の1弦6Fと8音目の2弦14Fが該当します。

開始ボックスは5通り、弦の組は4通り。この組み合わせ20通りを [Config](LeanGuitar/GuitarPhrases.lean#L194-L257) で表します。

### 手の位置と指

![2〜4音目で1弦9F、11F、9Fと弾いても、人差し指の基準位置は9のまま](docs/figures/hand.svg)

[条件 FitsHand と NaturalTransition](LeanGuitar/GuitarPhrases.lean#L383-L399) では、人差し指の基準フレットをポジションと呼びます。`index` は人差し指、`pinky` は薬指・小指をまとめた区分です。図の「人」「薬/小」に対応します。

| 動き | ルール |
|---|---|
| 1音を押さえる | 人差し指は基準位置、薬指・小指側はその2または3フレット先 |
| 人差し指と薬指・小指側を交替する | 手の位置を保つ |
| 人差し指を続ける | 同じ弦なら移動できる |
| 薬指・小指側を続ける | 禁止 |

開放弦の前後には手の移動制限を設けていません。現在の20通りに開放弦が含まれないことも [allowed_nonzero](LeanGuitar/GuitarOptimization.lean#L129-L131) で証明しています。

### 続けて弾いたときの条件

| 見る範囲 | 確かめること |
|---|---|
| 隣り合う2音 | フレット差は3以内。同じ弦か隣の弦へ進む |
| 連続する3音 | 3弦 → 2弦 → 1弦のように同方向へ続けて弦を移らない |
| 連続する3音 | 1音挟んで同じ高さに戻るなら同じ弦・フレットへ戻る |
| 同じ弦を続けて弾く区間 | 押弦する最高・最低フレットの差は5以内 |

弦の折り返しは可能です。最後の3音は **2弦 → 3弦 → 2弦** で、9音目と11音目はどちらも2弦11Fです。

## 弦飛びの定理

ここで一つ、コードを読む前に指板から証明を考えてみます。**隣のスケール音へ進み、フレット差が3以内なら、弦を飛ばせるでしょうか？**

レギュラーチューニングでは、隣の弦の開放音との差は5半音、3弦と2弦だけ4半音です。弦を1本飛ばせば、開放音の差は最低でも 4 + 5 = 9 半音。フレットを3つずらして差を縮めても、6半音は残ります。

![スケールの隣接音は2か3半音。フレット差3以内で弦を飛ばすと6半音以上。両者は重ならない](docs/figures/skip.svg)

隣のスケール音までは最大3半音。つまりこの2条件だけで弦飛びは起こりません。これを Lean で書いたのが [no_string_skip](LeanGuitar/GuitarPhrases.lean#L99-L124) です。

```lean
theorem no_string_skip (a b : Note)
    (h03 : AdjacentScaleNotes a b)
    (h08 : SmallFretStep a b) : NoStringSkip a b :=
  no_skip_of_bounds a b (adjacent_pitch_bound a b h03) h08
```

`theorem` は定理の宣言です。`a b : Note` は任意の2音。`h03` と `h08` はそれぞれの条件が成り立つことの証明です。`:=` の直前が結論、直後がその証明です。最後の1行は、内側の括弧から読みます。

```mermaid
flowchart TD
    A["h03 · スケール上で隣り合う"] -->|adjacent_pitch_bound| B["音高差が3半音以内"]
    B --> D["no_skip_of_bounds"]
    C["h08 · フレット差が3以内"] --> D
    D --> E["NoStringSkip a b · 弦を飛ばさない"]
```

関数に値を渡すように、すでに証明した定理に条件の証明を渡すと、新しい結論の証明が得られます。実装では弦の組を36通りに分け、フレット番号を変数のまま残して整数の不等式を解いています。

## コストを手で計算する

条件をすべて満たした候補の中で、どれを選ぶかを決めます。もう一度、冒頭のTABの「位置」の行だけを見てみましょう。下の図では弦を移るたびに区切りました。

![手の位置は6、9、9、9と続き、2弦で9、9、11、11、11。3弦と最後の2弦も11。各区間のコストは1、1、0、0](docs/figures/runs.svg)

現在の20通りでは、**同じ弦を続けて弾く区間ごとに、ポジション移動回数を二乗して合計**します。最初に手を置く動作は数えません。

- 1弦で 6 → 9 が1回。2弦で 9 → 11 が1回。3弦と最後の2弦では移動なし。合計は **1² + 1² + 0² + 0² = 2** です。
- 一度ほかの弦へ移ったら、元の弦に戻っても新しい区間として数えます。

なぜ二乗するのでしょう。移動が合計2回でも、同じ区間に集中すると負担が大きい、という考えを点数に反映するためです。

![2区間に1回ずつなら2点、同一区間に2回なら4点](docs/figures/cost.svg)

[実装](LeanGuitar/GuitarOptimization.lean#L16-L45) では1回目に1点、2回目にさらに3点、3回目にさらに5点を足します。合計が順に 1、4、9 となる仕組みを `square_increment` で証明しています。移動距離やピッキングの難しさには点数を付けていません。

## 生成器はどう探すか

```mermaid
flowchart TD
    A["設定と音数を指定"] --> B["states · 弦、フレット、指、位置の候補を作る"]
    B --> C["search · 先頭音や直前の音との条件を確認しながら伸ばす"]
    C --> D["generate · 指定音数でフレーズ全体を検査する"]
    D --> E{"候補が残った？"}
    E -->|はい| F["cheapest · 最小コストの先頭の1つを返す"]
    E -->|いいえ| G["none · 解なし"]
```

たとえば冒頭の2音を弾いた直後、次の1弦11Fはどう押さえられるでしょうか。直前は1弦9Fの人差し指、位置は9です。

```mermaid
flowchart TD
    A["次の音を1弦11Fに決めた場合"] --> B["人差し指・位置11"]
    A --> C["薬指・小指側・位置9"]
    A --> D["薬指・小指側・位置8"]
    B --> E["続行 · 同じ弦の人差し指移動"]
    C --> F["続行 · 指を交替して位置を保つ"]
    D --> G["除外 · 指の交替と位置の移動が同時"]
```

ここでは左と中央の両方が残ります。中央が冒頭のTABで採用された運指です。途中でルール違反が確定した枝を切り、最後に3本の弦を使い切ったかなども検査します。このように途中で候補を除くときに気になるのが、**本当は最後まで弾けた候補も消していないか**という点です。

## 最小性の証明

たとえば候補に2点と4点があれば、2点を選べます。でも仮に探索が1点の解を見落としていたら、2点が本当に最小だとは言えません。そこで、生成器と仕様の関係を両方向から証明します。

```mermaid
flowchart TD
    A["生成リストに入っている"] -->|"健全性 · generate_sound"| B["仕様を満たす"]
    C["仕様を満たし、指定音数と一致する"] -->|"完全性 · generate_complete"| A
```

[仕様の定義](LeanGuitar/GuitarPhrases.lean#L459-L464) は「この運指付きフレーズが条件を満たす」という主張を表します。Lean ではこうした主張の型を `Prop` と呼びます。

```lean
def ValidFingered (c : Config) (p : List FingeredNote) : Prop :=
  ValidPhraseFor c (p.map FingeredNote.note) ∧ NaturalFingering p
```

`def` で言葉の意味を定めます。`p.map FingeredNote.note` は運指付きの各音から弦とフレットを取り出した列。`∧` は「かつ」です。左で音の並び、右で指と手の動きを確認します。

### 見落としがないことをどう示すか

条件を満たすフレーズを誰かが持ってきたとします。生成器をその人の演奏どおりに1音ずつ進められると示せば、そのフレーズは必ず候補に現れます。

```mermaid
flowchart TD
    A["states_complete · 各音の運指が候補にある"] --> C["search_complete · その順で最後までたどれる"]
    B["local_tail · どの一歩も途中の検査を通る"] --> C
    C --> D["仕様を満たすので最後の検査も通る"]
    D --> E["generate_complete · 生成リストに必ず入る"]
```

[search_complete](LeanGuitar/GuitarOptimization.lean#L191-L215) で使うのが**帰納法**です。残りが0音ならすでに到着。残りが1音以上なら、先頭の1音を選べることを示し、残りに同じ議論を使います。毎回1音減るので、11音以外にも使える証明になります。

### 最後の1行を読む

次が [最小性の定理の全文](LeanGuitar/GuitarOptimization.lean#L249-L254) です。`p` を生成器が選んだ解、`q` を自分で考えた別の候補だと思って読んでください。

```lean
theorem generateOptimal_globally_minimal
    (c : Config) (length : Nat) (p q : List FingeredNote)
    (h : generateOptimal c length = some p)
    (hv : ValidFingered c q) (hl : q.length = length) :
    fingeringCost p ≤ fingeringCost q :=
  generateOptimal_minimal c length p q h (generate_complete c length q hv hl)
```

| Lean の記号 | ギターの例で読むと |
|---|---|
| `c` と `length` | 同じ割り当てと音数で比較する。例では c11 と11音 |
| `h` | 生成器が解を見つけ、実際に p を返した |
| `hv` と `hl` | 自分の候補 q も条件を満たし、音数も合っている |
| `fingeringCost p ≤ fingeringCost q` | 自分の候補のほうが安いことはない。同点はあり得る |

```mermaid
flowchart TD
    A["自分の候補 q は仕様と音数を満たす"] -->|generate_complete| B["q は生成リストにある"]
    B --> D["generateOptimal_minimal · リスト内の候補と比較"]
    C["生成器が p を返した"] --> D
    D --> E["p のコスト ≦ q のコスト"]
```

弦飛びの定理と同じように、内側の括弧から読めます。内側で完全性を使って `q` がリストにあると示し、外側でリスト内の最小性を使います。`q` は条件を満たすどの候補でもよいので、これで仕様全体に対する最小性が得られます。

**証明の範囲**も大切です。この定理は、どんな音数でも解があるとは主張しません。また、JSON への書き出しは実行テストで確認しており、TAB画像への変換も含めて形式証明の範囲外です。

## コードの地図

| 読みたいところ | ファイルと入口 |
|---|---|
| 指板・音程から弦飛びの証明まで | [GuitarPhrases.lean](LeanGuitar/GuitarPhrases.lean#L32-L124) の `pitch`、`no_string_skip` |
| ボックスとフレーズの条件 | [同ファイル](LeanGuitar/GuitarPhrases.lean#L194-L327) の `allowed`、`checkPhrase` |
| 運指と探索 | [同ファイル](LeanGuitar/GuitarPhrases.lean#L366-L509) の `NaturalTransition`、`search`、`generate` |
| 採点と証明 | [GuitarOptimization.lean](LeanGuitar/GuitarOptimization.lean) の `fingeringCost`、`generateOptimal`、`generate_complete` |
| コマンドからの呼び出し | [GuitarJson.lean](GuitarJson.lean) の `main` と [出力テスト](tests/test_guitar_json.py) |

ビルド後に `lake env lean LeanGuitar/GuitarPhrases.lean` を実行すると、ファイル中の `#check no_string_skip` が定理の型を表示します。最初に読んだ2つの仮定と結論がどこにあるか探してみてください。

## 検証

Lean の警告もエラーとして確認し、Python 3 で実行結果を検査します。

```sh
lake build
for file in LeanGuitar/*.lean LeanGuitar.lean GuitarJson.lean; do
  lake env lean -DwarningAsError=true "$file" || exit 1
done
python3 tests/test_guitar_json.py
```

## 由来

[lean-study の移行時点](https://github.com/nobishii-agents/lean-study/tree/7fe698cbe7794c63bac0306c11cab8e42cedd01b) からギター関連のコードを分離した。移行前の履歴はリンク先で参照できる。
