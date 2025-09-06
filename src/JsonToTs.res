
let rec genTs = schema => {
  open! JsonToCode
  switch schema {
  | Unknown => "unknown"
  | Bool => "boolean"
  | Int64 => "number"
  | Double => "number"
  | String => "string"
  | Option(schema) => genTs(schema) ++ "|undefined"
  | Array(schema) => "Array<" ++ genTs(schema) ++ ">"
  | Map(schema) => "Record<string, " ++ genTs(schema) ++ ">"
  | Object(map) =>
    "{" ++ map
    ->Belt.Map.String.toArray
    ->Belt.Array.map(((key, schema)) => {
      `${key}: ${genTs(schema)}`
    })
    ->Js.Array2.joinWith(",\n") ++ "}"
  }
}

let run = (name, json) => {
  let schema = JsonToCode.run(json)
  let ts = schema->genTs
  `
type ${name} = ${ts}
`
}
