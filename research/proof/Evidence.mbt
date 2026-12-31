// The JS driver reserves [4096, 266240) below the Wasm heap for uint16 input.
extern "wasm" fn word(i : Int32) -> Int32 =
  #| (func (param i32) (result i32) (i32.load16_u offset=4096 (i32.shl (local.get 0) (i32.const 1))))

// Twice the scalar count plus a pending high surrogate. 131075 means invalid.
pub fn advance(state : Int32, unit : Int32) -> Int32 {
  if state >= 131072 {
    return 131075
  }
  if state % 2 == 1 {
    return if unit >= 56320 && unit < 57344 { state + 1 } else { 131075 }
  }
  if unit >= 55296 && unit < 57344 {
    return if unit < 56320 { state + 1 } else { 131075 }
  }
  state + 2
}

// 0 absent, 1 unreadable, other codes are exact-value IDs. State 2 is conflict.
pub fn combine(state : Int32, event : Int32) -> Int32 {
  if state == 2 || event == 0 {
    state
  } else if event == 1 {
    state | 1
  } else if state < 2 {
    event * 2 + state
  } else if state / 2 == event {
    state
  } else {
    2
  }
}

pub fn positions(n : Int32) -> Int32 {
  if n < 0 || n > 131072 {
    return 131075
  }
  let mut state = 0
  for i in 0..<n {
    state = advance(state, word(i))
  }
  if state % 2 == 1 { 131075 } else { state }
}

pub fn decisions(n : Int32) -> Int32 {
  if n < 0 || n > 131072 {
    return 131075
  }
  let mut state = 0
  for i in 0..<n {
    state = combine(state, word(i))
  }
  state
}
