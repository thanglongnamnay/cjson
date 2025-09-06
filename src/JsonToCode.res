open JsonParser
open Belt

type rec schema =
  | Unknown
  | Bool
  | Int64
  | Double
  | String
  | Option(schema)
  | Array(schema)
  | Map(schema)
  | Object(Map.String.t<schema>)

let rec similar = (a, b) =>
  switch (a, b) {
  | (Unknown, Unknown) => 1.0
  | (Bool, Bool) => 1.0
  | (Int64, Int64) => 1.0
  | (Double, Double) => 1.0
  | (String, String) => 1.0
  | (Option(a), Option(b)) => similar(a, b)
  | (Array(a), Array(b)) => similar(a, b)
  | (Map(a), Map(b)) => similar(a, b)
  | (Object(a), Object(b)) => {
      let sim = Belt.Map.String.mergeU(a, b, (key, schema1, schema2) =>
        Some(switch (schema1, schema2) {
          | (Some(schema1), Some(schema2)) => similar(schema1, schema2)
          | _ => 0.0
        })
      )
      let sum = sim->Map.String.reduceU(0.0, (acc, _, v) => acc +. v)
      sum /. sim->Map.String.size->Belt.Int.toFloat
    }
  | _ => 0.0
  }

let rec stringify = schema =>
  switch schema {
  | Unknown => "unknown"
  | Bool => "bool"
  | Int64 => "Int64"
  | Double => "double"
  | String => "string"
  | Option(schema) => `Option(${stringify(schema)})`
  | Array(schema) => `Array(${stringify(schema)})`
  | Map(schema) => `Map(${stringify(schema)})`
  | Object(schemas) => {
      let props =
        schemas
        ->Map.String.toArray
        ->Array.map(((key, schema)) => `${key}: ${stringify(schema)}, `)
        ->Js.Array2.joinWith("\n")
      `Object(${props})`
    }
  }

@module external validVarName: string => bool = "is-var-name"

let rec join = (a, b) => {
  switch (a, b) {
  | (Unknown, Unknown) => Unknown
  | (Option(a), Option(b)) => Option(join(a, b))
  | (Unknown, Option(b)) => Option(b)
  | (Option(a), Unknown) => Option(a)
  | (Unknown, b) => Option(b)
  | (a, Unknown) => Option(a)
  | (a, Option(Unknown)) => Option(a)
  | (a, Option(b)) => Option(join(a, b))
  | (Option(Unknown), b) => Option(b)
  | (Option(a), b) => Option(join(a, b))
  | (Array(a), Array(b)) => Array(join(a, b))
  | (Array(_), _) => Unknown
  | (_, Array(_)) => Unknown
  | (Map(a), Map(b)) => Map(join(a, b))
  | (Map(_), _) => Unknown
  | (_, Map(_)) => Unknown
  | (Object(a), Object(b)) =>
    Map.String.merge(a, b, (_, a, b) => {
      switch (a, b) {
      | (Some(a), Some(b)) => Some(join(a, b))
      | (Some(Option(a)), None) => Some(Option(a))
      | (Some(a), None) => Some(Option(a))
      | (None, Some(Option(b))) => Some(Option(b))
      | (None, Some(b)) => Some(Option(b))
      | (None, None) => assert(false)
      }
    })->Object
  | (Bool, Bool) => Bool
  | (Bool, _) => Unknown
  | (_, Bool) => Unknown
  | (Int64, Double) => Double
  | (Double, Int64) => Double
  | (Int64, Int64) => Int64
  | (Int64, _) => Unknown
  | (_, Int64) => Unknown
  | (Double, Double) => Double
  | (Double, _) => Unknown
  | (_, Double) => Unknown
  | (String, String) => String
  | (String, _) => Unknown
  | (_, String) => Unknown
  }
}

let rec toSchema = (json, ~similarity:float = 0.9) => {
  switch json {
  | JBool(_) => Bool
  | JNumber(value) => value->Int64.of_float->Int64.to_float == value ? Int64 : Double
  | JString(_) => String
  | JOption(v) => Option(v->Option.map(toSchema(_, ~similarity))->Option.getWithDefault(Unknown))
  | JArray([]) => Array(Unknown)
  | JArray(v) =>
    v->Array.reduce(v->Array.getExn(0)->toSchema(_, ~similarity), (a, v) => join(a, v->toSchema(_, ~similarity)))->Array
  | JObject(v) => {
      let schemas = v->Map.String.map(toSchema(_, ~similarity))
      let first = schemas->Map.String.findFirstBy((_, _) => true)
      if first->Option.isNone {
        Object([]->Map.String.fromArray)
      } else {
        let (firstKey, firstSchema) = first->Option.getExn
        if !(v->Map.String.every((key, _) => validVarName(key))) {
          // invalid key name, fallback to map
          schemas
          ->Map.String.reduce(firstSchema, (a, key, v) => key == firstKey ? a : join(a, v))
          ->Map
        } else {
          switch firstSchema {
          | Unknown
          | Bool
          | Int64
          | Double
          | String =>
            Object(schemas) // primitive dont usually make a map
          | _ =>
            if (
              schemas->Map.String.size > 1 &&
                schemas->Map.String.reduceU(0.0, (acc, _, schema) => acc +. similar(schema, firstSchema)) /. schemas->Map.String.size->Belt.Int.toFloat >= similarity
            ) {
              // all object same type
              Map(schemas->Map.String.reduceU(firstSchema, (acc, _, schema) => join(acc, schema)))
            } else {
              Object(schemas)
            }
          }
        }
      }
    }
  }
}
let run = json => StringParser.run(Lazy.force(expr), json)->StringParser.get_exn->toSchema
