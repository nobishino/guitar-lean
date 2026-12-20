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

## 基礎モデル

lean-study の Issue #4 の段階1・2から発展させたもの。レギュラーチューニング、全12キーのマイナーペンタトニックを扱う。
音高は MIDI と同じ半音単位（C4 = 60）。フレットの上限は後の段階で定める。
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

/- 03番の始点は5弦13フレット、終点は4弦8フレット。 -/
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

/- 条件03を表す Prop（命題）。
   例として B♭ では B♭, D♭, E♭, F, A♭ の順に循環する。
   上行の隣接音を先に定義し、下行は引数を交換する。
   音高の差だけでなく、出発音の音名も確認する。 -/
def AscendingAdjacent (key : Key) (a b : Note) : Prop :=
  (relativePitch key a % 12 = 0 ∧ pitch b = pitch a + 3) ∨
  (relativePitch key a % 12 = 3 ∧ pitch b = pitch a + 2) ∨
  (relativePitch key a % 12 = 5 ∧ pitch b = pitch a + 2) ∨
  (relativePitch key a % 12 = 7 ∧ pitch b = pitch a + 3) ∨
  (relativePitch key a % 12 = 10 ∧ pitch b = pitch a + 2)

/- 上行または下行の隣接関係を表す Prop。 -/
def AdjacentScaleNotes (key : Key) (a b : Note) : Prop :=
  AscendingAdjacent key a b ∨ AscendingAdjacent key b a

/- 条件08を表す Prop。フレット差の絶対値が3以内であることを、
   整数の差の上下限として表現する。 -/
def SmallFretStep (a b : Note) : Prop :=
  -3 ≤ (b.fret : Int) - (a.fret : Int) ∧
  (b.fret : Int) - (a.fret : Int) ≤ 3

/- 条件07を表す Prop。弦番号の差が -1 から 1 まで、
   つまり弦を飛ばさず同じ弦か隣の弦へ移ることを表す。 -/
def NoStringSkip (a b : Note) : Prop :=
  -1 ≤ stringNumber b.guitarString - stringNumber a.guitarString ∧
  stringNumber b.guitarString - stringNumber a.guitarString ≤ 1

/- 補足：条件03から音高差の上限を取り出す。
   omega は整数の線形算術を証明する標準タクティク。
   各選言のどの枝でも結論が成り立つことを確認する。 -/
theorem adjacent_pitch_bound (key : Key) (a b : Note)
    (h : AdjacentScaleNotes key a b) :
    -3 ≤ pitch b - pitch a ∧ pitch b - pitch a ≤ 3 := by
  unfold AdjacentScaleNotes AscendingAdjacent at h
  omega

/- 補足：弦番号の組は36通りだが、フレットは任意の自然数。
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

-- 条件03と08から条件07を導く。条件07自体は仮定しない。
theorem no_string_skip (key : Key) (a b : Note)
    (h03 : AdjacentScaleNotes key a b)
    (h08 : SmallFretStep a b) : NoStringSkip a b :=
  no_skip_of_bounds a b (adjacent_pitch_bound key a b h03) h08

#check no_string_skip

end LeanGuitar.Fretboard


/-! # ギターフレーズの形式化（段階3〜7）
仕様: https://docs.google.com/document/d/1sRksRYHxJj7ZyrVxpuX6Xcyc32JgNdcXNQx2DO3JxNo/edit?tab=t.eyr60keaf6tw
-/
namespace LeanGuitar.Phrases
open LeanGuitar.Fretboard

-- 段階3：弦番号は高音弦ほど小さい。
theorem higher_string (a b : Note) (hf : SmallFretStep a b)
    (hs : stringNumber b.guitarString < stringNumber a.guitarString) :
    pitch a < pitch b := by
  rcases a with ⟨sa, fa⟩
  rcases b with ⟨sb, fb⟩
  cases sa <;> cases sb <;>
    simp [pitch, openPitch, SmallFretStep, stringNumber] at * <;> omega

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

def NoDoubleMove (a b c : Note) : Prop :=
  ¬ (stringNumber a.guitarString < stringNumber b.guitarString ∧
     stringNumber b.guitarString < stringNumber c.guitarString) ∧
  ¬ (stringNumber c.guitarString < stringNumber b.guitarString ∧
     stringNumber b.guitarString < stringNumber a.guitarString)

-- 段階4：半音番号をスケール上の歩数に写す。
def scaleIndex (key : Key) (n : Note) : Int := (5 * relativePitch key n + 1) / 12

theorem scale_step (key : Key) (a b : Note) (h : AdjacentScaleNotes key a b) :
    scaleIndex key b = scaleIndex key a + 1 ∨ scaleIndex key b = scaleIndex key a - 1 := by
  unfold AdjacentScaleNotes AscendingAdjacent at h
  unfold scaleIndex
  unfold relativePitch at h ⊢
  omega

inductive Walk (key : Key) : Nat → Note → Note → Prop where
  | zero (a : Note) : Walk key 0 a a
  | step {k : Nat} {a b c : Note} :
      Walk key k a b → AdjacentScaleNotes key b c → Walk key (k+1) a c

theorem walk_bound (key : Key) {k : Nat} {a b : Note} (h : Walk key k a b) :
    -(k : Int) ≤ scaleIndex key b - scaleIndex key a ∧
    scaleIndex key b - scaleIndex key a ≤ (k : Int) ∧
    (scaleIndex key b - scaleIndex key a - (k : Int)) % 2 = 0 := by
  induction h with
  | zero a => simp
  | @step k a b c _ hab ih =>
    have hs := scale_step key b c hab
    omega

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

def highEdge (key : Key) (c : Config) : List Note :=
  (requiredStrings c).map fun s => configNote key c s 3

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

def pairsOK (key : Key) (p : List Note) : Bool :=
  match p with
  | a :: b :: rest =>
    decide (AdjacentScaleNotes key a b ∧ SmallFretStep a b ∧ NoStringSkip a b) &&
      pairsOK key (b :: rest)
  | _ => true

def triplesOK (p : List Note) : Bool :=
  match p with
  | a :: b :: c :: rest =>
    decide ((pitch a = pitch c → a = c) ∧ NoDoubleMove a b c) &&
      triplesOK (b :: c :: rest)
  | _ => true

-- 開放弦を飛ばして比較するが、別の弦が現れたら区間を終える。
def runOK (a : Note) : List Note → Bool
  | [] => true
  | b :: rest =>
    if a.guitarString = b.guitarString then
      decide (a.fret = 0 ∨ b.fret = 0 ∨
        (-5 ≤ (b.fret : Int) - (a.fret : Int) ∧
          (b.fret : Int) - (a.fret : Int) ≤ 5)) && runOK a rest
    else true

def runsOK : List Note → Bool
  | [] => true
  | a :: rest => runOK a rest && runsOK rest

def startsRoot (key : Key) : List Note → Bool
  | [] => false
  | a :: _ => decide (relativePitch key a % 12 = 0)

-- 非空条件と条件04,05,06は順序によらない。条件05は両端の専有位置を使うこと。
def coverage (key : Key) (c : Config) (p : List Note) : Bool :=
  decide (p.length > 0) &&
  p.all (fun n => decide (n ∈ allowed key c)) &&
  p.any (fun n => decide (n ∈ lowEdge key c)) &&
  p.any (fun n => decide (n ∈ highEdge key c)) &&
  (requiredStrings c).all (fun s => p.any (fun n => decide (n.guitarString = s)))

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

instance (key : Key) (c : Config) (p : List Note) : Decidable (ValidPhraseFor key c p) := by
  unfold ValidPhraseFor
  infer_instance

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

theorem all_narrow (c : Config) : narrow bFlat c = true := by
  cases c <;> decide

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

/-- 【仕様1a】1音を指定の手の状態で弾ける条件。人差し指は基準位置、薬指・小指はそこから2または3フレット先、開放弦は0フレットで、手の位置は探索と同じ1〜19。 -/
def FitsHand (n : FingeredNote) : Prop :=
  0 < n.hand.position ∧
  (match n.finger with
  | .openString => n.note.fret = 0 ∧ n.hand.position ≤ 19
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

instance (n : FingeredNote) : Decidable (FitsHand n) := by
  unfold FitsHand
  cases n.finger <;> infer_instance

instance (a b : FingeredNote) : Decidable (NaturalTransition a b) := by
  unfold NaturalTransition
  cases a.finger <;> cases b.finger <;> infer_instance

-- 開放弦を含まない遷移について従来の運指制約を導く。
theorem pinky_no_higher (a b : FingeredNote)
    (_ha : FitsHand a) (hb : FitsHand b)
    (ht : NaturalTransition a b) (hf : a.finger = .pinky) :
    b.note.fret ≤ a.note.fret := by
  cases h : b.finger <;>
    simp [FitsHand, NaturalTransition, hf, h] at hb ht
  · omega
  · omega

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

theorem cross_alternates (a b : FingeredNote)
    (ht : NaturalTransition a b)
    (hs : a.note.guitarString ≠ b.note.guitarString)
    (ho : a.finger ≠ .openString) :
    a.finger ≠ b.finger := by
  intro he
  cases ha : a.finger <;> cases hb : b.finger <;>
    simp [NaturalTransition, ha, hb] at ht he ho
  exact hs ht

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

instance (key : Key) (c : Config) (p : List FingeredNote) : Decidable (ValidFingered key c p) := by
  unfold ValidFingered NaturalFingering
  infer_instance

-- 各押弦位置から有限個の手の状態を作る。
/-- 【アルゴリズム3a】指定ボックスの各音について指と手の位置の候補を列挙し、FitsHand で絞る。 -/
def states (key : Key) (c : Config) : List FingeredNote :=
  (allowed key c).flatMap fun n =>
    (([⟨n, .index, ⟨n.fret⟩⟩, ⟨n, .pinky, ⟨n.fret - 2⟩⟩,
      ⟨n, .pinky, ⟨n.fret - 3⟩⟩] : List FingeredNote) ++
      (List.range 19).map (fun k => FingeredNote.mk n .openString ⟨k+1⟩)).filter fun f => decide (FitsHand f)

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

/-- 全20割り当てに13音の有効なフレーズが存在する。 -/
theorem exists_13_for_all_configs (c : Config) :
    ∃ p, ValidFingered bFlat c p ∧ p.length = 13 := by
  cases c with
  | c11 =>
    refine ⟨[⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s1, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s1, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .pinky, ⟨9⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 14⟩, .index, ⟨14⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s3, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩], ?_, rfl⟩
    decide
  | c12 =>
    refine ⟨[⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s3, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .pinky, ⟨10⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩], ?_, rfl⟩
    decide
  | c13 =>
    refine ⟨[⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s3, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s4, 13⟩, .pinky, ⟨10⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s5, 13⟩, .pinky, ⟨11⟩⟩], ?_, rfl⟩
    decide
  | c14 =>
    refine ⟨[⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s5, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s5, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s6, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s5, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s5, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩], ?_, rfl⟩
    decide
  | c21 =>
    refine ⟨[⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 14⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s1, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 14⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s3, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩], ?_, rfl⟩
    decide
  | c22 =>
    refine ⟨[⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 14⟩, .index, ⟨14⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s3, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s4, 13⟩, .pinky, ⟨10⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩], ?_, rfl⟩
    decide
  | c23 =>
    refine ⟨[⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s4, 13⟩, .pinky, ⟨10⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s5, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s4, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩], ?_, rfl⟩
    decide
  | c24 =>
    refine ⟨[⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s4, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s5, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s5, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s5, 16⟩, .index, ⟨16⟩⟩,
      ⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s6, 16⟩, .pinky, ⟨13⟩⟩,
      ⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩], ?_, rfl⟩
    decide
  | c31 =>
    refine ⟨[⟨⟨.s1, 18⟩, .index, ⟨18⟩⟩,
      ⟨⟨.s1, 16⟩, .index, ⟨16⟩⟩,
      ⟨⟨.s1, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s2, 16⟩, .pinky, ⟨13⟩⟩,
      ⟨⟨.s2, 14⟩, .index, ⟨14⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s3, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 14⟩, .index, ⟨14⟩⟩,
      ⟨⟨.s2, 16⟩, .pinky, ⟨14⟩⟩,
      ⟨⟨.s1, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s1, 16⟩, .index, ⟨16⟩⟩,
      ⟨⟨.s1, 18⟩, .index, ⟨18⟩⟩], ?_, rfl⟩
    decide
  | c32 =>
    refine ⟨[⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 14⟩, .index, ⟨14⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s3, 13⟩, .pinky, ⟨11⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s4, 15⟩, .pinky, ⟨13⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s3, 18⟩, .index, ⟨18⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩], ?_, rfl⟩
    decide
  | c33 =>
    refine ⟨[⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 10⟩, .index, ⟨10⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s3, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s4, 15⟩, .pinky, ⟨13⟩⟩,
      ⟨⟨.s4, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s5, 16⟩, .pinky, ⟨13⟩⟩,
      ⟨⟨.s4, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s4, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s4, 18⟩, .pinky, ⟨15⟩⟩,
      ⟨⟨.s3, 15⟩, .index, ⟨15⟩⟩], ?_, rfl⟩
    decide
  | c34 =>
    refine ⟨[⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s5, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s5, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s5, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s5, 16⟩, .pinky, ⟨13⟩⟩,
      ⟨⟨.s4, 13⟩, .index, ⟨13⟩⟩,
      ⟨⟨.s4, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s4, 18⟩, .index, ⟨18⟩⟩,
      ⟨⟨.s4, 15⟩, .index, ⟨15⟩⟩,
      ⟨⟨.s5, 18⟩, .pinky, ⟨15⟩⟩,
      ⟨⟨.s5, 16⟩, .index, ⟨16⟩⟩,
      ⟨⟨.s6, 18⟩, .pinky, ⟨16⟩⟩], ?_, rfl⟩
    decide
  | c41 =>
    refine ⟨[⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s1, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s1, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s2, 6⟩, .pinky, ⟨4⟩⟩,
      ⟨⟨.s2, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s3, 6⟩, .pinky, ⟨4⟩⟩,
      ⟨⟨.s2, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s2, 9⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩], ?_, rfl⟩
    decide
  | c42 =>
    refine ⟨[⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 6⟩, .pinky, ⟨3⟩⟩,
      ⟨⟨.s2, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .pinky, ⟨6⟩⟩], ?_, rfl⟩
    decide
  | c43 =>
    refine ⟨[⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s4, 6⟩, .pinky, ⟨3⟩⟩,
      ⟨⟨.s4, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s5, 6⟩, .pinky, ⟨3⟩⟩,
      ⟨⟨.s4, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩], ?_, rfl⟩
    decide
  | c44 =>
    refine ⟨[⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s5, 6⟩, .pinky, ⟨3⟩⟩,
      ⟨⟨.s5, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s5, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s6, 4⟩, .pinky, ⟨1⟩⟩,
      ⟨⟨.s5, 1⟩, .index, ⟨1⟩⟩,
      ⟨⟨.s5, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s5, 6⟩, .pinky, ⟨4⟩⟩,
      ⟨⟨.s4, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩], ?_, rfl⟩
    decide
  | c51 =>
    refine ⟨[⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 4⟩, .index, ⟨4⟩⟩,
      ⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s1, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s1, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s2, 9⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩], ?_, rfl⟩
    decide
  | c52 =>
    refine ⟨[⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s4, 6⟩, .pinky, ⟨3⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s2, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s2, 9⟩, .index, ⟨9⟩⟩,
      ⟨⟨.s2, 11⟩, .index, ⟨11⟩⟩], ?_, rfl⟩
    decide
  | c53 =>
    refine ⟨[⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s3, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s3, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 11⟩, .index, ⟨11⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s5, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩], ?_, rfl⟩
    decide
  | c54 =>
    refine ⟨[⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 3⟩, .index, ⟨3⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s4, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s5, 8⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s5, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s6, 9⟩, .pinky, ⟨6⟩⟩,
      ⟨⟨.s5, 6⟩, .index, ⟨6⟩⟩,
      ⟨⟨.s5, 8⟩, .index, ⟨8⟩⟩,
      ⟨⟨.s5, 11⟩, .pinky, ⟨8⟩⟩,
      ⟨⟨.s4, 8⟩, .index, ⟨8⟩⟩], ?_, rfl⟩
    decide

-- 次の問い：局所条件による枝刈りが完全性を損なわないことをどう示すか。
end LeanGuitar.Phrases
