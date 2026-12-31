import Init

namespace Evidence

inductive Event where
  | skip
  | unreadable
  | valid (id : Nat)

inductive State where
  | openField (first : Option Nat) (bad : Bool)
  | conflict
  deriving DecidableEq

def step : State → Event → State
  | .conflict, _ => .conflict
  | s, .skip => s
  | .openField first _, .unreadable => .openField first true
  | .openField none bad, .valid a => .openField (some a) bad
  | .openField (some a) bad, .valid b =>
    if a = b then .openField (some a) bad else .conflict

def run (s : State) (xs : List Event) := xs.foldl step s

theorem persistent (xs : List Event) : run .conflict xs = .conflict := by
  induction xs with
  | nil => rfl
  | cons e es ih => exact ih

def seen (a : Nat) : State → Prop
  | .conflict => True
  | .openField first _ => first = some a

theorem observe (s : State) (a : Nat) : seen a (step s (.valid a)) := by
  cases s with
  | conflict => exact True.intro
  | openField first bad =>
    cases first with
    | none => rfl
    | some b =>
      by_cases h : b = a
      · rw [step, ite_eq_left h]
        exact congrArg some h
      · rw [step, ite_eq_right h]
        exact True.intro

theorem retain (s : State) (a : Nat) (xs : List Event) (h : seen a s) :
    seen a (run s xs) := by
  induction xs generalizing s with
  | nil => exact h
  | cons e es ih =>
    apply ih (step s e)
    cases s with
    | conflict => exact True.intro
    | openField first bad =>
      change first = some a at h
      subst first
      cases e with
      | skip | unreadable => rfl
      | valid b =>
        by_cases eq : a = b
        · rw [step, ite_eq_left eq]
          rfl
        · rw [step, ite_eq_right eq]
          exact True.intro

theorem distinct (s : State) (a b : Nat) (ne : a ≠ b) (h : seen a s) :
    step s (.valid b) = .conflict := by
  cases s with
  | conflict => rfl
  | openField first bad =>
    change first = some a at h
    subst first
    rw [step, ite_eq_right ne]

theorem twoValues (s : State) (pre middle post : List Event) (a b : Nat) (ne : a ≠ b) :
    run s (pre ++ [.valid a] ++ middle ++ [.valid b] ++ post) = .conflict := by
  have h := retain _ a middle (observe (run s pre) a)
  have forced := distinct _ a b ne h
  unfold run at *
  rw [List.foldl_append, List.foldl_append, List.foldl_append, List.foldl_append]
  exact Eq.trans (congrArg (fun t => List.foldl step t post) forced) (persistent post)

-- A nonempty slice of a scalar list has a strictly increasing in-page range.
theorem bounds (pre value post : List Char) (h : value ≠ []) :
    pre.length < pre.length + value.length ∧
    pre.length + value.length ≤ (pre ++ value ++ post).length := by
  rw [List.length_append, List.length_append]
  constructor
  · cases value with
    | nil => exact False.elim (h rfl)
    | cons x xs => exact Nat.lt_add_of_pos_right (Nat.succ_pos xs.length)
  · exact Nat.le_add_right _ _

#print axioms persistent
#print axioms twoValues
#print axioms bounds

end Evidence
