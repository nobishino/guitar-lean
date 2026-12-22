# ギターの「弾きやすい運指」を Lean 4 で書いてみた（仮）

趣味のギターで、ペンタトニックスケールの練習をしています。ペンタトニックスケールには、ボックスと呼ばれる、弾くためのポジションが5種類あります。

![B♭マイナーペンタトニックの5つのボックスの指板図。ボックス1は6〜9F、ボックス2は8〜11F、ボックス3は10〜14F、ボックス4は13〜16F、ボックス5は15〜18Fで、各弦に2音ずつ並ぶ。ルートのB♭を黒丸、そのほかのスケール音を白丸で示す](images/pentatonic-boxes.svg)

5種類をそれぞれ覚えるには覚えたのですが、一箇所のボックスを下から上に弾くのはうまくできても、それ以外の動きがうまくできませんでした。そこで、隣り合う3つのボックスにまたがったフレーズを練習しながら、ボックスの形を同時に頭の中に思い描く練習をしようと思いつきました。例えば次のTAB譜のようなフレーズです。

![ボックス2〜4にまたがる13音の練習フレーズのTAB譜。2弦11・9・11F、1弦9・11・13・11F、2弦14・11F、3弦13・10・13・15Fと続く。guitar-lean で生成したもの](images/tab-example.svg)

最初にいくつかこういうフレーズを自分で考えて、それをお手本にChatGPTに他のポジションのフレーズを作ってもらおうとしました。それにあたって弾きやすいフレーズであるための条件を説明したのですが、出てきたフレーズは、説明した条件は満たしているのに実際には弾きにくい、ということが何回か起きました。

![ChatGPT が出した弾きにくいTAB譜の例。8〜12音目で、4弦11F・4弦8F・3弦6F・4弦8F・5弦11Fと続き、10音目の3弦6Fが弾きにくい](images/chatgpt-hard-tab.svg)

そこで(実用とLean 4の勉強を兼ねて)、弾きやすいフレーズであるための条件を Lean 4 でモデル化し、生成アルゴリズムもプログラムとして書いて、生成されたフレーズが条件を満たしていることを証明してみることにしました。それが [guitar-lean](https://github.com/nobishino/guitar-lean) です。できあがったフレーズは[練習サイト](https://nobishino.github.io/guitar-lean/)で弾けます。

この記事では、まず最終的にできあがったモデルのうち、一番面白かった「運指が自然である」という性質が Lean のコード上でどう表現されているのか、それがギターの指板上で何を意味しているのかを、図と一緒に紹介します。また、生成結果を見て仕様そのものを直すことになった話をします。

## 運指付きの1音

ChatGPTに自分が出していた条件には運指のことは含めていませんでした。運指のことまで言わなくても、弾きやすいフレーズを作れるんじゃないかと甘く考えていたためです。

Leanでの生成を始める段階で、運指まで含めてちゃんとモデルを作ることにしました。具体的には、フレーズの中の1音を「押さえる場所」「使う指」「手の位置」の3つの組で表しています。（以下のコードは [LeanGuitar/GuitarPhrases.lean](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean) からの抜粋で、`deriving` の行と証明は省いています）。

```lean
inductive Finger where
  | index | pinky | openString

structure HandState where
  position : Nat

structure FingeredNote where
  note : Note
  finger : Finger
  hand : HandState
```

[LeanGuitar/GuitarPhrases.lean#L438-L451](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L438-L451)

- `Note` は、弦とフレットの組です。音の高さではなく押さえる場所を記録しているので、同じ B♭ でも1弦6Fと2弦11Fは区別されます。
- `Finger` は使う指で、人差し指（`index`）、薬指・小指（`pinky`）、開放弦（`openString`）の3種類です。
  - 開放弦というのは弦から指を離してピッキングすることです。
  - 薬指・小指をpinkyにまとめているのは、今回作りたいペンタトニックフレーズの場合は「薬指もしくは小指で弾く」という指定で十分だからです。中指を使わないモデルになっているのもそのためです。
- `HandState` は手の位置で、人差し指が担当するフレットのことです。

この `FingeredNote` を演奏順に並べたリストがフレーズです。運指が自然であるかどうかは、「1音ずつ押さえられるか」と「隣の音へ移れるか」の2段階で調べます。

### 補足

`Note`が弦とフレットの組なので、`Note`を並べた`List Note`はギターの通常のTAB譜と等価な情報を持っています。

![B♭マイナーペンタトニックの11音の普通のTAB譜。1弦の6・9・11・9F、2弦の11・9・11・14・11F、3弦13F、2弦11Fと続く](images/tab-plain.svg)

ただし、8分音符とか休符などのリズム・音価の情報は今回のモデルには入っていません。自分の練習目的のために不要だったためです。

`FingeredNote`は`Note`よりも情報が詳しくて、どこに手を置いてどの指で押さえるか、という運指指示まで書き込んだTAB譜に相当するのが`List FingeredNote`です。

![同じ11音に、使う指と手の位置を書き込んだTAB譜。指は人差し指・人差し指・小指・人差し指・小指・人差し指・人差し指・小指・人差し指・小指・人差し指。手の位置は6、9、9、9、9、9、11、11、11、11、11で、2音目と7音目で手の位置が変わる](images/tab-fingered.svg)


ピアノの楽譜に例えるなら、`List Note`は書き込みのない五線譜で、`List FingeredNote`は全部の音符に指番号を振ってある状態の五線譜に相当します。※ギターはピアノと異なり同じ音高の音を複数の場所で鳴らせるので、五線譜-TAB譜-運指つきTAB譜の三段階で情報が増やせます。このうち後者の2つが今回のLeanモデルに含まれていることになります。

## 1音を、その手の位置で押さえられるか

1音目の条件が `FitsHand` です。

```lean
def FitsHand (n : FingeredNote) : Prop :=
  0 < n.hand.position ∧
  (match n.finger with
  | .openString => n.note.fret = 0 ∧ n.hand.position = 1
  | .index => n.note.fret = n.hand.position
  | .pinky => n.note.fret = n.hand.position + 2 ∨
              n.note.fret = n.hand.position + 3)
```

[LeanGuitar/GuitarPhrases.lean#L463-L469](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L463-L469)

指板の上で描くと、こうなります。

![FitsHand の図。3弦の9F〜13Fで、手の位置が10のとき、人差し指は10F、11Fは中指の場所で使わず、薬指・小指は12Fか13Fを押さえる](images/fits-hand.svg)

- 人差し指は、手の位置のフレットちょうどを押さえます。
- 薬指・小指は、手の位置から2か3フレット先を押さえます。1フレット先は中指の場所ですが、モデルに中指はないので、この手の形では押さえません。4フレット先も押さえようと思えば押さえられますが、必要ないのと、ちょっと弾きにくい動きになるのでこのモデルでは禁止してます。
- 開放弦は0Fです。押さえないので本来は手の位置が決まりませんが、値が必要なので仮に1にしています。

## 隣の音へ移れるか

運指モデルの中心が、隣り合う2音の指の移り方を決める `NaturalTransition` です。前の音 `a` と次の音 `b` の指の組み合わせで場合分けしています。

```lean
def NaturalTransition (a b : FingeredNote) : Prop :=
  match a.finger, b.finger with
  | .index, .pinky => a.hand = b.hand
  | .pinky, .index => a.note.fret = b.note.fret + 2 ∨
                      a.note.fret = b.note.fret + 3
  | .index, .index => a.note.guitarString = b.note.guitarString
  | .pinky, .pinky => False
  | .openString, _ => True
  | _, .openString => True
```

[LeanGuitar/GuitarPhrases.lean#L472-L480](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L472-L480)

1行ずつ、指板の上の動きに直すと次のとおりです。

![NaturalTransition の図。人差し指から薬指・小指へは手の位置を保つ。薬指・小指から人差し指へは2か3フレット低い所へ移り、手の位置は1つずれてもよい。人差し指を続けるのは同じ弦の上のスライドだけ。薬指・小指は続けて使わない](images/transitions.svg)

| コードの行 | 指板の上での意味 |
|---|---|
| `.index, .pinky => a.hand = b.hand` | 人差し指から薬指・小指へは、手の位置を保ったまま指を替える。別の弦に移ってもよい |
| `.pinky, .index => ...` | 薬指・小指から人差し指へは、2か3フレット低い所へ移る。手の位置ではなくフレットの差で書いてある |
| `.index, .index => 同じ弦` | 人差し指を続けるのは、同じ弦の上を移るときだけ。つまりスライド |
| `.pinky, .pinky => False` | 薬指・小指は続けて使わない。小指でスライドもしない |
| `.openString` の2行 | 開放弦の前後は、指も手の位置も自由に変えてよい |

2行目だけ、手の位置ではなくフレットの差で書かれています。これがこの記事の後半の話につながるところで、小指で押さえたまま、人差し指を伸ばしたり縮めたりする動きを許しています。

フレーズ全体については、全部の音が `FitsHand` を満たし、隣り合う全部の2音が `NaturalTransition` を満たすことを `NaturalFingering` として要求します。そして、生成器が出すどのフレーズもこれを満たす、というのが次の定理（[`generated_phrase_playable`](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L594-L595)）です。

```lean
theorem generated_phrase_playable (key : Key) (c : Config) (p : List FingeredNote)
    (length : Nat) (h : p ∈ generate key c length) : NaturalFingering p
```

[LeanGuitar/GuitarPhrases.lean#L594-L595](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L594-L595)

ちなみに、ペンタトニックフレーズで薬指と小指を連続使用するフレーズは普通に考えられます。今回ペンタトニックフレーズの中でも順次進行するものに限って生成しようと思ったので連続使用そのものを禁止しました。

## モデルから導出された付随的な定理

- 薬指・小指の次の音は、それより高いフレットにならない（[`pinky_no_higher`](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L494-L497)）
- 人差し指から別の弦の押弦へ移るとき、フレットは下がらない（[`index_no_backward_cross`](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L504-L509)）
- 開放弦以外から別の弦へ移るときは、人差し指と薬指・小指が交替する（[`cross_alternates`](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L517-L521)）
- 手の位置が変わるのは、人差し指の同じ弦のスライドか、薬指・小指から2か3フレット戻る人差し指への移動だけ（[`shift_is_slide_or_stretch`](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L529-L535)）

これらの性質は個別に要求しなくても他の要求事項から定理として導出されてました。

このようについでのように(？)導出される定理は必ずしも証明したい主定理に必要でなかったりするのですが、そういう定理の主張を読むのもモデル自体の妥当性を確認するために役立つのだそうです。ここで変な定理が証明されてしまっていたらモデル自体を疑うきっかけにできるということですね。物理や数学で出てきた式でx->♾️にしてみておかしくないかチェックするのとちょっと似ているかもしれません。

## 出力を見て、仕様の方を直した話

実はLeanで出力アルゴリズムを作った最初のバージョンでは、自然な運指(NaturalFingering)は今より狭い条件でモデリングしていました。

最終的には次のようになったのですが、

```lean
  | .pinky, .index => a.note.fret = b.note.fret + 2 ∨
                      a.note.fret = b.note.fret + 3
```

[LeanGuitar/GuitarPhrases.lean#L475-L476](https://github.com/nobishino/guitar-lean/blob/85a7c569868f07143a5b6e0b138be0196374d7d5/LeanGuitar/GuitarPhrases.lean#L475-L476)

最初はこうなっていたようです。

```lean
  | .pinky, .index => a.hand = b.hand
```

[LeanGuitar/GuitarPhrases.lean#L395](https://github.com/nobishino/guitar-lean/blob/9e01c23a15f24faf0f3bd73e3b12c81adf90e7d4/LeanGuitar/GuitarPhrases.lean#L395)（伸縮を許す前のコミット）

薬指・小指から人差し指へ移るときも、手の位置を保たなければいけない、というルールです。手の位置というのはこのモデルだと人差し指を置くフレット数で定義しているので、人差し指→小指→人差し指という運指の時に最初と最後が同じフレットじゃないといけないという条件になっています。

![小指を支点にした人差し指の伸縮の図。2弦13Fを小指で押さえ、手の位置が11のとき、最初のルールでは次の3弦の人差し指は11Fだけ。今のルールでは小指の13Fを支点に人差し指を10Fまで伸ばせて、手の位置が11から10になる](images/pinky-pivot.svg)

実際にギターを弾く場合は小指を押弦している間に人差し指を隣のフレットに移動するのは簡単にできます。つまり厳しすぎて妥当じゃない仕様を書いてしまっていました。

これに気づいたのは特定の弦・ボックスで解がないという結果になってしまい、解がないという結果を不審だと思ってなぜそうなってしまったのか調査してもらった時です。つまり形式検証されたプログラムの出力が自分の直観からしておかしいので、モデルの部分に疑いをかけた、という流れだったと言えそうです。

## おわりに

形式検証は、先に決まっている仕様をプログラムが満たしていることを保証するためだけでなく、仕様自体が妥当なのかどうかを検証するのにも役立つと思いました。そのあたりはKent Beckのテスト駆動開発の中でテストコード自体もインクリメンタルに発展していくのと少し似ているように思いました。


