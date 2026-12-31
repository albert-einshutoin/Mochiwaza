import Conflict
import Std

namespace Evidence

def code : Event → Nat
  | .skip => 0
  | .unreadable => 1
  | .valid id => id + 2

def pack : State → Nat
  | .conflict => 2
  | .openField none bad => bad.toNat
  | .openField (some a) bad => 2 * (a + 2) + bad.toNat

def combine (s e : Nat) : Nat :=
  if s = 2 ∨ e = 0 then s
  else if e = 1 then s ||| 1
  else if s < 2 then e * 2 + s
  else if s / 2 = e then s else 2

private theorem lowBit (a : Nat) (b : Bool) :
    (2 * a + b.toNat) ||| 1 = 2 * a + 1 := by
  have h : 2 * a + 1 = (2 * a ||| 1) :=
    Nat.two_pow_add_eq_or_of_lt (i := 1) (b := 1) (by decide) a
  cases b with
  | false => exact h.symm
  | true =>
    change (2 * a + 1 ||| 1) = 2 * a + 1
    rw [h, Nat.or_assoc, Nat.or_self]

theorem refineStep (s : State) (e : Event) :
    combine (pack s) (code e) = pack (step s e) := by
  cases s with
  | conflict => rfl
  | openField first bad =>
    cases first with
    | none =>
      cases bad <;> cases e <;> simp [combine, pack, code, step] <;> omega
    | some a =>
      have big : 2 * (a + 2) + bad.toNat > 2 := by omega
      cases e with
      | skip => simp [combine, code, step]
      | unreadable =>
        simp [combine, code, step, pack, Nat.ne_of_gt big, lowBit]
      | valid b =>
        have div : (2 * (a + 2) + bad.toNat) / 2 = a + 2 := by
          cases bad <;> simp <;> omega
        rw [step, pack, code, combine, ite_eq_right (by omega),
            ite_eq_right (by omega), ite_eq_right (by omega), div]
        by_cases h : a = b <;> simp [h, pack]

theorem refineRun (s : State) (xs : List Event) :
    (xs.map code).foldl combine (pack s) = pack (run s xs) := by
  induction xs generalizing s with
  | nil => rfl
  | cons e es ih =>
    rw [List.map_cons, List.foldl_cons, refineStep]
    exact ih (step s e)

theorem packedConflict (s : State) (pre middle post : List Event) (a b : Nat) (ne : a ≠ b) :
    ((pre ++ [Event.valid a] ++ middle ++ [Event.valid b] ++ post).map code).foldl combine (pack s) = 2 := by
  rw [refineRun, twoValues s pre middle post a b ne]
  rfl

#print axioms refineStep
#print axioms refineRun
#print axioms packedConflict

end Evidence
