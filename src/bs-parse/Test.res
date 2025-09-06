let test = (fn: int => int, v) => {
  Js.log("do not optimize")
  fn(v)
}

let add = (a, b, c) => a + b + c

