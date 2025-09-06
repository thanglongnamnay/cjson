type cppType = {
  typedef: string,
  expr: string,
}
let makeCppType = (typedef, expr) => {typedef: typedef, expr: expr}
let makeTemplatedType = (t, template) => {
  makeCppType(t.typedef, `${template}<${t.expr}>`)
}
let reserverWords = [
  "asm",
  "double",
  "new",
  "switch",
  "auto",
  "else",
  "operator",
  "template",
  "break",
  "enum",
  "private",
  "this",
  "case",
  "extern",
  "protected",
  "throw",
  "catch",
  "float",
  "public",
  "try",
  "char",
  "for",
  "register",
  "typedef",
  "class",
  "friend",
  "return",
  "union",
  "const",
  "goto",
  "short",
  "unsigned",
  "continue",
  "if",
  "signed",
  "virtual",
  "default",
  "inline",
  "sizeof",
  "void",
  "delete",
  "int",
  "static",
  "volatile",
  "do",
  "long",
  "struct",
  "while",
]
let safe = name => reserverWords->Belt.Array.some(word => word == name) ? name ++ "_" : name

let rec genCpp = (name, schema) => {
  open JsonToCode
  switch schema {
  | Unknown => makeCppType("", "unknown")
  | Bool => makeCppType("", "bool")
  | Int64 => makeCppType("", "long long")
  | Double => makeCppType("", "double")
  | String => makeCppType("", "std::string")
  | Option(schema) => makeTemplatedType(genCpp(`${name}_element`, schema), "maybe")
  | Array(Unknown) => makeCppType("", "vector<unknown>")
  | Array(schema) => makeTemplatedType(genCpp(`${name}_element`, schema), "vector")
  | Map(schema) => makeTemplatedType(genCpp(`${name}_element`, schema), "map")
  | Object(entries) => {
      let types =
        entries->Belt.Map.String.toArray->Belt.Array.map(((key, value)) => genCpp(key, value))
      let typedefs =
        types
        ->Belt.Array.map(t => t.typedef)
        ->Belt.Array.keep(t => t != "")
        ->Belt.Array.map(str => str ++ ";\n")
        ->Js.Array2.joinWith("")
      let elements =
        entries
        ->Belt.Map.String.toArray
        ->Belt.Array.map(((name, value)) => (name, value, genCpp(name, value)))
      let tie = prefix =>
        elements
        ->Belt.Array.map(((name, _, _)) => `${prefix}.${safe(name)}`)
        ->Js.Array2.joinWith(", ")
      let tieLhs = tie("lhs")
      let tieRhs = tie("rhs")
      let declarations =
        elements
        ->Belt.Array.map(((name, _, t)) => `const ${t.expr} ${safe(name)}` ++ ";\n")
        ->Js.Array2.joinWith("")
      let assignments =
        elements
        ->Belt.Array.map(((name, value, _)) => {
          let name' = safe(name)
          switch value {
          | Unknown => `${name'}()`
          | Bool => `${name'}(v["${name}"].GetBool())`
          | Int64 => `${name'}(v["${name}"].GetInt64())`
          | Double => `${name'}(v["${name}"].GetDouble())`
          | String => `${name'}(v["${name}"].GetString())`
          | Option(_) => `${name'}(v, "${name}")`
          | Array(Unknown) => `${name'}(vector<unknown>())`
          | Array(_) => `${name'}(v["${name}"])`
          | Map(_) => `${name'}(v["${name}"])`
          | Object(_) => `${name'}(v["${name}"])`
          }
        })
        ->Js.Array2.joinWith(",\n")
      let name' = safe(name) ++ "_t"
      makeCppType(
        elements->Belt.Array.length > 0
          ? `struct ${name'} {
          ${typedefs}
          ${declarations}
          explicit ${name'}(const rapidjson::Value& v) :
          ${assignments} {}

          ${name'}(const ${name'}& other) = default;
          ${name'}(${name'}&& other) noexcept = default;

          ${name'}& operator=(${name'} other) {
              using std::swap;
              swap(*this, other);
              return *this;
          }

          friend bool operator==(const ${name'}& lhs, const ${name'}& rhs) {
              return std::tie(${tieLhs}) == std::tie(${tieRhs});
          }

          friend bool operator!=(const ${name'}& lhs, const ${name'}& rhs) {
              return !(lhs == rhs);
          }
          };`
          : `struct ${name'} {
            explicit ${name'}(const rapidjson::Value& v) {}
          }`,
        name',
      )
    }
  }
}

let run = (name, json) => {
  let schema = JsonToCode.run(json)
  let cpp = schema->genCpp(name, _)

  `
#ifndef ${name->Js.String2.toUpperCase}_GENERATED_H
#define ${name->Js.String2.toUpperCase}_GENERATED_H

#include "cjson/cjson.h"
namespace cjson {
${cpp.typedef}
using ${name} = ${cpp.expr};
}

#endif
`
}
