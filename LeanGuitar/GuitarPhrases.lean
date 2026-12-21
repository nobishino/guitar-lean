import Lean

/-!
# ギターフレーズの生成と形式検証

## このファイルの主題と読む順序

目的は、自然な運指を仕様として定義し、その仕様を満たすフレーズを生成する
アルゴリズムを実装し、出力が仕様を満たすことを証明すること。
主要な定義・定理は後半の LeanGuitar.Phrases 名前空間にある。

1. 演奏しやすさの仕様：`FitsHand`（1音の押弦可能性）と
   `NaturalTransition`（隣接2音の運指の自然さ）を定義する。
   `NaturalFingering` はそれらをフレーズ全体に適用した命題。
2. 生成器の全体仕様：`ValidFingered` は従来の音楽・運指条件
   `ValidPhraseFor` と `NaturalFingering` の両方を要求する。
3. アルゴリズム：`states` が候補を列挙し、`search` が深さ優先で
   局所条件を満たす候補を追加する。`generate` が完成候補を全体仕様で絞る。
4. 証明：`generate_sound` は生成結果が `ValidFingered` を満たすこと、
   `generated_phrase_playable` は特に `NaturalFingering` を満たすことを示す。

まず上記の定義と定理を読むと全体像を把握できる。前半は音高、弦、
ボックス、従来の条件と補題を定義するための基礎部分である。
健全性は最終フィルタから従う。探索の完全性は GuitarOptimization で証明する。
実際の演奏者にとっての弾きやすさはモデルの外にある。

## 条件番号

このファイルでは、条件を番号ではなく定義名か短い呼び名で呼ぶ。
後半冒頭に挙げた仕様文書にある生成条件（11項目）の番号との対応は次のとおり。

- 03 順次進行 `AdjacentScaleNotes`：マイナーペンタトニック上で隣の音へ進む。
- 07 弦飛びなし `NoStringSkip`：同じ弦か隣の弦へ移る。
- 08 フレット差3以内 `SmallFretStep`：隣接2音のフレット差の絶対値が3以内。
- 04・05・06：`coverage` で検査する、使える音の範囲に関する条件。
  05は両端の専有音を使うこと。

弦飛びなしは順次進行とフレット差3以内から導ける（`no_string_skip`）ので、その2つの後に定義する。

## 基礎モデル

lean-study の Issue #4 の段階1・2から発展させたもの。コメント中の「段階N」はこの Issue での作業段階の番号。
レギュラーチューニング、全12キーのマイナーペンタトニックを扱う。
音高は MIDI と同じ半音単位（C4 = 60）。Note のフレットには上限を設けない。
実際に使う音は、後半の `allowed`（割り当てごとに使える音）によって有限個に制限される。
-/
namespace LeanGuitar.Fretboard

/- GuitarString はギターの6本の弦を表す有限型。
   s1 が最も細い1弦、s6 が最も太い6弦。 -/
inductive GuitarString where
  | s1 | s2 | s3 | s4 | s5 | s6
  deriving DecidableEq, Repr

/- 弦の順番を整数に写す。差を整数の不等式で扱うための番号。 -/
def stringNumber : GuitarString → Int
  | .s1 => 1 | .s2 => 2 | .s3 => 3
  | .s4 => 4 | .s5 => 5 | .s6 => 6

/- レギュラーチューニングでの各弦の開放音を MIDI 半音番号で表す。 -/
def openPitch : GuitarString → Int
  | .s1 => 64 | .s2 => 59 | .s3 => 55
  | .s4 => 50 | .s5 => 45 | .s6 => 40

/- Note は、押さえる弦とナットから数えたフレット位置の組。
   fret の Nat は0フレット（開放弦）以上の位置を表す。 -/
structure Note where
  guitarString : GuitarString
  fret : Nat
  deriving DecidableEq, Repr

/- 音高は整数の MIDI 半音番号。フレットを1つ進めるごとに半音上がる。 -/
def pitch (n : Note) : Int :=
  openPitch n.guitarString + (n.fret : Int)

/- 同じ音高を異なる弦で押さえられる例。5弦13フレットと4弦8フレットはどちらも B♭（58）。
   Note が等しくなくても pitch が等しくなり得ることを確かめる。 -/
def startNote : Note := ⟨.s5, 13⟩
def endNote : Note := ⟨.s4, 8⟩

example : pitch startNote = 58 := by decide
example : pitch endNote = 58 := by decide
example : startNote ≠ endNote := by decide
example : pitch startNote = pitch endNote := by decide

/-- C を 0 とするルートのピッチクラス。 -/
abbrev Key := Fin 12

def bFlat : Key := 10

/-- ルートからの相対半音数。オクターブを残して歩数の計算にも用いる。 -/
def relativePitch (key : Key) (n : Note) : Int := pitch n - key.val

/- 順次進行（マイナーペンタトニック上で隣の音へ進むこと）のうち、上行の1歩を表す Prop。
   a から b へ、スケール上で1つ上の音に進むことを表す。
   出発音 a の度数（ルートからの半音数 mod 12）ごとに、次のスケール音までの半音差を指定する：
   ルート→♭3 は +3、♭3→4 は +2、4→5 は +2、5→♭7 は +3、♭7→ルート は +2。
   例として B♭ では B♭, D♭, E♭, F, A♭ の順に循環する。
   音高の差だけでなく出発音の度数も確認するので、a と b はどちらもスケール音になる。
   同音の連打やスケール音の跳躍は含まない。弦とフレットの位置は問わない。 -/
def AscendingAdjacent (key : Key) (a b : Note) : Prop :=
  (relativePitch key a % 12 = 0 ∧ pitch b = pitch a + 3) ∨
  (relativePitch key a % 12 = 3 ∧ pitch b = pitch a + 2) ∨
  (relativePitch key a % 12 = 5 ∧ pitch b = pitch a + 2) ∨
  (relativePitch key a % 12 = 7 ∧ pitch b = pitch a + 3) ∨
  (relativePitch key a % 12 = 10 ∧ pitch b = pitch a + 2)

/- 順次進行：マイナーペンタトニック上で上行または下行に1歩進むことを表す Prop。
   下行は上行の引数を交換して表す。 -/
def AdjacentScaleNotes (key : Key) (a b : Note) : Prop :=
  AscendingAdjacent key a b ∨ AscendingAdjacent key b a

/- フレット差3以内を表す Prop。フレット差の絶対値が3以内であることを、
   整数の差の上下限として表現する。 -/
def SmallFretStep (a b : Note) : Prop :=
  -3 ≤ (b.fret : Int) - (a.fret : Int) ∧
  (b.fret : Int) - (a.fret : Int) ≤ 3

/- 弦飛びなしを表す Prop。弦番号の差が -1 から 1 まで、
   つまり弦を飛ばさず同じ弦か隣の弦へ移ることを表す。 -/
def NoStringSkip (a b : Note) : Prop :=
  -1 ≤ stringNumber b.guitarString - stringNumber a.guitarString ∧
  stringNumber b.guitarString - stringNumber a.guitarString ≤ 1

/- `no_string_skip` のための補題1：順次進行なら、隣接2音の音高差が3半音以内であることを取り出す。
   omega は整数の線形算術を証明する標準タクティク。
   各選言のどの枝でも結論が成り立つことを確認する。 -/
theorem adjacent_pitch_bound (key : Key) (a b : Note)
    (h : AdjacentScaleNotes key a b) :
    -3 ≤ pitch b - pitch a ∧ pitch b - pitch a ≤ 3 := by
  unfold AdjacentScaleNotes AscendingAdjacent at h
  omega

/- `no_string_skip` のための補題2：音高差が3半音以内でフレット差も3以内なら、弦を飛ばさない。
   弦番号の組は36通りだが、フレットは任意の自然数。
   場合分けは弦だけに行い、残る不等式は整数算術で証明する。
   この補題はスケールの種類には依存しない。 -/
theorem no_skip_of_bounds (a b : Note)
    (hp : -3 ≤ pitch b - pitch a ∧ pitch b - pitch a ≤ 3)
    (hf : SmallFretStep a b) : NoStringSkip a b := by
  rcases a with ⟨sa, fa⟩
  rcases b with ⟨sb, fb⟩
  cases sa <;> cases sb <;>
    simp [pitch, openPitch, SmallFretStep, NoStringSkip, stringNumber] at * <;>
    omega

-- 順次進行とフレット差3以内から弦飛びなしを導く。
-- そのため生成条件として弦飛びなしを別に課す必要はない。
theorem no_string_skip (key : Key) (a b : Note)
    (hadj : AdjacentScaleNotes key a b)
    (hfret : SmallFretStep a b) : NoStringSkip a b :=
  no_skip_of_bounds a b (adjacent_pitch_bound key a b hadj) hfret

#check no_string_skip

end LeanGuitar.Fretboard


/-! # ギターフレーズの形式化（lean-study Issue #4 の段階3〜7）
仕様: https://docs.google.com/document/d/1sRksRYHxJj7ZyrVxpuX6Xcyc32JgNdcXNQx2DO3JxNo/edit?tab=t.eyr60keaf6tw
-/
namespace LeanGuitar.Phrases
open LeanGuitar.Fretboard

-- 段階3：弦番号は高音弦ほど小さい。
/- モデルの確認（他の証明からは使わない）。フレット差3以内なら、細い弦（弦番号が小さい弦）の音ほど高い。
   隣の弦に限らない。開放弦の差は最小で4半音（3弦→2弦）なので、フレットで3縮めても1半音以上高い。 -/
theorem higher_string (a b : Note) (hf : SmallFretStep a b)
    (hs : stringNumber b.guitarString < stringNumber a.guitarString) :
    pitch a < pitch b := by
  rcases a with ⟨sa, fa⟩
  rcases b with ⟨sb, fb⟩
  cases sa <;> cases sb <;>
    simp [pitch, openPitch, SmallFretStep, stringNumber] at * <;> omega

/- モデルの確認（他の証明からは使わない）。同じ弦で音高が等しければ、フレットも等しく同じ Note になる。
   異なる弦なら同じ音高でも別の Note になり得る（startNote と endNote の例）。 -/
theorem same_pitch_same_string (a b : Note)
    (hs : a.guitarString = b.guitarString) (hp : pitch a = pitch b) :
    a = b := by
  rcases a with ⟨sa, fa⟩
  rcases b with ⟨sb, fb⟩
  change sa = sb at hs
  subst sb
  simp [pitch] at hp
  have h : fa = fb := by omega
  subst fb
  rfl

/- 連続する3音 a, b, c で、同じ向きへの弦移動が2回続かないことを表す Prop。
   弦番号が a < b < c（太い弦へ2回）と c < b < a（細い弦へ2回）を禁止する。
   1弦→2弦→1弦のような往復や、移動後に同じ弦に留まる動きは許す。triplesOK で検査する。 -/
def NoDoubleMove (a b c : Note) : Prop :=
  ¬ (stringNumber a.guitarString < stringNumber b.guitarString ∧
     stringNumber b.guitarString < stringNumber c.guitarString) ∧
  ¬ (stringNumber c.guitarString < stringNumber b.guitarString ∧
     stringNumber b.guitarString < stringNumber a.guitarString)

-- 段階4：半音番号をスケール上の歩数に写す。
/- スケール音に、ルートを0として下から 0, 1, 2, … と番号を振る（割り算は切り捨て）。
   ルート→0、♭3→1、4→2、5→3、♭7→4、1オクターブ上のルート→5。1オクターブで5つ進む。
   スケール外の音にも何らかの値を返すが、以下の定理ではスケール音にだけ使う。 -/
def scaleIndex (key : Key) (n : Note) : Int := (5 * relativePitch key n + 1) / 12

/- 順次進行なら、スケール上の番号（scaleIndex）はちょうど1つ増えるか減る。 -/
theorem scale_step (key : Key) (a b : Note) (h : AdjacentScaleNotes key a b) :
    scaleIndex key b = scaleIndex key a + 1 ∨ scaleIndex key b = scaleIndex key a - 1 := by
  unfold AdjacentScaleNotes AscendingAdjacent at h
  unfold scaleIndex
  unfold relativePitch at h ⊢
  omega

/- Walk key k a b：a から順次進行をちょうど k 回繰り返して b に着くことを表す Prop。
   zero は0歩（a 自身）、step は k 歩の Walk の後にもう1歩進むことを表す。 -/
inductive Walk (key : Key) : Nat → Note → Note → Prop where
  | zero (a : Note) : Walk key 0 a a
  | step {k : Nat} {a b c : Note} :
      Walk key k a b → AdjacentScaleNotes key b c → Walk key (k+1) a c

/- k 歩の Walk では、スケール上の番号の差は -k 以上 k 以下で、k と偶奇が一致する。
   1歩ごとに番号が ±1 動くことから、歩数についての帰納法で示す。 -/
theorem walk_bound (key : Key) {k : Nat} {a b : Note} (h : Walk key k a b) :
    -(k : Int) ≤ scaleIndex key b - scaleIndex key a ∧
    scaleIndex key b - scaleIndex key a ≤ (k : Int) ∧
    (scaleIndex key b - scaleIndex key a - (k : Int)) % 2 = 0 := by
  induction h with
  | zero a => simp
  | @step k a b c _ hab ih =>
    have hs := scale_step key b c hab
    omega

/- ルートから12歩進んでルートに着いたなら、音高差は -24、0、24 のいずれか（2オクターブ下、同じ、2オクターブ上）。
   番号の差は ±12 以内の偶数で、ルートどうしなので5の倍数でもある。よって番号の差は -10、0、10 に限られる。 -/
theorem root_octaves (key : Key) (a b : Note) (h : Walk key 12 a b)
    (ha : relativePitch key a % 12 = 0) (hb : relativePitch key b % 12 = 0) :
    pitch b - pitch a = -24 ∨ pitch b = pitch a ∨ pitch b - pitch a = 24 := by
  have hw := walk_bound key h
  unfold scaleIndex at hw
  unfold relativePitch at ha hb hw
  omega

-- 段階5：20通りの割り当てを有限型にする。
inductive Config where
  | c11 | c12 | c13 | c14
  | c21 | c22 | c23 | c24
  | c31 | c32 | c33 | c34
  | c41 | c42 | c43 | c44
  | c51 | c52 | c53 | c54
  deriving DecidableEq, Repr

/-- 割り当てを (開始ボックス, 開始弦) の0始まりの添字に変換する。 -/
def configIndices : Config → Nat × Nat
  | .c11 => (0, 0)
  | .c12 => (0, 1)
  | .c13 => (0, 2)
  | .c14 => (0, 3)
  | .c21 => (1, 0)
  | .c22 => (1, 1)
  | .c23 => (1, 2)
  | .c24 => (1, 3)
  | .c31 => (2, 0)
  | .c32 => (2, 1)
  | .c33 => (2, 2)
  | .c34 => (2, 3)
  | .c41 => (3, 0)
  | .c42 => (3, 1)
  | .c43 => (3, 2)
  | .c44 => (3, 3)
  | .c51 => (4, 0)
  | .c52 => (4, 1)
  | .c53 => (4, 2)
  | .c54 => (4, 3)

/-- B1 の低い側から1オクターブ分のスケール音を並べる。
    各弦の基準は6フレット。 -/
def scaleFrets (s : GuitarString) : List Nat :=
  match s with
  | .s1 | .s6 => [6, 9, 11, 13, 16]
  | .s2 => [6, 9, 11, 14, 16]
  | .s3 => [6, 8, 10, 13, 15]
  | .s4 => [6, 8, 11, 13, 15]
  | .s5 => [6, 8, 11, 13, 16]

/-- 5音進むごとに12フレット上がる周期的な音列。 -/
def scaleFret (s : GuitarString) (k : Nat) : Nat :=
  (scaleFrets s)[k % 5]! + 12 * (k / 5)

/-- 3本の弦を開始弦から順に取る。 -/
def requiredStrings (c : Config) : List GuitarString :=
  (( [.s1, .s2, .s3, .s4, .s5, .s6] : List GuitarString).drop (configIndices c).2).take 3

/-- 3弦のうち最も低いフレット。基準形はまだオクターブを下げていない。 -/
def shapeBase (c : Config) : Nat :=
  let k := (configIndices c).1
  (requiredStrings c).foldl (fun m s => min m (scaleFret s k)) 24

/-- 3弦全体を一緒に移動する。最小フレットだけを0〜11に正規化し、
    各音の相対位置を保つ。10は基準形のルートB♭。 -/
def configNote (key : Key) (c : Config) (s : GuitarString) (offset : Nat) : Note :=
  let base := shapeBase c
  let low := (base + key.val + 12 - bFlat.val) % 12
  ⟨s, low + (scaleFret s ((configIndices c).1 + offset) - base)⟩

/-- 各ボックスは隣接2音。3ボックスの和集合は各弦の連続4音。 -/
def allowed (key : Key) (c : Config) : List Note :=
  (requiredStrings c).flatMap fun s =>
    (List.range 4).map (configNote key c s)

/-- 両端の専有音。これらを使うことで2ボックスへの収まりを除く。 -/
def lowEdge (key : Key) (c : Config) : List Note :=
  (requiredStrings c).map fun s => configNote key c s 0

/-- 高い側の専有音。lowEdge と対になり、3ボックスの和集合の各弦で最も高いフレットの音。 -/
def highEdge (key : Key) (c : Config) : List Note :=
  (requiredStrings c).map fun s => configNote key c s 3

-- 以下の instance は、各 Prop を decide で真偽判定できるようにする（検査関数で使う）。
instance (key : Key) (a b : Note) : Decidable (AdjacentScaleNotes key a b) := by
  unfold AdjacentScaleNotes AscendingAdjacent
  infer_instance

instance (a b : Note) : Decidable (SmallFretStep a b) := by
  unfold SmallFretStep
  infer_instance

instance (a b : Note) : Decidable (NoStringSkip a b) := by
  unfold NoStringSkip
  infer_instance

instance (a b c : Note) : Decidable (NoDoubleMove a b c) := by
  unfold NoDoubleMove
  infer_instance

/-- 隣接するすべての2音について、順次進行・フレット差3以内・弦飛びなしを検査する。 -/
def pairsOK (key : Key) (p : List Note) : Bool :=
  match p with
  | a :: b :: rest =>
    decide (AdjacentScaleNotes key a b ∧ SmallFretStep a b ∧ NoStringSkip a b) &&
      pairsOK key (b :: rest)
  | _ => true

/-- 連続するすべての3音について検査する。1音目と3音目が同じ音高なら同じ押弦位置であること、
    および同じ向きへの弦移動が2回続かないこと（NoDoubleMove）。 -/
def triplesOK (p : List Note) : Bool :=
  match p with
  | a :: b :: c :: rest =>
    decide ((pitch a = pitch c → a = c) ∧ NoDoubleMove a b c) &&
      triplesOK (b :: c :: rest)
  | _ => true

-- 音 a から見て、同じ弦が続く区間の各音とのフレット差が5以内かを検査する。
-- 開放弦を飛ばして比較するが、別の弦が現れたら区間を終える。
def runOK (a : Note) : List Note → Bool
  | [] => true
  | b :: rest =>
    if a.guitarString = b.guitarString then
      decide (a.fret = 0 ∨ b.fret = 0 ∨
        (-5 ≤ (b.fret : Int) - (a.fret : Int) ∧
          (b.fret : Int) - (a.fret : Int) ≤ 5)) && runOK a rest
    else true

/-- すべての音を起点に runOK を検査する。同じ弦に留まる区間の押弦の幅を5フレット以内に制限する。 -/
def runsOK : List Note → Bool
  | [] => true
  | a :: rest => runOK a rest && runsOK rest

/-- フレーズがルート音から始まるかを検査する。空のフレーズは false。 -/
def startsRoot (key : Key) : List Note → Bool
  | [] => false
  | a :: _ => decide (relativePitch key a % 12 = 0)

-- 使える音の範囲に関する条件（仕様の04・05・06）と非空条件を検査する。どれも音の順序によらない。
-- 両端の専有位置（lowEdge と highEdge）の音をそれぞれ1つ以上使うことも含む。
def coverage (key : Key) (c : Config) (p : List Note) : Bool :=
  decide (p.length > 0) &&
  p.all (fun n => decide (n ∈ allowed key c)) &&
  p.any (fun n => decide (n ∈ lowEdge key c)) &&
  p.any (fun n => decide (n ∈ highEdge key c)) &&
  (requiredStrings c).all (fun s => p.any (fun n => decide (n.guitarString = s)))

/-- 向きのある条件（ルートで始まる、2音・3音の条件、同じ弦の区間の条件）をまとめて検査する。
    checkPhrase で正順と逆順の両方に適用する。 -/
def directionalOK (key : Key) (p : List Note) : Bool :=
  startsRoot key p && pairsOK key p && triplesOK p && runsOK p

-- 段階6：両方向の検査を明示した対称な仕様。
-- coverage も両方向に適用するため、reverse のリスト補題に依存しない。
def checkPhrase (key : Key) (c : Config) (p : List Note) : Bool :=
  (coverage key c p && directionalOK key p) &&
  (coverage key c p.reverse && directionalOK key p.reverse)

/-- 従来のフレーズ条件をまとめた命題。指と手の位置のモデルは後述する。 -/
def ValidPhraseFor (key : Key) (c : Config) (p : List Note) : Prop :=
  checkPhrase key c p = true

-- ValidPhraseFor を decide で判定できるようにする。
instance (key : Key) (c : Config) (p : List Note) : Decidable (ValidPhraseFor key c p) := by
  unfold ValidPhraseFor
  infer_instance

/- 有効なフレーズを逆順にしても有効。checkPhrase が正順と逆順を対称に検査することから従う。 -/
theorem reverse_valid (key : Key) (c : Config) (p : List Note) :
    ValidPhraseFor key c p → ValidPhraseFor key c p.reverse := by
  unfold ValidPhraseFor checkPhrase
  rw [List.reverse_reverse]
  intro h
  rw [Bool.and_comm]
  exact h

-- 各割り当ての許容音域は24半音未満（全ての許容位置の組を検査）。
def narrow (key : Key) (c : Config) : Bool :=
  (allowed key c).all (fun a => (allowed key c).all (fun b =>
    decide (-24 < pitch b - pitch a ∧ pitch b - pitch a < 24)))

/- B♭ では、どの割り当てでも使える音の範囲が24半音未満。20通りすべてを decide で検査する。 -/
theorem all_narrow (c : Config) : narrow bFlat c = true := by
  cases c <;> decide

/- ルートから12歩進んでルートに着き、音高差が24半音未満なら、出発と同じ音高に戻る。
   root_octaves の3通りのうち、±24 が範囲の条件で除かれる。他の証明からは使わない。 -/
theorem same_root_in_narrow_range (key : Key) (a b : Note) (h : Walk key 12 a b)
    (ha : relativePitch key a % 12 = 0) (hb : relativePitch key b % 12 = 0)
    (hr : -24 < pitch b - pitch a ∧ pitch b - pitch a < 24) :
    pitch a = pitch b := by
  have ho := root_octaves key a b h ha hb
  omega

end LeanGuitar.Phrases

namespace LeanGuitar.Phrases
open LeanGuitar.Fretboard

/-! ## 手の状態と運指
人差し指の位置を基準にする。薬指と小指を同一視し、距離2または3。
開放弦の前後では自由に位置を変更できる。人差し指から小指へは位置を維持し、小指から人差し指へは2または3フレット戻り、
同じ指を続ける場合は人差し指の同一弦上の移動だけを許す。
-/
inductive Finger where
  | index | pinky | openString
  deriving DecidableEq, Repr

/-- 人差し指が担当するフレットを手のポジションとする。 -/
structure HandState where
  position : Nat
  deriving DecidableEq, Repr

/-- 音だけでなく、その音を弾く指と手のポジションも記録する。生成器の要素型。 -/
structure FingeredNote where
  note : Note
  finger : Finger
  hand : HandState
  deriving DecidableEq, Repr

/-- 【仕様1a】1音を指定の手の状態で弾ける条件。
    - 人差し指：フレット ＝ 手の位置。
    - 薬指・小指：フレット ＝ 手の位置＋2 または＋3。中指はモデルにないので、＋1 はこの手の形では押さえない。
    - 開放弦：フレット ＝ 0。
    手の位置 > 0 は、人差し指がナット上にある状態を除く。これにより、0フレットの音は必ず開放弦として扱われる。
    また、states が Nat の引き算（2 - 2 = 0 など）で作る、位置0の薬指・小指の候補もこの条件で除かれる。
    開放弦は押さえないので本来は手の位置が決まらないが、FingeredNote には値が必要なので、仮に1に固定する。
    固定すると、開放弦の音1つにつき候補は1つになる。1 にするのは、位置 > 0 の条件を例外なく適用でき、
    JSON v3 の表し方とも一致するため。NaturalTransition は開放弦の前後を常に許すので、この仮の値は移動の判定に使われない。 -/
def FitsHand (n : FingeredNote) : Prop :=
  0 < n.hand.position ∧
  (match n.finger with
  | .openString => n.note.fret = 0 ∧ n.hand.position = 1
  | .index => n.note.fret = n.hand.position
  | .pinky => n.note.fret = n.hand.position + 2 ∨
              n.note.fret = n.hand.position + 3)

/-- 【仕様1b】隣接2音の自然な運指を定義する中心的な命題。人差し指から小指へは位置を維持し、小指から人差し指へは2または3フレット戻り、同じ指の連続は人差し指の同一弦上の移動だけ許す。開放弦の前後は位置移動を自由とする。 -/
def NaturalTransition (a b : FingeredNote) : Prop :=
  match a.finger, b.finger with
  | .index, .pinky => a.hand = b.hand
  | .pinky, .index => a.note.fret = b.note.fret + 2 ∨
                      a.note.fret = b.note.fret + 3
  | .index, .index => a.note.guitarString = b.note.guitarString
  | .pinky, .pinky => False
  | .openString, _ => True
  | _, .openString => True

-- FitsHand と NaturalTransition を decide で判定できるようにする。
instance (n : FingeredNote) : Decidable (FitsHand n) := by
  unfold FitsHand
  cases n.finger <;> infer_instance

instance (a b : FingeredNote) : Decidable (NaturalTransition a b) := by
  unfold NaturalTransition
  cases a.finger <;> cases b.finger <;> infer_instance

-- 開放弦を含まない遷移について従来の運指制約を導く。
-- 以下の4定理は、NaturalTransition から導ける運指の性質を確かめる（他の証明からは使わない）。
/- 薬指・小指の次の音は、それより高いフレットにならない（同じか低い）。 -/
theorem pinky_no_higher (a b : FingeredNote)
    (_ha : FitsHand a) (hb : FitsHand b)
    (ht : NaturalTransition a b) (hf : a.finger = .pinky) :
    b.note.fret ≤ a.note.fret := by
  cases h : b.finger <;>
    simp [FitsHand, NaturalTransition, hf, h] at hb ht
  · omega
  · omega

/- 人差し指から別の弦の押弦へ移るとき、フレットは下がらない（同じか高い）。 -/
theorem index_no_backward_cross (a b : FingeredNote)
    (ha : FitsHand a) (hb : FitsHand b)
    (ht : NaturalTransition a b) (hf : a.finger = .index)
    (hs : a.note.guitarString ≠ b.note.guitarString)
    (ho : b.finger ≠ .openString) :
    a.note.fret ≤ b.note.fret := by
  cases h : b.finger <;>
    simp [FitsHand, NaturalTransition, hf, h] at ha hb ht ho
  · exact False.elim (hs ht)
  · have hp := congrArg HandState.position ht
    omega

/- 開放弦以外から別の弦へ移るときは、指が変わる（人差し指と薬指・小指が交替する）。 -/
theorem cross_alternates (a b : FingeredNote)
    (ht : NaturalTransition a b)
    (hs : a.note.guitarString ≠ b.note.guitarString)
    (ho : a.finger ≠ .openString) :
    a.finger ≠ b.finger := by
  intro he
  cases ha : a.finger <;> cases hb : b.finger <;>
    simp [NaturalTransition, ha, hb] at ht he ho
  exact hs ht

/- 開放弦を含まない遷移で手の位置が変わるのは次の2通りだけ。
   人差し指どうしの同じ弦の移動（スライド）か、薬指・小指から2または3フレット戻る人差し指への移動。 -/
theorem shift_is_slide_or_stretch (a b : FingeredNote)
    (ht : NaturalTransition a b) (hs : a.hand ≠ b.hand)
    (hoa : a.finger ≠ .openString) (hob : b.finger ≠ .openString) :
    (a.finger = .index ∧ b.finger = .index ∧
      a.note.guitarString = b.note.guitarString) ∨
    (a.finger = .pinky ∧ b.finger = .index ∧
      (a.note.fret = b.note.fret + 2 ∨ a.note.fret = b.note.fret + 3)) := by
  cases ha : a.finger <;> cases hb : b.finger <;>
    simp [NaturalTransition, ha, hb] at ht hoa hob ⊢
  · exact ht
  · exact False.elim (hs ht)
  · exact ht

/-- 隣接するすべての2音について NaturalTransition を検査する。 -/
def fingerPairs : List FingeredNote → Bool
  | a :: b :: rest => decide (NaturalTransition a b) && fingerPairs (b :: rest)
  | _ => true

/-- 【仕様1】フレーズ全体が演奏しやすいことを表す中心的な命題。全音が FitsHand を満たし、すべての隣接2音が NaturalTransition を満たすことを要求する。 -/
def NaturalFingering (p : List FingeredNote) : Prop :=
  (p.all (fun n => decide (FitsHand n)) && fingerPairs p) = true

/-- 【仕様2】生成器が満たすべき全体仕様。音楽的条件と自然な運指の両方を要求する。 -/
def ValidFingered (key : Key) (c : Config) (p : List FingeredNote) : Prop :=
  ValidPhraseFor key c (p.map FingeredNote.note) ∧ NaturalFingering p

-- ValidFingered を decide で判定できるようにする（generate の最終検査で使う）。
instance (key : Key) (c : Config) (p : List FingeredNote) : Decidable (ValidFingered key c p) := by
  unfold ValidFingered NaturalFingering
  infer_instance

-- 各押弦位置から有限個の手の状態を作る。
/-- 【アルゴリズム3a】指定ボックスの各音について指と手の位置の候補を列挙し、FitsHand で絞る。 -/
def states (key : Key) (c : Config) : List FingeredNote :=
  (allowed key c).flatMap fun n =>
    ([⟨n, .index, ⟨n.fret⟩⟩, ⟨n, .pinky, ⟨n.fret - 2⟩⟩,
      ⟨n, .pinky, ⟨n.fret - 3⟩⟩, ⟨n, .openString, ⟨1⟩⟩] : List FingeredNote).filter
        fun f => decide (FitsHand f)

-- 残り音数に関する構造再帰。逆順の acc を保持する。
-- 局所条件で枝刈りし、完成時に独立した全体仕様で検査する。
/-- 【アルゴリズム3b】深さ優先探索の本体。残り音数を減らしながら候補を1音ずつ追加し、局所条件に反する枝を捨てる。 -/
def search (key : Key) (c : Config) : Nat → List FingeredNote → List (List FingeredNote)
  | 0, acc => [acc.reverse]
  | k+1, acc =>
    (states key c).flatMap fun n =>
      if (match acc with
          | [] => decide (relativePitch key n.note % 12 = 0)
          | a :: _ => decide (NaturalTransition a n ∧
              AdjacentScaleNotes key a.note n.note ∧ SmallFretStep a.note n.note))
      then search key c k (n :: acc)
      else []

/-- 【アルゴリズム3】生成器の公開入口。割り当て c と音数 length を受け取り、search の結果を ValidFingered で最終検査する。 -/
def generate (key : Key) (c : Config) (length : Nat) : List (List FingeredNote) :=
  (search key c length []).filter fun p => decide (ValidFingered key c p)

/-- 【証明4a】生成器の健全性。任意の出力が全体仕様 ValidFingered を満たす。最終フィルタの性質から証明する。完全性は別の定理が必要。 -/
theorem generate_sound (key : Key) (c : Config) (p : List FingeredNote)
    (length : Nat) (h : p ∈ generate key c length) : ValidFingered key c p := by
  unfold generate at h
  have hp := (List.mem_filter.mp h).2
  exact of_decide_eq_true hp

/-- 【証明4】このファイルの主題となる定理。任意の生成結果が NaturalFingering を満たすことを、generate_sound の右側の連言から取り出す。実際の人間の演奏可能性ではなく、定義した運指モデルに関する保証。 -/
theorem generated_phrase_playable (key : Key) (c : Config) (p : List FingeredNote)
    (length : Nat) (h : p ∈ generate key c length) : NaturalFingering p :=
  (generate_sound key c p length h).2

/-- 存在証明用の運指。各組は（弦、最低フレットからの差、通常の伸び幅、
    最低フレットが0のときの伸び幅）。0は人差し指または開放弦。
    採点や探索の結果とは独立に、次の定理で全件を検査する。 -/
private def shape13 : Config → List (GuitarString × Nat × Nat × Nat)
  | .c11 =>
    [(.s1, 0, 0, 0), (.s2, 3, 3, 0), (.s2, 0, 0, 0), (.s3, 2, 2, 0),
     (.s2, 0, 0, 0), (.s2, 3, 0, 0), (.s2, 5, 2, 2), (.s1, 3, 0, 0),
     (.s1, 5, 0, 0), (.s1, 7, 2, 0), (.s1, 5, 0, 0), (.s2, 8, 3, 3),
     (.s2, 5, 0, 0)]
  | .c12 =>
    [(.s2, 5, 0, 0), (.s3, 7, 2, 2), (.s3, 4, 0, 0), (.s3, 2, 0, 0),
     (.s4, 5, 3, 3), (.s4, 2, 0, 0), (.s4, 0, 0, 0), (.s4, 2, 2, 0),
     (.s3, 0, 0, 0), (.s3, 2, 2, 0), (.s2, 0, 0, 0), (.s2, 3, 0, 0),
     (.s2, 5, 2, 0)]
  | .c13 =>
    [(.s4, 2, 2, 0), (.s4, 0, 0, 0), (.s5, 2, 2, 0), (.s4, 0, 0, 0),
     (.s4, 2, 0, 0), (.s4, 5, 3, 3), (.s3, 2, 0, 0), (.s3, 4, 0, 0),
     (.s3, 7, 3, 0), (.s3, 4, 0, 0), (.s4, 7, 3, 3), (.s4, 5, 0, 0),
     (.s5, 7, 2, 2)]
  | .c14 =>
    [(.s4, 2, 2, 0), (.s4, 0, 0, 0), (.s5, 2, 2, 0), (.s5, 0, 0, 0),
     (.s6, 3, 3, 0), (.s6, 0, 0, 0), (.s6, 3, 0, 0), (.s6, 5, 2, 2),
     (.s5, 2, 0, 0), (.s5, 5, 0, 0), (.s5, 7, 2, 2), (.s4, 5, 0, 0),
     (.s5, 7, 2, 2)]
  | .c21 =>
    [(.s2, 3, 2, 0), (.s2, 1, 0, 0), (.s2, 3, 2, 2), (.s1, 1, 0, 0),
     (.s1, 3, 0, 0), (.s1, 5, 2, 0), (.s1, 3, 0, 0), (.s2, 6, 3, 3),
     (.s2, 3, 0, 0), (.s3, 5, 2, 2), (.s3, 2, 0, 0), (.s3, 5, 0, 0),
     (.s3, 7, 2, 0)]
  | .c22 =>
    [(.s2, 3, 0, 0), (.s2, 6, 3, 0), (.s2, 3, 0, 0), (.s3, 5, 2, 2),
     (.s3, 2, 0, 0), (.s3, 0, 0, 0), (.s4, 3, 3, 0), (.s4, 0, 0, 0),
     (.s4, 3, 0, 0), (.s4, 5, 2, 2), (.s3, 2, 0, 0), (.s3, 5, 0, 0),
     (.s3, 7, 2, 0)]
  | .c23 =>
    [(.s4, 0, 0, 0), (.s5, 3, 3, 0), (.s4, 0, 0, 0), (.s4, 3, 0, 0),
     (.s4, 5, 2, 2), (.s3, 2, 0, 0), (.s3, 5, 0, 0), (.s3, 7, 2, 0),
     (.s3, 5, 0, 0), (.s4, 7, 2, 2), (.s4, 5, 0, 0), (.s5, 8, 3, 3),
     (.s5, 5, 0, 0)]
  | .c24 =>
    [(.s4, 0, 0, 0), (.s5, 3, 3, 0), (.s5, 0, 0, 0), (.s6, 3, 3, 0),
     (.s5, 0, 0, 0), (.s5, 3, 0, 0), (.s5, 5, 2, 2), (.s4, 3, 0, 0),
     (.s4, 5, 0, 0), (.s4, 7, 2, 0), (.s4, 5, 0, 0), (.s5, 8, 3, 3),
     (.s5, 5, 0, 0)]
  | .c31 =>
    [(.s2, 1, 0, 0), (.s3, 3, 2, 2), (.s2, 1, 0, 0), (.s2, 4, 0, 0),
     (.s2, 6, 2, 2), (.s1, 3, 0, 0), (.s1, 6, 0, 0), (.s1, 8, 2, 0),
     (.s1, 6, 0, 0), (.s2, 8, 2, 2), (.s2, 6, 0, 0), (.s3, 8, 2, 2),
     (.s3, 5, 0, 0)]
  | .c32 =>
    [(.s2, 1, 0, 0), (.s3, 3, 2, 2), (.s3, 0, 0, 0), (.s4, 3, 3, 0),
     (.s4, 1, 0, 0), (.s4, 3, 0, 0), (.s4, 5, 2, 2), (.s3, 3, 0, 0),
     (.s3, 5, 0, 0), (.s3, 8, 3, 3), (.s2, 6, 0, 0), (.s3, 8, 2, 2),
     (.s3, 5, 0, 0)]
  | .c33 =>
    [(.s3, 5, 0, 0), (.s4, 8, 3, 3), (.s4, 5, 0, 0), (.s4, 3, 0, 0),
     (.s5, 6, 3, 3), (.s5, 3, 0, 0), (.s5, 1, 0, 0), (.s5, 3, 2, 2),
     (.s4, 1, 0, 0), (.s4, 3, 2, 0), (.s3, 0, 0, 0), (.s3, 3, 0, 0),
     (.s3, 5, 2, 0)]
  | .c34 =>
    [(.s5, 2, 2, 0), (.s5, 0, 0, 0), (.s6, 2, 2, 0), (.s5, 0, 0, 0),
     (.s5, 2, 0, 0), (.s5, 5, 3, 3), (.s4, 2, 0, 0), (.s4, 4, 0, 0),
     (.s4, 7, 3, 0), (.s4, 4, 0, 0), (.s5, 7, 3, 3), (.s5, 5, 0, 0),
     (.s6, 7, 2, 2)]
  | .c41 =>
    [(.s1, 5, 0, 0), (.s2, 8, 3, 3), (.s2, 5, 0, 0), (.s2, 3, 0, 0),
     (.s3, 5, 2, 2), (.s3, 2, 0, 0), (.s3, 0, 0, 0), (.s3, 2, 0, 0),
     (.s3, 5, 3, 3), (.s2, 3, 0, 0), (.s2, 5, 2, 2), (.s1, 3, 0, 0),
     (.s1, 5, 2, 0)]
  | .c42 =>
    [(.s3, 2, 2, 0), (.s3, 0, 0, 0), (.s4, 2, 2, 0), (.s3, 0, 0, 0),
     (.s3, 2, 0, 0), (.s3, 5, 3, 3), (.s2, 3, 0, 0), (.s2, 5, 0, 0),
     (.s2, 8, 3, 0), (.s2, 5, 0, 0), (.s3, 7, 2, 2), (.s3, 5, 0, 0),
     (.s4, 7, 2, 2)]
  | .c43 =>
    [(.s3, 2, 2, 0), (.s3, 0, 0, 0), (.s4, 2, 2, 0), (.s4, 0, 0, 0),
     (.s5, 3, 3, 0), (.s5, 0, 0, 0), (.s5, 3, 0, 0), (.s5, 5, 2, 2),
     (.s4, 2, 0, 0), (.s4, 5, 0, 0), (.s4, 7, 2, 2), (.s3, 5, 0, 0),
     (.s4, 7, 2, 2)]
  | .c44 =>
    [(.s5, 0, 0, 0), (.s6, 3, 3, 0), (.s5, 0, 0, 0), (.s5, 3, 0, 0),
     (.s5, 5, 2, 2), (.s4, 2, 0, 0), (.s4, 5, 0, 0), (.s4, 7, 2, 0),
     (.s4, 5, 0, 0), (.s5, 7, 2, 2), (.s5, 5, 0, 0), (.s6, 8, 3, 3),
     (.s6, 5, 0, 0)]
  | .c51 =>
    [(.s1, 3, 2, 0), (.s1, 1, 0, 0), (.s2, 3, 2, 2), (.s2, 1, 0, 0),
     (.s3, 3, 2, 2), (.s3, 0, 0, 0), (.s3, 3, 0, 0), (.s3, 5, 2, 2),
     (.s2, 3, 0, 0), (.s2, 6, 0, 0), (.s2, 8, 2, 2), (.s1, 6, 0, 0),
     (.s2, 8, 2, 2)]
  | .c52 =>
    [(.s2, 8, 2, 0), (.s2, 6, 0, 0), (.s2, 3, 0, 0), (.s3, 5, 2, 2),
     (.s3, 3, 0, 0), (.s3, 0, 0, 0), (.s4, 3, 3, 0), (.s3, 0, 0, 0),
     (.s3, 3, 0, 0), (.s3, 5, 2, 2), (.s2, 3, 0, 0), (.s2, 6, 0, 0),
     (.s2, 8, 2, 0)]
  | .c53 =>
    [(.s3, 0, 0, 0), (.s4, 3, 3, 0), (.s4, 0, 0, 0), (.s5, 3, 3, 0),
     (.s4, 0, 0, 0), (.s4, 3, 0, 0), (.s4, 5, 2, 2), (.s3, 3, 0, 0),
     (.s3, 5, 0, 0), (.s3, 7, 2, 0), (.s3, 5, 0, 0), (.s4, 8, 3, 3),
     (.s4, 5, 0, 0)]
  | .c54 =>
    [(.s4, 5, 0, 0), (.s5, 8, 3, 3), (.s5, 5, 0, 0), (.s5, 3, 0, 0),
     (.s6, 6, 3, 3), (.s6, 3, 0, 0), (.s6, 1, 0, 0), (.s6, 3, 2, 2),
     (.s5, 1, 0, 0), (.s5, 3, 2, 0), (.s4, 0, 0, 0), (.s4, 3, 0, 0),
     (.s4, 5, 2, 0)]

/-- 13音の具体例を即座に取得する。最適性は要求しない。 -/
def example13 (key : Key) (c : Config) : List FingeredNote :=
  let low := (shapeBase c + key.val + 12 - bFlat.val) % 12
  (shape13 c).map fun (s, delta, normal, atNut) =>
    let fret := low + delta
    let stretch := if low = 0 then atNut else normal
    let finger := if fret = 0 then Finger.openString
                  else if stretch = 0 then Finger.index else Finger.pinky
    ⟨⟨s, fret⟩, finger, ⟨max 1 (fret - stretch)⟩⟩

-- example13 が、全20割り当て × 12キーで有効な13音であることを示す。
-- 各割り当てについて12キーをカーネルで検査する。
set_option maxHeartbeats 8000000 in
theorem example13_valid (key : Key) (c : Config) :
    ValidFingered key c (example13 key c) ∧ (example13 key c).length = 13 := by
  cases c <;> revert key <;> decide

/- 解の存在：どのキーとどの割り当てでも、有効な13音のフレーズが存在する。 -/
theorem exists_13_for_all_keys_and_configs (key : Key) (c : Config) :
    ∃ p, ValidFingered key c p ∧ p.length = 13 :=
  ⟨example13 key c, example13_valid key c⟩

/- 上の定理の B♭ の場合。 -/
theorem exists_13_for_all_configs (c : Config) :
    ∃ p, ValidFingered bFlat c p ∧ p.length = 13 :=
  exists_13_for_all_keys_and_configs bFlat c

end LeanGuitar.Phrases
