import LeanGuitar.GuitarPhrases

/-!
# ギターフレーズのスコアリングと最適化

GuitarPhrases の制約充足モデルを変更せずに再利用する。
1. `fingeringCost` は同一弦の連続区間ごとの移動回数の二乗を足す。
2. `generateOptimal` は GuitarPhrases の生成候補から最小コストのものを選ぶ。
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

/-- n は現在の同一弦区間での移動回数。
    弦が変わればリセットし、その遷移自体の位置移動は基本コスト1。
    開放弦を挟んでも同じ弦なら区間は継続する。 -/
def costFrom (a : FingeredNote) (n : Nat) : List FingeredNote → Nat
  | [] => 0
  | b :: rest =>
    if a.note.guitarString = b.note.guitarString then
      if a.hand = b.hand then costFrom b n rest
      else shiftIncrement n + costFrom b (n+1) rest
    else
      (if a.hand = b.hand then 0 else 1) + costFrom b 0 rest

/-- 評価関数。低いほど望ましい。 -/
def fingeringCost : List FingeredNote → Nat
  | [] => 0
  | a :: rest => costFrom a 0 rest

/-- 同じ移動回数なら、区間を分けた方がコストは増えない。 -/
theorem split_cost (a b : Nat) :
    a*a + b*b ≤ (a+b)*(a+b) := by
  simp [Nat.add_mul, Nat.mul_add]
  omega

/-- 候補リストから最小コストの要素を選ぶ。同点なら先頭側を優先する。 -/
def cheapest : List (List FingeredNote) → Option (List FingeredNote)
  | [] => none
  | p :: rest =>
    match cheapest rest with
    | none => some p
    | some q => if fingeringCost p ≤ fingeringCost q then some p else some q

theorem cheapest_mem (ps : List (List FingeredNote)) (p : List FingeredNote)
    (h : cheapest ps = some p) : p ∈ ps := by
  induction ps with
  | nil => simp [cheapest] at h
  | cons a rest ih =>
    cases e : cheapest rest with
    | none =>
      simp [cheapest, e] at h
      subst p
      simp
    | some q =>
      by_cases hc : fingeringCost a ≤ fingeringCost q
      · simp [cheapest, e, hc] at h
        subst p
        simp
      · simp [cheapest, e, hc] at h
        subst p
        exact List.mem_cons_of_mem a (ih e)

theorem cheapest_minimal (ps : List (List FingeredNote)) (p : List FingeredNote)
    (h : cheapest ps = some p) (q : List FingeredNote) (hq : q ∈ ps) :
    fingeringCost p ≤ fingeringCost q := by
  induction ps generalizing p with
  | nil => simp at hq
  | cons a rest ih =>
    cases e : cheapest rest with
    | none =>
      have empty : rest = [] := by
        cases rest with
        | nil => rfl
        | cons b bs =>
          cases eb : cheapest bs with
          | none => simp [cheapest, eb] at e
          | some z =>
            by_cases hz : fingeringCost b ≤ fingeringCost z <;>
              simp [cheapest, eb, hz] at e
      subst rest
      simp [cheapest] at h
      simp at hq
      subst p
      subst q
      exact Nat.le_refl _
    | some b =>
      by_cases hc : fingeringCost a ≤ fingeringCost b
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
def generateOptimal (c : Config) (length : Nat) : Option (List FingeredNote) :=
  cheapest (generate c length)

theorem generateOptimal_sound (c : Config) (length : Nat) (p : List FingeredNote)
    (h : generateOptimal c length = some p) : ValidFingered c p :=
  generate_sound c p length (cheapest_mem (generate c length) p h)

theorem generateOptimal_minimal (c : Config) (length : Nat) (p q : List FingeredNote)
    (h : generateOptimal c length = some p) (hq : q ∈ generate c length) :
    fingeringCost p ≤ fingeringCost q :=
  cheapest_minimal (generate c length) p h q hq

-- 次の問い：全列挙を避ける枝刈りをしても最適解を失わないことをどう示すか。

/-! ## 完全性
現在の20割り当てでは開放弦が存在しない。この事実を使って
有限な states が仕様上の全状態を含むことを示す。
-/
theorem allowed_nonzero (c : Config) :
    (allowed c).all (fun n => decide (n.fret ≠ 0)) = true := by
  cases c <;> decide

theorem states_complete (c : Config) (f : FingeredNote)
    (hn : f.note ∈ allowed c) (hf : FitsHand f) : f ∈ states c := by
  have hnz : f.note.fret ≠ 0 :=
    of_decide_eq_true (List.all_eq_true.mp (allowed_nonzero c) f.note hn)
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
    exact False.elim (hnz hf.2)

/-- 探索の局所条件を残りの音列に対して再帰的に表す。 -/
def LocalPath (acc : List FingeredNote) : List FingeredNote → Prop
  | [] => True
  | b :: rest =>
    (match acc with
     | [] => pitch b.note % 12 = 10
     | a :: _ => NaturalTransition a b ∧
         AdjacentScaleNotes a.note b.note ∧ SmallFretStep a.note b.note) ∧
    LocalPath (b :: acc) rest

theorem local_tail (acc : List FingeredNote) (p : List FingeredNote)
    (hp : pairsOK (p.map FingeredNote.note) = true)
    (hf : fingerPairs p = true)
    (hb : match acc, p with
      | _, [] => True
      | [], b :: _ => pitch b.note % 12 = 10
      | a :: _, b :: _ => NaturalTransition a b ∧
          AdjacentScaleNotes a.note b.note ∧ SmallFretStep a.note b.note) :
    LocalPath acc p := by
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
theorem search_complete (c : Config) (p acc : List FingeredNote)
    (hs : ∀ f ∈ p, f ∈ states c) (hp : LocalPath acc p) :
    acc.reverse ++ p ∈ search c p.length acc := by
  induction p generalizing acc with
  | nil => simp [search]
  | cons b rest ih =>
    have hb : b ∈ states c := hs b (by simp)
    have ht : ∀ f ∈ rest, f ∈ states c :=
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
        exact decide_eq_true (show pitch b.note % 12 = 10 from And.left hp)
      | cons a _ =>
        exact decide_eq_true (show NaturalTransition a b ∧
          AdjacentScaleNotes a.note b.note ∧ SmallFretStep a.note b.note from And.left hp)

/-- 仕様を満たす指定長のフレーズは必ず生成される。 -/
theorem generate_complete (c : Config) (length : Nat) (p : List FingeredNote)
    (hv : ValidFingered c p) (hl : p.length = length) :
    p ∈ generate c length := by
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
  have hs : ∀ f ∈ p, f ∈ states c := by
    intro f h
    apply states_complete c f
    · exact of_decide_eq_true (List.all_eq_true.mp hc.1.1.1.2
        f.note (List.mem_map.mpr ⟨f, h, rfl⟩))
    · exact of_decide_eq_true (List.all_eq_true.mp hf.1 f h)
  have hp : LocalPath [] p := by
    apply local_tail [] p hd.1.1.2 hf.2
    cases p with
    | nil => trivial
    | cons a rest =>
      exact of_decide_eq_true hd.1.1.1
  have h := search_complete c p [] hs hp
  unfold generate
  apply List.mem_filter.mpr
  refine ⟨?_, decide_eq_true hv⟩
  simpa [hl] using h

/-- 仕様全体に対する最適性。列挙候補に限定しない。 -/
theorem generateOptimal_globally_minimal
    (c : Config) (length : Nat) (p q : List FingeredNote)
    (h : generateOptimal c length = some p)
    (hv : ValidFingered c q) (hl : q.length = length) :
    fingeringCost p ≤ fingeringCost q :=
  generateOptimal_minimal c length p q h (generate_complete c length q hv hl)

end LeanGuitar.Optimization
