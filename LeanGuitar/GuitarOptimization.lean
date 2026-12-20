import LeanGuitar.GuitarPhrases

/-!
# ギターフレーズのスコアリングと最適化

GuitarPhrases の制約充足モデルを変更せずに再利用する。
1. `fingeringCost` は手の移動と押弦位置の反復を合算する。
2. `generateOptimal` は任意の自然数値評価関数を受け取り、最小コストのものを選ぶ。
3. `generateOptimal_sound` と `generateOptimal_minimal` は健全性と
   生成候補内での最適性を示す。後半では探索の完全性と仕様全体での最適性も扱う。
-/
namespace LeanGuitar.Optimization
open LeanGuitar.Fretboard LeanGuitar.Phrases

/-- 区間内で既に n 回移動した場合、次の移動の追加コストは 2*n+1。
    1,3,5,... の総和が移動回数の二乗になる。 -/
def shiftIncrement (n : Nat) : Nat := 2 * n + 1

theorem square_increment (n : Nat) :
    (n + 1) * (n + 1) = n * n + shiftIncrement n := by
  simp [shiftIncrement, Nat.add_mul, Nat.mul_add]
  omega

/-- 押弦間の移動。小指から人差し指への伸縮免除は直接の遷移に限る。 -/
def chargedShift (a b : FingeredNote) (viaOpen : Bool := false) : Bool :=
  decide (a.hand ≠ b.hand ∧ (viaOpen = true ∨ ¬ (a.finger = .pinky ∧ b.finger = .index)))

/-- a は直前の押弦、n はその弦の区間内の移動回数。
    開放弦の位置は読まず、別の弦を経由した事実は元の弦に戻っても残す。 -/
private def costFrom (a : FingeredNote) (n : Nat) (viaOpen crossed : Bool) :
    List FingeredNote → Nat
  | [] => 0
  | b :: rest =>
    let changedString := crossed || decide (a.note.guitarString ≠ b.note.guitarString)
    if b.finger = .openString then
      costFrom a n true changedString rest
    else if changedString then
      (if chargedShift a b viaOpen then 1 else 0) + costFrom b 0 false false rest
    else if chargedShift a b viaOpen then
      shiftIncrement n + costFrom b (n+1) false false rest
    else costFrom b n false false rest

/-- 最初の押弦までの開放弦と最後の押弦以降の開放弦には移動点を付けない。 -/
def shiftCost : List FingeredNote → Nat
  | [] => 0
  | a :: rest =>
    if a.finger = .openString then shiftCost rest
    else costFrom a 0 false false rest

/-- 同じ移動回数なら、区間を分けた方がコストは増えない。 -/
theorem split_cost (a b : Nat) :
    a*a + b*b ≤ (a+b)*(a+b) := by
  simp [Nat.add_mul, Nat.mul_add]
  omega

/-- 位置を再使用するまでの音順の差。1音挟んで戻ると差は2。 -/
def repeatPenalty (gap : Nat) : Nat :=
  if gap ≤ 2 then 3 else if gap ≤ 4 then 2 else 1

/-- 先頭の位置と一致する後続音をすべて数える。指と手の位置は比較しない。 -/
private def repeatsFrom (first : Note) (gap : Nat) : List FingeredNote → Nat
  | [] => 0
  | b :: rest =>
    (if first = b.note then repeatPenalty gap else 0) +
      repeatsFrom first (gap + 1) rest

/-- 各ペアを先に出た音から一度だけ採点する。弦をまたいでも数え続ける。 -/
def repetitionCost : List FingeredNote → Nat
  | [] => 0
  | a :: rest => repeatsFrom a.note 1 rest + repetitionCost rest

abbrev Cost := List FingeredNote → Nat

/-- 標準の評価関数。どちらのコストも小さいほど望ましい。 -/
def fingeringCost (p : List FingeredNote) : Nat :=
  shiftCost p + repetitionCost p

/-- 候補リストから最小コストの要素を選ぶ。同点なら先頭側を優先する。 -/
def cheapest (cost : Cost) : List (List FingeredNote) → Option (List FingeredNote)
  | [] => none
  | p :: rest =>
    match cheapest cost rest with
    | none => some p
    | some q => if cost p ≤ cost q then some p else some q

theorem cheapest_mem (cost : Cost) (ps : List (List FingeredNote)) (p : List FingeredNote)
    (h : cheapest cost ps = some p) : p ∈ ps := by
  induction ps with
  | nil => simp [cheapest] at h
  | cons a rest ih =>
    cases e : cheapest cost rest with
    | none =>
      simp [cheapest, e] at h
      subst p
      simp
    | some q =>
      by_cases hc : cost a ≤ cost q
      · simp [cheapest, e, hc] at h
        subst p
        simp
      · simp [cheapest, e, hc] at h
        subst p
        exact List.mem_cons_of_mem a (ih e)

theorem cheapest_minimal (cost : Cost) (ps : List (List FingeredNote)) (p : List FingeredNote)
    (h : cheapest cost ps = some p) (q : List FingeredNote) (hq : q ∈ ps) :
    cost p ≤ cost q := by
  induction ps generalizing p with
  | nil => simp at hq
  | cons a rest ih =>
    cases e : cheapest cost rest with
    | none =>
      have empty : rest = [] := by
        cases rest with
        | nil => rfl
        | cons b bs =>
          cases eb : cheapest cost bs with
          | none => simp [cheapest, eb] at e
          | some z =>
            by_cases hz : cost b ≤ cost z <;>
              simp [cheapest, eb, hz] at e
      subst rest
      simp [cheapest] at h
      simp at hq
      subst p
      subst q
      exact Nat.le_refl _
    | some b =>
      by_cases hc : cost a ≤ cost b
      · simp [cheapest, e, hc] at h
        subst p
        rcases List.mem_cons.mp hq with rfl | hrest
        · exact Nat.le_refl _
        · exact Nat.le_trans hc (ih b e hrest)
      · simp [cheapest, e, hc] at h
        subst p
        rcases List.mem_cons.mp hq with rfl | hrest
        · omega
        · exact ih b e hrest

/-- 最適化生成器。GuitarPhrases の全候補を列挙してから最小コストを選ぶ。 -/
def generateOptimal (key : Key) (cost : Cost) (c : Config) (length : Nat) : Option (List FingeredNote) :=
  cheapest cost (generate key c length)

theorem generateOptimal_sound (key : Key) (cost : Cost) (c : Config) (length : Nat) (p : List FingeredNote)
    (h : generateOptimal key cost c length = some p) : ValidFingered key c p :=
  generate_sound key c p length (cheapest_mem cost (generate key c length) p h)

theorem generateOptimal_minimal (key : Key) (cost : Cost) (c : Config) (length : Nat) (p q : List FingeredNote)
    (h : generateOptimal key cost c length = some p) (hq : q ∈ generate key c length) :
    cost p ≤ cost q :=
  cheapest_minimal cost (generate key c length) p h q hq

-- 次の問い：全列挙を避ける枝刈りをしても最適解を失わないことをどう示すか。

/-! ## 完全性
B♭の20割り当てには開放弦がない。以下の完全性証明ではこの事実に依存せず、
開放弦では仕様の一意な表現を使う。
-/
theorem allowed_nonzero (c : Config) :
    (allowed bFlat c).all (fun n => decide (n.fret ≠ 0)) = true := by
  cases c <;> decide

theorem states_complete (key : Key) (c : Config) (f : FingeredNote)
    (hn : f.note ∈ allowed key c) (hf : FitsHand f) : f ∈ states key c := by
  unfold states
  apply List.mem_flatMap.mpr
  refine ⟨f.note, hn, List.mem_filter.mpr ⟨?_, decide_eq_true hf⟩⟩
  rcases f with ⟨n, finger, ⟨pos⟩⟩
  cases finger with
  | index =>
    simp [FitsHand] at hf
    have he : n.fret = pos := hf.2
    subst pos
    simp
  | pinky =>
    simp [FitsHand] at hf
    rcases hf.2 with h | h
    · have he : n.fret - 2 = pos := by omega
      simp [he]
    · have he : n.fret - 3 = pos := by omega
      simp [he]
  | openString =>
    simp [FitsHand] at hf
    have he : pos = 1 := by omega
    subst pos
    simp

/-- 探索の局所条件を残りの音列に対して再帰的に表す。 -/
def LocalPath (key : Key) (acc : List FingeredNote) : List FingeredNote → Prop
  | [] => True
  | b :: rest =>
    (match acc with
     | [] => relativePitch key b.note % 12 = 0
     | a :: _ => NaturalTransition a b ∧
         AdjacentScaleNotes key a.note b.note ∧ SmallFretStep a.note b.note) ∧
    LocalPath key (b :: acc) rest

theorem local_tail (key : Key) (acc : List FingeredNote) (p : List FingeredNote)
    (hp : pairsOK key (p.map FingeredNote.note) = true)
    (hf : fingerPairs p = true)
    (hb : match acc, p with
      | _, [] => True
      | [], b :: _ => relativePitch key b.note % 12 = 0
      | a :: _, b :: _ => NaturalTransition a b ∧
          AdjacentScaleNotes key a.note b.note ∧ SmallFretStep a.note b.note) :
    LocalPath key acc p := by
  induction p generalizing acc with
  | nil => trivial
  | cons b rest ih =>
    refine ⟨?_, ?_⟩
    · cases acc <;> exact hb
    · cases rest with
      | nil => trivial
      | cons d ds =>
        simp only [List.map_cons, pairsOK, Bool.and_eq_true,
          decide_eq_true_eq] at hp
        simp only [fingerPairs, Bool.and_eq_true, decide_eq_true_eq] at hf
        exact ih (b :: acc) hp.2 hf.2 ⟨hf.1, hp.1.1, hp.1.2.1⟩

/-- 任意の許容された残り音列を探索が列挙することを長さの帰納法で示す。 -/
theorem search_complete (key : Key) (c : Config) (p acc : List FingeredNote)
    (hs : ∀ f ∈ p, f ∈ states key c) (hp : LocalPath key acc p) :
    acc.reverse ++ p ∈ search key c p.length acc := by
  induction p generalizing acc with
  | nil => simp [search]
  | cons b rest ih =>
    have hb : b ∈ states key c := hs b (by simp)
    have ht : ∀ f ∈ rest, f ∈ states key c :=
      fun f hf => hs f (List.mem_cons_of_mem b hf)
    -- 非空列の LocalPath は連言。右側を帰納法に、左側を分岐の証明に使う。
    have hrec := ih (b :: acc) ht (And.right hp)
    simp only [List.reverse_cons, List.append_assoc, List.singleton_append] at hrec
    simp only [List.length_cons, search]
    apply List.mem_flatMap.mpr
    refine ⟨b, hb, ?_⟩
    -- 探索の分岐条件は LocalPath の先頭の条件そのもの。
    rw [ite_eq_left]
    · exact hrec
    · cases acc with
      | nil =>
        exact decide_eq_true (show relativePitch key b.note % 12 = 0 from And.left hp)
      | cons a _ =>
        exact decide_eq_true (show NaturalTransition a b ∧
          AdjacentScaleNotes key a.note b.note ∧ SmallFretStep a.note b.note from And.left hp)

/-- 仕様を満たす指定長のフレーズは必ず生成される。 -/
theorem generate_complete (key : Key) (c : Config) (length : Nat) (p : List FingeredNote)
    (hv : ValidFingered key c p) (hl : p.length = length) :
    p ∈ generate key c length := by
  have hm := hv.1
  have hf := hv.2
  unfold ValidPhraseFor checkPhrase at hm
  unfold NaturalFingering at hf
  simp only [Bool.and_eq_true] at hm hf
  have hc := hm.1.1
  have hd := hm.1.2
  unfold coverage at hc
  unfold directionalOK at hd
  simp only [Bool.and_eq_true] at hc hd
  have hs : ∀ f ∈ p, f ∈ states key c := by
    intro f h
    apply states_complete key c f
    · exact of_decide_eq_true (List.all_eq_true.mp hc.1.1.1.2
        f.note (List.mem_map.mpr ⟨f, h, rfl⟩))
    · exact of_decide_eq_true (List.all_eq_true.mp hf.1 f h)
  have hp : LocalPath key [] p := by
    apply local_tail key [] p hd.1.1.2 hf.2
    cases p with
    | nil => trivial
    | cons a rest =>
      exact of_decide_eq_true hd.1.1.1
  have h := search_complete key c p [] hs hp
  unfold generate
  apply List.mem_filter.mpr
  refine ⟨?_, decide_eq_true hv⟩
  simpa [hl] using h

/-- 仕様全体に対する最適性。列挙候補に限定しない。 -/
theorem generateOptimal_globally_minimal (key : Key) (cost : Cost)
    (c : Config) (length : Nat) (p q : List FingeredNote)
    (h : generateOptimal key cost c length = some p)
    (hv : ValidFingered key c q) (hl : q.length = length) :
    cost p ≤ cost q :=
  generateOptimal_minimal key cost c length p q h (generate_complete key c length q hv hl)

-- 評価モデルの具体例に対する回帰検査。公開JSONの契約ではない。
private def regressionNote (s : GuitarString) (f : Nat) (finger : Finger)
    (pos : Nat) : FingeredNote := ⟨⟨s, f⟩, finger, ⟨pos⟩⟩

example : shiftCost [regressionNote .s2 13 .pinky 11,
    regressionNote .s2 10 .index 10] = 0 := by decide

example : shiftCost [regressionNote .s2 13 .pinky 10,
    regressionNote .s3 11 .index 11] = 0 := by decide

example : shiftCost [regressionNote .s2 9 .index 9,
    regressionNote .s2 11 .index 11, regressionNote .s2 13 .pinky 11,
    regressionNote .s2 10 .index 10, regressionNote .s2 8 .index 8] = 4 := by decide

example : shiftCost [regressionNote .s2 9 .index 9,
    regressionNote .s2 11 .index 11, regressionNote .s2 13 .pinky 11,
    regressionNote .s3 10 .index 10, regressionNote .s3 8 .index 8] = 2 := by decide

example : repetitionCost [regressionNote .s2 9 .index 9,
    regressionNote .s2 11 .index 11, regressionNote .s2 9 .index 9] = 3 := by decide

-- 開放弦を挟む移動と、弦を替えた場合の区間の区切り。
private def openFirst := regressionNote .s1 0 .openString 1
private def indexAt (pos : Nat) := regressionNote .s1 pos .index pos

example : shiftCost [openFirst, openFirst] = 0 := by decide
example : shiftCost [openFirst, indexAt 3, openFirst, indexAt 3, openFirst] = 0 := by decide
example : shiftCost [indexAt 3, openFirst, openFirst, indexAt 5] = 1 := by decide
example : shiftCost [indexAt 5, indexAt 3, openFirst, indexAt 2] = 4 := by decide
example : shiftCost [indexAt 5, indexAt 3, regressionNote .s2 0 .openString 1,
    indexAt 2, indexAt 4] = 3 := by decide
example : shiftCost [regressionNote .s1 3 .pinky 1, openFirst, indexAt 3] = 1 := by decide
example : repetitionCost [openFirst, indexAt 3, openFirst] = 3 := by decide
example : ¬ FitsHand (regressionNote .s1 0 .openString 2) := by decide

end LeanGuitar.Optimization
