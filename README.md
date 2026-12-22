# guitar-lean

**[ペンタトニックスケールのBOXを跨いだフレーズ集](https://nobishino.github.io/guitar-lean/)**

12キー × 5つの開始BOX × 4組の弦から、最適化した13音のフレーズを1つずつ練習できます。次のキーで切り替えます。画面のボタンで操作したいときは、譜面の下の「フレーズ変更UIを表示」をオンにすると、キー・BOX・使用弦の操作パネルが案内の下に現れます（初期状態はオフ）。

| 操作 | キー |
|---|---|
| 高音弦側 / 低音弦側へ移動（1〜3弦から4〜6弦まで） | W / S または ↑ / ↓ |
| 前 / 次のBOXへ移動（5種類を循環） | A / D または ← / → |
| 半音下げる / 上げる（12キーを循環） | Q / E |

表示中のURLを保存すると同じ譜面から再開できます。[Eの練習例](https://nobishino.github.io/guitar-lean/#e/c11) · [B♭版PDF（20譜）](https://nobishino.github.io/guitar-lean/guitar-phrases-tab.pdf)

このフレーズ集がこのプロジェクトの成果物です。そして、このフレーズは実際にギターで弾いた時に練習しやすいような幾つかの「良い性質」を持つことを証明してあります。

## なぜBOXを跨いだフレーズを練習するのか

**ペンタトニックのボックスは一つずつなら下から上まで弾ける。でも、隣のボックスへ移ろうとすると、次のフレーズが浮かばない。** そんな経験はありませんか？

ボックスごとに上り下りを練習していると、ソロを弾くときにも、いつもの形の端でつい折り返してしまいます。たとえば、1弦の6フレットから9フレットまで上がったとき。そのまま隣のボックスへ進むと、どんなメロディーが弾けるでしょうか。

このフレーズ集では、**隣り合う3つのボックスにまたがる短いフレーズを、ひと続きのメロディーとして練習する**ことを目指しています。隣のボックスと共有する音を足がかりに、指板を横に移動しながら次の音を思い描けるようになるのが狙いです。guitar-lean は、そのための練習フレーズを自然な運指と一緒に生成します。以下では、具体的なフレーズを例に、どのような性質を定め、それをどのように証明しているのかを紹介します。

## 3つのボックスをつないで弾いてみる

まずはTABと指板図で、同じ11音を見てみましょう。TABの線上の数字は**フレット番号**、指板図の紺色の丸の中は**何音目に弾くか**です。

![B♭マイナーペンタトニックの11音。上から1〜6弦。下段に運指と手の位置を表示](docs/figures/tab.svg)

![B♭マイナーペンタトニックのB1・B2・B3を6弦分重ねた指板図。1音目は1弦6F、8音目は2弦14F。2弦11Fは5・7・9・11音目に弾く](docs/figures/phrase-boxes.svg)

緑が **B1**、青が **B2**、オレンジが **B3** です。各弦で色のついた線の両端がそのボックスの音です。白丸は今回弾かない音。ボックスの形が見えるように6本の弦を描いていますが、今回使うのは1〜3弦です。

- **1〜4音目**　1弦の6Fから9Fへ。ここで折り返さず、もう一歩だけ11Fへ進みます。4音目で戻る9Fは、B1の高い側であり、B2の低い側でもあります。
- **5〜8音目**　2弦の11F → 9F → 11F → 14F。B2とB3が共有する11Fを経て、B3の高い側まで届きます。
- **9〜11音目**　2弦11Fから3弦13Fへ下り、また2弦11Fに戻ります。図の「5·7·9·11」は、この場所を4回弾くという意味です。

まず1弦の6F → 9F → 6Fと弾き、次にTABの6F → 9F → 11F → 9Fを弾いてみてください。いつも折り返していた音の先に、もう1音だけ足す感覚です。

## 自然に弾けるフレーズをどう作るか

**「このフレーズなら無理なく弾ける」。その感覚を、左手の動きからどう説明できるでしょうか？**

このリポジトリでは、**1音ずつ無理なく押さえられること**と、**次の音へ自然に移れること**を、左手のルールとして定義しました。そして、生成器が出すどのフレーズもそのルールを満たすことを、Lean 4 で[証明しています](LeanGuitar/GuitarPhrases.lean#L586-L596)。

Lean は、プログラムと、そのプログラムについての数学的な証明を一緒に書ける言語です。ここではギターを弾くときの感覚を、Lean が確かめられる言葉にするところから始めます。

今度は最初の4音を弾くときの左手に注目してください。冒頭の説明用TABの運指欄の「人」は人差し指、「薬/小」は薬指・小指側、「位置」は人差し指の基準フレットを表します。濃い緑は手の位置が変わったところです。

人差し指で6から9へ移ったら、9に人差し指を残したまま11に届きます。薬指か小指を離せば、4音目の9に戻れます。このとき、**フレットは 9 → 11 → 9 と変わっても、手の位置はずっと9** です。

![2〜4音目で1弦9F、11F、9Fと弾いても、人差し指の基準位置は9のまま](docs/figures/hand.svg)

[第1部 自然な運指と有効性](#第1部-自然な運指と有効性) · [第2部 有効な候補から選ぶ](#第2部-有効な候補から選ぶ) · [実行](#実行) · [コードの地図](#コードの地図)

## 第1部 自然な運指と有効性

### 1音だけなら押さえられる。前の音からは移れる？

2音目を1弦9Fの人差し指で弾いた直後です。次の1弦11Fを押さえる方法を3通り考えてみます。

```mermaid
flowchart TD
    A["次の音を1弦11Fに決めた場合"] --> B["人差し指・位置11"]
    A --> C["薬指・小指側・位置9"]
    A --> D["薬指・小指側・位置8"]
    B --> E["続行 · 同じ弦の人差し指移動"]
    C --> F["続行 · 指を交替して位置を保つ"]
    D --> G["除外 · 指の交替と位置の移動が同時"]
```

注目したいのは **「薬指・小指側で11F、手の位置は8」** です。8から3フレット先に届くので、この1音だけなら押さえられます。ところが直前の位置は9。指を交替しながら、手を1フレット戻す動きになります。このモデルではその動きを避けます。

同じTABの数字でも、指と手の位置によって判定が変わります。そこで、運指を次の2段階で調べます。

| 調べること | Lean での名前 | このモデルでのルール |
|---|---|---|
| その位置から届くか | [FitsHand](LeanGuitar/GuitarPhrases.lean#L454-L469) | 人差し指は基準位置、薬指・小指側は2または3フレット先 |
| 人差し指 → 薬指・小指側 | [NaturalTransition](LeanGuitar/GuitarPhrases.lean#L471-L480) | 手の位置を保つ |
| 薬指・小指側 → 人差し指 | 同上 | 直前の押弦位置より2または3フレット低い位置へ移る。基準位置の変更も許す |
| 人差し指を続けるとき | 同上 | 同じ弦の上で移動する |
| 薬指・小指側を続けるとき | 同上 | この動きは許さない |

たとえば、小指で13Fを押さえたとき、基準位置が11Fでも、次の人差し指を10Fに置けます。逆に基準位置10Fから11Fへ移ることもできます。同じ弦でも隣の弦でも、この伸縮は許容します（音の並びなど他の条件は別途満たす必要があります）。小指を支点とする伸縮であり、小指のスライドではありません。

開放弦の前後には手の移動制限を設けていません。開放弦では左手の位置を区別しません。JSON v3 の `position: 1` は開放弦のときだけ「指定なし」を表し、1フレットへの移動を要求しません。B♭の20通りの指板の割り当てには開放弦が含まれないことも [allowed_nonzero](LeanGuitar/GuitarOptimization.lean#L155-L157) で証明しています。

**どの動きを自然と考えるかは、モデルを作る側の判断です。** 実際には別の指使いを好む人もいます。Lean が保証するのは、決めたルールを生成器が守ることです。

### TABの1列をLeanで表す

冒頭のTABの5音目を見てみましょう。2弦11フレットを、人差し指の位置を9に保って押さえます。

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

実際の [FingeredNote の定義](LeanGuitar/GuitarPhrases.lean#L447-L452) はこうなっています。

```lean
structure FingeredNote where
  note : Note
  finger : Finger
  hand : HandState
  deriving DecidableEq, Repr
```

`structure` は複数の値をまとめる書き方です。`note : Note` は「名前が note、型が Note の欄」と読みます。最後の行は、等しいかの判定やデバッグ表示を Lean に用意してもらう指定です。この型の値を演奏順に並べた `List FingeredNote` がフレーズです。

1弦6フレットと2弦11フレットは同じ高さの B♭ です。音高だけを記録すると、どちらを弾いたかが消えてしまいます。そこで [Note](LeanGuitar/GuitarPhrases.lean#L65-L74) に弦とフレットを記録し、必要なときに `pitch` で音高を計算します。

### 11音の運指をどう確かめるか

11音なら、押さえ方のチェックが11個。隣り合う音の間のチェックは10個です。最初の4音で両方を追ってみましょう。

```mermaid
flowchart LR
    A["1音目 · 6F<br/>人・位置6"] -->|"同じ弦で移動"| B["2音目 · 9F<br/>人・位置9"]
    B -->|"位置を保ち交替"| C["3音目 · 11F<br/>薬/小・位置9"]
    C -->|"位置を保ち交替"| D["4音目 · 9F<br/>人・位置9"]
```

箱の中を調べるのが `FitsHand`、矢印を調べるのが `NaturalTransition` です。この両方をフレーズ全体に求めるのが [NaturalFingering](LeanGuitar/GuitarPhrases.lean#L547-L549) です。

```lean
def NaturalFingering (p : List FingeredNote) : Prop :=
  (p.all (fun n => decide (FitsHand n)) && fingerPairs p) = true
```

- `def` は定義です。`p` は運指付きフレーズ、`Prop` は「このフレーズは自然な運指を持つ」のような、証明の対象になる命題の型です。
- `p.all` は全音を調べます。`fun n => ...` は「1音を n と呼んで、次の処理をする」という書き方です。`decide` はその音が条件を満たすかを判定します。
- `fingerPairs p` は1音目と2音目、2音目と3音目、という順で隣り合うすべての組を調べます。
- `&&` は2つの判定をまとめます。両方が `true` になれば、運指の条件を満たします。

### 有効なフレーズには音楽上の条件もある

自然な運指だけなら、1弦で9Fと11Fを交互に弾き続けても条件を満たします。でも今回は、3本の弦を使ってペンタトニックを練習したい。そこで、運指に加えて**何をどこで弾くか**も指定します。

### 音の進み方

![B♭、D♭、E♭、F、A♭、B♭の順に3、2、2、3、2半音。両方向に進める](docs/figures/scale.svg)

図はB♭の例です。レギュラーチューニングで、指定したキーのマイナーペンタトニックの**隣の音**へ上るか下ります。両端の先もオクターブをまたいで続きます。冒頭は B♭ → D♭ → E♭ → D♭。同じ音の連打や音飛ばしはできません。最初と最後は B♭ です。

### 3ボックスをどう数えるか

このモデルでは、1本の弦の上で隣り合うスケール音を2つ取ると、1ボックスのその弦での範囲になります。冒頭の例は B1〜B3 と1〜3弦を使う `c11` です。1弦だけを抜き出すと、次のように重なります。

![1弦のB1は6と9、B2は9と11、B3は11と13フレット](docs/figures/boxes.svg)

3ボックスを合わせると、各弦で4か所、3弦分で12か所です。条件は、指定した3本をすべて使い、さらに**低い側と高い側の端を少なくとも1回ずつ使う**ことです。両端は別の弦で構いません。冒頭の例では1音目の1弦6Fと8音目の2弦14Fが該当します。

ルートは `Key`（Cを0とする `Fin 12`）で表します。各キーでは、B♭の基準形を3弦まとめて平行移動し、最小フレットが0〜11になるオクターブを選びます。開放弦も使います。例えばEのB1では6フレット分下げます。弦ごとに折り返すとBOXの形が崩れるため、移動量は3弦共通です。

開始ボックスは5通り、弦の組は4通り。この組み合わせ20通りを [Config](LeanGuitar/GuitarPhrases.lean#L242-L272) で表します。

![1弦から3弦の6〜14フレット。押さえられる12か所のうち今回使った7か所を濃色で示す](docs/figures/neck.svg)

### 続けて弾いたときの条件

| 見る範囲 | 確かめること |
|---|---|
| 隣り合う2音 | フレット差は3以内。同じ弦か隣の弦へ進む |
| 連続する3音 | 3弦 → 2弦 → 1弦のように同方向へ続けて弦を移らない |
| 連続する3音 | 1音挟んで同じ高さに戻るなら同じ弦・フレットへ戻る |
| 同じ弦を続けて弾く区間 | 押弦する最高・最低フレットの差は5以内 |

弦の折り返しは可能です。最後の3音は **2弦 → 3弦 → 2弦** で、9音目と11音目はどちらも2弦11Fです。

### 2つの条件を合わせる

```mermaid
flowchart TD
    A["音の並びと指板の条件<br/>ValidPhraseFor"] -->|左側| E["有効なフレーズ<br/>ValidFingered"]
    B["全音を押さえられる<br/>FitsHand"] --> D["自然な運指<br/>NaturalFingering"]
    C["すべての隣接音へ移れる<br/>NaturalTransition"] --> D
    D -->|右側| E
```

[仕様の定義](LeanGuitar/GuitarPhrases.lean#L551-L553) は「この運指付きフレーズが条件を満たす」という主張を表します。ここでいう「有効」は、図の左側と右側の両方を満たすという意味です。

```lean
def ValidFingered (key : Key) (c : Config) (p : List FingeredNote) : Prop :=
  ValidPhraseFor key c (p.map FingeredNote.note) ∧ NaturalFingering p
```

`p.map FingeredNote.note` は運指付きの各音から弦とフレットを取り出した列。`∧` は「かつ」です。左で音の並び、右で指と手の動きを確認します。

### 生成器がルールを守ることを証明する

ここまでで「有効」の意味が決まりました。次の問いは、**プログラムが実際に返すフレーズは、いつも有効なのか？** です。

```mermaid
flowchart TD
    A["states · 各音を押さえられる指と位置を列挙"] --> B["search · 前の音から移れる候補を1音ずつつなぐ"]
    B --> C["指定音数に達したら、全体を検査"]
    C -->|"ValidFingered を満たす"| D["generate の出力リストへ"]
    C -->|"満たさない"| E["除外"]
```

たとえば途中の指使いがすべて自然でも、最後まで2本の弦しか使わなければ検査で落ちます。実際の [generate](LeanGuitar/GuitarPhrases.lean#L582-L584) には、この最終検査が1行で書かれています。

```lean
def generate (key : Key) (c : Config) (length : Nat) : List (List FingeredNote) :=
  (search key c length []).filter fun p => decide (ValidFingered key c p)
```

`filter` は条件に合うものだけを残す操作です。だから出力リストに入っているフレーズは必ず `ValidFingered` を満たします。これを**健全性**と呼び、[generate_sound](LeanGuitar/GuitarPhrases.lean#L586-L591) で証明しています。

では、冒頭で約束した「生成されたフレーズは自然な運指を持つ」という定理を読んでみましょう。[証明は最後の1行](LeanGuitar/GuitarPhrases.lean#L593-L596)です。

```lean
theorem generated_phrase_playable (key : Key) (c : Config) (p : List FingeredNote)
    (length : Nat) (h : p ∈ generate key c length) : NaturalFingering p :=
  (generate_sound key c p length h).2
```

| 書き方 | 読み方 |
|---|---|
| `theorem generated_phrase_playable` | これから証明する定理の名前 |
| `c`、`p`、`length` | 指板の割り当て、運指付きフレーズ、指定音数 |
| `h : p ∈ generate key c length` | p が生成結果に含まれるという証拠を h と呼ぶ |
| `NaturalFingering p` | 証明したい結論。p の運指は自然である |
| `(generate_sound key c p length h).2` | 健全性の証明から、2つ目の条件の証明を取り出す |

```mermaid
flowchart TD
    A["h · p は生成結果に含まれる"] -->|generate_sound| B["p は有効である"]
    B -->|".1"| C["左 · 音の並びと指板の条件を満たす"]
    B -->|".2"| D["右 · 自然な運指を持つ"]
    style D fill:#e3f5f0,stroke:#00796e,color:#162945
```

最後の **`.2`** がポイントです。「A かつ B」の証明には、A の証明と B の証明が入っています。このうち B を取り出せば目的の証明になります。ここに11音のTABは一度も登場しません。音数や割り当てが変わっても、生成結果に含まれる限り同じ証明が使えます。

## 第2部 有効な候補から選ぶ

**ルールを守る運指が何通りもあったら、どれを練習したいでしょうか？**

左手の移動が少なくても、同じ弦の同じフレットへ何度も戻るフレーズでは、指板を広く使う練習がしにくくなります。そこで標準の採点では、**手を動かす負担**と**同じ場所に戻る頻度・間隔**を一緒に評価します。第1部で決めた有効性の条件は両方式で共通です。

```mermaid
flowchart TD
    A["有効な運指付きフレーズ"] --> B["手の位置の変化を数える<br/>shiftCost"]
    A --> C["同じ弦・フレットの出現ペアを数える<br/>repetitionCost"]
    B --> D["標準の評価 · 2つの点数を足す<br/>fingeringCost"]
    C --> D
    B --> E["従来の評価 · 移動点だけを使う<br/>--shift-only"]
```

1弦9Fから11Fへ進む例に戻りましょう。人差し指を11Fへ動かしても、位置9を保って薬指・小指側で11Fを押さえても、この2音のつながりは有効です。前者はポジション移動が1回、後者は0回です。この違いをここからは点数で表します。

| | 有効性 | 最適性 |
|---|---|---|
| 問い | このフレーズは条件を守っているか | 有効な候補の中に、もっと低いコストのものがあるか |
| 判定に必要なもの | そのフレーズとルール | 同じ割り当て・音数の有効な候補全体とコスト関数 |
| 結果 | 条件違反なら候補から外れる | 点数が高くても、有効であることは変わらない |

### ① 手の移動を数える（shiftCost）

条件をすべて満たした候補の中で、どれを選ぶかを決めます。もう一度、冒頭のTABの「位置」の行だけを見てみましょう。下の図では弦を移るたびに区切りました。

![手の位置は6、9、9、9と続き、2弦で9、9、11、11、11。3弦と最後の2弦も11。各区間のコストは1、1、0、0](docs/figures/runs.svg)

**同じ弦を続けて弾く区間ごとに、ポジション移動回数を二乗して合計**します。最初に手を置く動作は数えません。また、小指側から人差し指への直接の伸縮は、基準位置が変わっても移動回数に含めません（`chargedShift`）。

- 1弦で 6 → 9 が1回。2弦で 9 → 11 が1回。3弦と最後の2弦では移動なし。合計は **1² + 1² + 0² + 0² = 2** です。
- 一度ほかの弦へ移ったら、元の弦に戻っても新しい区間として数えます。

開放弦を挟む場合は前後の押弦位置を比較します。位置3 → 開放 → 位置3なら移動なし、位置3 → 開放 → 位置5なら移動1回です。途中で弦を替えた場合は元の弦に戻っても区間を区切り、前後の位置が違えば1点を加えます。冒頭・末尾の開放弦は移動点に影響しません。反復の採点では開放弦も1音として数えます。

なぜ二乗するのでしょう。移動が合計2回でも、同じ区間に集中すると負担が大きい、という考えを点数に反映するためです。

![2区間に1回ずつなら2点、同一区間に2回なら4点](docs/figures/cost.svg)

[実装](LeanGuitar/GuitarOptimization.lean#L16-L45) では1回目に1点、2回目にさらに3点、3回目にさらに5点を足します。合計が順に 1、4、9 となる仕組みを `square_increment` で証明しています。移動距離やピッキングの難しさには点数を付けていません。

### ② 同じ押弦位置への戻りを数える（repetitionCost）

冒頭のTABでは、5・7・9・11音目で **2弦11F** を弾きます。手の移動は少なくても、1音おきに同じ場所へ戻ります。指板を広く使う練習のために、同じ場所へ短い間隔で戻るほど点数を加えます。

ここでの「同じ場所」は弦番号とフレット番号の一致です。5音目は薬指・小指側、7音目は人差し指ですが、どちらも2弦11Fなので反復です。1弦6Fも同じ高さの B♭ ですが、別の場所なので数えません。

![2弦11Fの5・7・9・11音目を結ぶ6組。差2が3組、差4が2組、差6が1組](docs/figures/repeat-pairs.svg)

弧が1本で1組です。5音目からは後の3回すべてに、7音目からは残り2回に、9音目からは最後の1回に弧を引きます。これで 3 + 2 + 1 = 6 組です。弦を移っても、それまでに弾いた場所は覚えておきます。

| 音順の差 | 2弦11F の該当ペア | 反復点 |
|---|---|---|
| 1〜2 | 5→7、7→9、9→11 | 3組 × 3点 |
| 3〜4 | 5→9、7→11 | 2組 × 2点 |
| 5以上 | 5→11 | 1組 × 1点 |

4回の出現から全6組を取ると14点。さらに1弦9Fの2→4が3点で、反復は合計17点です。**標準の評価関数 `fingeringCost` は移動2点と反復17点を足した19点**になります。反復しても有効性は失いません。

[repeatPenalty](LeanGuitar/GuitarOptimization.lean#L48-L49) の引数 `gap` は音順の差です。例えば5音目と7音目の間にある音は1つで、`gap` は 7 − 5 = 2 です。

```lean
def repeatPenalty (gap : Nat) : Nat :=
  if gap ≤ 2 then 3 else if gap ≤ 4 then 2 else 1
```

### フレーズ全体を比べる

その場で移動の少ない指を選ぶと、次の音で困るかもしれません。[generateOptimal](LeanGuitar/GuitarOptimization.lean#L136-L142) は最後まで弾ける候補を列挙してから、フレーズ全体のコストを比べます。評価関数を引数として渡せるので、同じ生成器で採点方法を切り替えられます。

```mermaid
flowchart TD
    A["第1部 · generate が有効な候補を列挙"] --> B{"候補がある？"}
    B -->|ある| C["第2部 · cheapest が最小コストの候補を選ぶ"]
    C --> D["some p · 同点なら列挙順の先頭を返す"]
    B -->|ない| E["none · 解なし"]
```

選ばれたフレーズも元のリストに含まれるので、第1部で証明した有効性が引き継がれます。この定理が `generateOptimal_sound` です。

### 最小性の証明

たとえば候補に2点と4点があれば、2点を選べます。でも仮に探索が1点の解を見落としていたら、2点が本当に最小だとは言えません。そこで、生成器と仕様の関係を両方向から証明します。

```mermaid
flowchart TD
    A["生成リストに入っている"] -->|"健全性 · generate_sound"| B["仕様を満たす"]
    C["仕様を満たし、指定音数と一致する"] -->|"完全性 · generate_complete"| A
```

### 見落としがないことをどう示すか

条件を満たすフレーズを誰かが持ってきたとします。生成器をその人の演奏どおりに1音ずつ進められると示せば、そのフレーズは必ず候補に現れます。

```mermaid
flowchart TD
    A["states_complete · 各音の運指が候補にある"] --> C["search_complete · その順で最後までたどれる"]
    B["local_tail · どの一歩も途中の検査を通る"] --> C
    C --> D["仕様を満たすので最後の検査も通る"]
    D --> E["generate_complete · 生成リストに必ず入る"]
```

[search_complete](LeanGuitar/GuitarOptimization.lean#L217-L241) で使うのが**帰納法**です。残りが0音ならすでに到着。残りが1音以上なら、先頭の1音を選べることを示し、残りに同じ議論を使います。毎回1音減るので、11音以外にも使える証明になります。

### 評価関数を替えても同じ証明が使える理由

[Cost の定義](LeanGuitar/GuitarOptimization.lean#L67-L71) を見てみましょう。

```lean
abbrev Cost := List FingeredNote → Nat
```

`abbrev` は型に短い名前を付けます。矢印の左が関数に渡す運指付きフレーズ、右が返ってくる自然数の点数です。例えば次の例で、2つの採点方法を同じ生成器に渡してみます。

```lean
import LeanGuitar.GuitarOptimization
open LeanGuitar.Optimization

-- 標準の採点で選ぶ
#check generateOptimal LeanGuitar.Fretboard.bFlat fingeringCost
-- 移動点だけで選ぶ
#check generateOptimal LeanGuitar.Fretboard.bFlat shiftCost
```

どちらも [generateOptimal](LeanGuitar/GuitarOptimization.lean#L136-L138) にキーと評価関数を渡した形です。残る引数は指板の割り当てと音数です。`#check` は式の型を表示します。どちらも同じ型になることを確かめられます。

候補を漏れなく列挙する証明には点数が登場しません。候補から最小のものを選ぶ証明も、自然数の大小を比較できれば成り立ちます。だから、今後新しい採点方法を考えても、次の定理の `cost` にその関数を渡せます。

### 最後の1行を読む

次が [最小性の定理の全文](LeanGuitar/GuitarOptimization.lean#L275-L280) です。`p` を生成器が選んだ解、`q` を自分で考えた別の候補だと思って読んでください。

```lean
theorem generateOptimal_globally_minimal (key : Key) (cost : Cost)
    (c : Config) (length : Nat) (p q : List FingeredNote)
    (h : generateOptimal key cost c length = some p)
    (hv : ValidFingered key c q) (hl : q.length = length) :
    cost p ≤ cost q :=
  generateOptimal_minimal key cost c length p q h (generate_complete key c length q hv hl)
```

| Lean の記号 | ギターの例で読むと |
|---|---|
| `cost : Cost` | 運指付きフレーズを受け取って自然数を返す任意の関数 |
| `c` と `length` | 同じ割り当てと音数で比較する。例では c11 と11音 |
| `h` | 生成器が解を見つけ、実際に p を返した |
| `hv` と `hl` | 自分の候補 q も条件を満たし、音数も合っている |
| `cost p ≤ cost q` | 自分の候補のほうが低い点数になることはない。同点はあり得る |

```mermaid
flowchart TD
    A["自分の候補 q は仕様と音数を満たす"] -->|generate_complete| B["q は生成リストにある"]
    B --> D["generateOptimal_minimal · リスト内の候補と比較"]
    C["生成器が p を返した"] --> D
    D --> E["p のコスト ≦ q のコスト"]
```

最後の1行は内側の括弧から読めます。内側で完全性を使って `q` がリストにあると示し、外側でリスト内の最小性を使います。`q` は条件を満たすどの候補でもよいので、これで仕様全体に対する最小性が得られます。

冒頭の11音は採点の説明用の例です。伸縮を許す以前のモデルでは最適解でしたが、現在のモデルでの最小値を示すものではありません。

### 解の存在性

健全性・完全性・最適性だけでは、解が存在することは保証されません。以前の運指モデルでは、20通りのうち2通りで解が存在しないという探索結果が得られました。小指を支点とする伸縮を許すようモデルを見直した結果、現在は次の定理を Lean で証明しています。

```lean
theorem exists_13_for_all_keys_and_configs (key : Key) (c : Config) :
    ∃ p, ValidFingered key c p ∧ p.length = 13
```

[存在性の証明](LeanGuitar/GuitarPhrases.lean) では、20個の形にそれぞれ通常用とナットに接する場合の運指を持たせ、キーに合わせて具体例 `example13` を組み立てます。`example13_valid` は12キー×20通りを `decide` で検査します。これで全240組に有効な13音の例が存在し、完全性から生成器もその例を列挙できると分かります。具体例自体には最小コストを要求しません。

**証明の範囲**も大切です。この存在定理は、どんな音数でも解があるとは主張しません。また、JSON への書き出しは実行テストで確認しており、TAB画像への変換も含めて形式証明の範囲外です。

## 実行

[Elan](https://github.com/leanprover/elan) を導入し、このリポジトリのルートで実行します。使う Lean の版は [lean-toolchain](lean-toolchain) に書かれています。Lake は Lean のビルドツールです。

```sh
lake build
.lake/build/bin/guitar-json c11 11 > phrase.json
cat phrase.json
```

- `c11` の最初の 1 は開始ボックス **B1**、次の 1 は範囲のいちばん細い弦 **1弦**。ここから連続する3ボックスと3本の弦を使います。
- 空白の後の `11` は **11音**。任意の正の音数を指定できます。長くすると探索量が急増するので、まずはこの例がおすすめです。
- コマンドの出力は [JSON](docs/guitar-json.md) です。冒頭の図は旧モデルで生成したデータをTAB譜にした説明用の例です。音価や拍子は指定していません。

### 12キーで13音の例をすぐに試す

```sh
.lake/build/bin/guitar-json c11 13 --root e --example > e-c11.json
python3 tools/render_phrase.py --root e e-c11.json
```

`--root` は `c cs d eb e f fs g gs a bb b`（省略時は `bb`）。JSON v3の形式を保つため、生成と描画で同じキーを指定します。開放弦を含む最低位置を使います。

`--example` は13音限定で、Leanで検証した具体例を返します。通常の最適化や `--shift-only` では候補を全列挙します。開放弦は1状態ですが、音数を増やすと探索量は急増します。`--shift-only` との併用はできません。

### 反復を評価するとどう変わるか

```sh
.lake/build/bin/guitar-json c11 13 --shift-only > shift.json
.lake/build/bin/guitar-json c11 13 > combined.json
```

[JSON v3](docs/guitar-json.md) は演奏情報のみを出力します。以下は伸縮を許す以前のモデルでの内部評価の記録であり、現在のJSON出力例ではありません。移動のみで選んだ13音を合計点で評価すると27点、移動＋反復で選んだものは11点でした。現在のモデルでは最適解や点数が変わり得ます。

| c11 の音数 | 選び方 | 移動 | 反復 | 使用した弦・フレットの組数 |
|---|---|---:|---:|---:|
| 13 | 移動のみ | 2 | 25 | 7 |
| 13 | 移動＋反復 | 2 | 9 | 9 |
| 15 | 移動のみ | 2 | 36 | 7 |
| 15 | 移動＋反復 | 2 | 10 | 10 |

現在の [CLI の出力テスト](tests/test_guitar_json.py) は公開スキーマと演奏情報を検査します。評価関数の具体例はLean側で回帰検査します。ほかの設定では、合計を下げるために移動が増えることもあります。

**試してみよう。** 音数を `1` にするとどうなるでしょう？ 1音では3本の弦を使い切れないので解がありません。終了コードは成功なら 0、解なしなら 1、引数不正なら 2 です。

### 自分で計算してみる

ビルド後、リポジトリのルートに `Try.lean` を作り、次の3行を保存して `lake env lean Try.lean` を実行してみてください。

```lean
import LeanGuitar.GuitarPhrases
open LeanGuitar.Fretboard
#eval (pitch ⟨.s1, 6⟩, pitch ⟨.s2, 11⟩)
```

`⟨.s1, 6⟩` は「1弦6フレット」の `Note` です。`#eval` は式の計算結果を表示します。両方とも MIDI の音高番号 70 なので、結果は `(70, 70)`。2弦を12フレットに変えたら、どちらの数字がどう変わるでしょう？

## TAB譜・指板図を画像にする

[JSON v3](docs/guitar-json.md) の string/fret/finger/position をそのまま使い、[tools/render_phrase.py](tools/render_phrase.py) が TAB譜・指板図を1枚のSVGとして決定論的に描画します。音列・運指・位置の再計算や修正は一切行いません。Lean の探索・評価・証明には触れません。

```sh
pip install -r tools/requirements.txt   # png/pdf変換に使う固定バージョンのcairosvgとpypdf
python3 tools/render_phrase.py phrase.json                       # phrase.svg を同じ場所に出力
python3 tools/render_phrase.py --root e phrase.json               # EのJSONを描画
python3 tools/render_phrase.py --format svg,png,pdf generated-json --out-dir generated-tab  # ディレクトリ一括処理
```

- 第一引数はJSONファイル、またはJSONファイルを含むディレクトリ（複数指定可）。
- `--root` は `c cs d eb e f fs g gs a bb b` の12種類です（既定は `bb`）。JSON v3にはキーを含めないため、入力のキーを指定してください。描画時の移調は行いません。
- `--format` に `png` や `pdf` を含めると、[cairosvg](https://cairosvg.org/) で変換します。版を [tools/requirements.txt](tools/requirements.txt) で固定しているので、同じ環境なら同じ入力から同じ出力が得られます。CJKフォント（例: `fonts-noto-cjk`）がない環境では文字が欠けて見えますが、SVG自体のテキストと座標は変わりません。
- JSONが [docs/guitar-json.md](docs/guitar-json.md) の仕様（version、config、length、notes の形・値・遷移規則）を満たさない場合は、標準エラーに理由を出して非ゼロ終了します。[tests/test_guitar_json.py](tests/test_guitar_json.py) の検査規則を再利用しています。

### 表示仕様（固定・一元管理）

- 横長の白背景。上半分がTAB、下半分が指板図。文字・線は濃紺、スケール音は緑系の配色です。余白・線幅・文字サイズ・色は [tools/render_phrase.py](tools/render_phrase.py) 冒頭の定数にまとめているので、見た目を変える場合はそこだけを直します。
- TABは上から1〜6弦。全音を等間隔の列に並べ、各列はその音が鳴る弦の線上にフレット数字を1つだけ置きます。各列の上には音名を表示します。オクターブ番号は付けず、♯・♭はキーの綴りのまま残します（例: B♭4 → B♭）。左上にはキー名を残し、設定番号と音数は表示しません。運指と基準位置はJSONの入力検証に使い、図には表示しません。ルートの数字は緑の円で囲みます。JSONにない拍子・音価・休符は推測しません。
- 指板図には見出しを付けず、TABとの間に余白を空けて配置します。全6弦、0〜15Fを最低範囲とし、使用フレットが15を超えるときはその分だけ自動で広げます。指板図は画像の中央に配置します。開放弦はナットの左側に置き、上段のフレット番号は省いて弦より薄い縦線で各フレットを区切ります。スケールの全構成音には使用・未使用を問わず半径8の緑の点を打ち、フレーズで実際に弾いた弦・フレットは点を濃紺のフレット数字に置き換えます（同じ場所を繰り返し弾いても数字は1つだけ）。全ルートは使用・未使用にかかわらず円で囲み、使用ルートは数字＋円、未使用ルートは点＋円で示します。演奏順の番号は指板図に書きません。

実際に `tools/render_phrase.py` が生成したSVGをコミットしたものが下の2枚です。数字の重なりや欠けがないことを目視で確認できます。

![B♭マイナーペンタトニックc11の11音。TABと指板図、ルートの円](docs/figures/tab-sample/bb_c11_11.svg)

![Eマイナーペンタトニックc11の19音。開放弦・2桁フレット・15F超・反復位置を含む](docs/figures/tab-sample/e_c11_openstring_19.svg)

### 出力テスト

```sh
python3 tests/test_render_phrase.py
```

[tests/test_render_phrase.py](tests/test_render_phrase.py) は、生成したSVGの実際の文字と座標を読み直し、TABの弦・フレットを演奏順に復元して元のJSONと照合します。指板図では使用位置、スケール音の点、ルートの円とその描画順を検査します。開放弦、2桁フレット、同一押弦位置の反復、15F超、B♭/Eの両ルートを含むフィクスチャ（[tests/fixtures/phrases](tests/fixtures/phrases)）で検査し、不正な入力を拒否することも確認します。CIでは全20件の生成済みJSONに対してこのCLIを実行し、SVG/PNG/全20ページ分のPDFを `guitar-phrases-tab` Artifactとして保存します。

## 探索アルゴリズムの詳細

[フレーズ探索アルゴリズムの解説](docs/search-algorithm.md) では、探索木・深さ優先探索・枝刈り・再帰・最適解の選択を図で説明しています。完全性の証明との関係や計算量、今後の高速化についても扱います。

## コードの地図

| 読みたいところ | ファイルと入口 |
|---|---|
| 自然な運指の定義 | [GuitarPhrases.lean](LeanGuitar/GuitarPhrases.lean#L454-L480) の `FitsHand`、`NaturalTransition` |
| フレーズ全体の有効性と証明 | [同ファイル](LeanGuitar/GuitarPhrases.lean#L547-L596) の `NaturalFingering`、`ValidFingered`、`generated_phrase_playable` |
| ボックスと音の条件 | [同ファイル](LeanGuitar/GuitarPhrases.lean#L242-L390) の `allowed`、`checkPhrase` |
| 採点と最適性の証明 | [GuitarOptimization.lean](LeanGuitar/GuitarOptimization.lean) の `shiftCost`、`repetitionCost`、`fingeringCost`、`generate_complete`、`generateOptimal_globally_minimal` |
| コマンドからの呼び出し | [GuitarJson.lean](GuitarJson.lean) の `main` と [出力テスト](tests/test_guitar_json.py) |

<details>
<summary>補足 · ほかの条件から弦飛びの禁止も導ける</summary>

**隣のスケール音へ進み、フレット差が3以内なら、弦を飛ばせるでしょうか？**

レギュラーチューニングでは、隣の弦の開放音との差は5半音、3弦と2弦だけ4半音です。弦を1本飛ばせば、開放音の差は最低でも 4 + 5 = 9 半音。フレットを3つずらして差を縮めても、6半音は残ります。

![スケールの隣接音は2か3半音。フレット差3以内で弦を飛ばすと6半音以上。両者は重ならない](docs/figures/skip.svg)

隣のスケール音までは最大3半音。つまりこの2条件だけで弦飛びは起こりません。これを Lean で書いたのが [no_string_skip](LeanGuitar/GuitarPhrases.lean#L125-L152) です。

```lean
theorem no_string_skip (key : Key) (a b : Note)
    (hadj : AdjacentScaleNotes key a b)
    (hfret : SmallFretStep a b) : NoStringSkip a b :=
  no_skip_of_bounds a b (adjacent_pitch_bound key a b hadj) hfret
```

`theorem` は定理の宣言です。`a b : Note` は任意の2音。`hadj`（順次進行）と `hfret`（フレット差3以内）はそれぞれの条件が成り立つことの証明です。`:=` の直前が結論、直後がその証明です。最後の1行は、内側の括弧から読みます。

```mermaid
flowchart TD
    A["hadj · スケール上で隣り合う"] -->|adjacent_pitch_bound| B["音高差が3半音以内"]
    B --> D["no_skip_of_bounds"]
    C["hfret · フレット差が3以内"] --> D
    D --> E["NoStringSkip a b · 弦を飛ばさない"]
```

関数に値を渡すように、すでに証明した定理に条件の証明を渡すと、新しい結論の証明が得られます。実装では弦の組を36通りに分け、フレット番号を変数のまま残して整数の不等式を解いています。

ビルド後に `lake env lean LeanGuitar/GuitarPhrases.lean` を実行すると、ファイル中の `#check no_string_skip` が定理の型を表示します。上で読んだ2つの仮定と結論がどこにあるか探してみてください。

</details>

### 他のプロジェクトから生成済みJSONを取得する

CIは検証成功後、JSON v3形式で全20通りの13音の最適フレーズ（標準の combined 評価）を生成し、Actions Artifact `guitar-phrases-13` として保存します。ファイル名は `c11.json` から `c54.json` までの各有効な割り当てです。あわせて、それぞれのTAB譜・指板図のSVG/PNGと全20ページ分のPDFを `guitar-phrases-tab` Artifactとして保存します。保持期間はどちらも90日です。

main への push では、ビューアと一緒に、開発の経緯を書いたブログ記事 [docs/blog/article.md](docs/blog/article.md) を [tools/render_blog.py](tools/render_blog.py) で HTML にして [GitHub Pages の /blog/](https://nobishino.github.io/guitar-lean/blog/) に公開します。

GitHub CLIで、mainの成功したCI実行を選んで取得できます。

```sh
run_id=$(gh run list --repo nobishino/guitar-lean --workflow ci.yml --branch main --event push --status success --limit 1 --json databaseId --jq '.[0].databaseId')
gh run download "$run_id" --repo nobishino/guitar-lean --name guitar-phrases-13 --dir generated-json
```

別リポジトリのCIから取得する場合は、対象リポジトリのActions読み取り権限を持つトークンを使用してください。再現性が必要なら実行IDを固定してください。Artifactは永続配布URLではなく、期限切れ後は再生成が必要です。

### バージョン付きの配布（GitHub Releases）

`v*` タグを push すると、CI の検証と全20フレーズの生成が成功した後に、JSON一式を `guitar-phrases-13.zip`、TAB譜・指板図のSVG/PNG/全20ページ分のPDFを `guitar-phrases-tab.zip` として Release に公開します。PDF単体も `guitar-phrases-tab.pdf` として公開します。main への push で GitHub Pages にビューアとB♭版PDFを公開します。B♭以外の11キーはキーごとに並列で通常の最適化を行い、生成器に変更がなければJSONのキャッシュを再利用します。全240枚のSVGが揃った場合だけ公開します。タブのタイトルは `Pentatonic Phrases` で、共有用の文字なし指板図（`web/assets/og-image.png`、1200×630）とファビコンも一緒に公開します。PNGは `python3 tools/render_site_images.py` でSVGから作り直せます。初回は Settings → Pages → Build and deployment → Source を GitHub Actions に設定してください。どちらも既存の `guitar-phrases-13.zip` の互換性に影響しません。

```sh
git switch main
git pull --ff-only
git tag v0.2.0
git push origin v0.2.0
```

公開後は次のURLから取得できます。

- 最新版: https://github.com/nobishino/guitar-lean/releases/latest/download/guitar-phrases-13.zip
- バージョン固定の例（v0.2.0公開後）: https://github.com/nobishino/guitar-lean/releases/download/v0.2.0/guitar-phrases-13.zip

再現性が必要な利用側ではバージョン固定URLを使用してください。v0.1.0はJSON v2のまま保持されます。v3対応前の利用側は最新版URLへの自動追従に注意してください。通常のCIでは従来どおり90日間のArtifact保存のみを行います。

## 検証

Lean の警告もエラーとして確認し、Python 3 で実行結果を検査します。

```sh
lake build
for file in LeanGuitar/*.lean LeanGuitar.lean GuitarJson.lean; do
  lake env lean -DwarningAsError=true "$file" || exit 1
done
python3 tests/test_guitar_json.py
python3 tests/test_render_phrase.py
```

## 由来

要求仕様とモデルが対話・形式検証を通じてどう発展したかは [HISTORY.md](HISTORY.md) を参照してください。

証明済みの定理が何を主張しているかを読み解いた記録は、[コードリーディングの振り返り](docs/retrospective-code-reading.md) にあります。検証（証明が正しいこと）と妥当性確認（主張が意図を表していること）の観点から整理しています。

[lean-study の移行時点](https://github.com/nobishii-agents/lean-study/tree/7fe698cbe7794c63bac0306c11cab8e42cedd01b) からギター関連のコードを分離した。移行前の履歴はリンク先で参照できる。
