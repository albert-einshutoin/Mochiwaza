import Conflict

namespace Evidence

-- Only an exact repeat of the accepted value can take the short path.
-- The bad flag may already be true, and the suffix can still force conflict.
theorem repeatValid (a : Nat) (bad : Bool) (suffix : List Event) :
    run (.openField (some a) bad) (.valid a :: suffix) =
    run (.openField (some a) bad) suffix := by
  unfold run
  rw [List.foldl_cons, step, ite_eq_left rfl]

#print axioms repeatValid

end Evidence
