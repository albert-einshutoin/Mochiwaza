// Each element records the scalar state AFTER the unit and the delimiter at the unit.
extern "wasm" fn record(i : Int32, mark : Int32) -> Unit =
  #| (func (param i32 i32) (i32.store offset=266240 (i32.shl (local.get 0) (i32.const 2)) (local.get 1)))

pub fn page(n : Int32) -> Int32 {
  if n < 0 || n > 131072 {
    return 131075
  }
  let mut state = 0
  for i in 0..<n {
    let u = word(i)
    state = advance(state, u)
    let flag = if (u >= 10 && u <= 13) || u == 133 || u == 8232 || u == 8233 {
      262144
    } else if u == 58 || u == 65306 {
      524288
    } else {
      0
    }
    record(i, state + flag)
  }
  if state % 2 == 1 { 131075 } else { state }
}
