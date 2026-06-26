# jcue

`cue` implemented in pure `jq`.

## Why?

CUE is a genuinely useful tool for data validation and configuration -- but pulling in a Go binary just to validate some JSON is overkill when `jq` is already everywhere.

## "jcue"?

`j` for `jq`, `cue` for [CUE](https://cuelang.org/).

## Usage

Add `jcue.jq` somewhere on your `jq` library path and `include "jcue"` in any filter.  `validate($schema)` returns its input unchanged on success and throws an error on failure:

```console
$ echo '{"name": "Alice", "age": 30}' | jq -L /path/to/jcue 'include "jcue"; validate({"name": {"$cue": "string"}, "age": {"$cue": "int"}})'
{
  "name": "Alice",
  "age": 30
}
$ echo '{"name": "Alice", "age": "thirty"}' | jq -L /path/to/jcue 'include "jcue"; try validate({"name": {"$cue": "string"}, "age": {"$cue": "int"}}) catch .'
"expected int, got string"
```

## Schema format

Schemas are plain JSON.  Abstract types use `{"$cue": "kind"}` as a type marker; plain objects, arrays, and scalars are structural constraints (`"$cue"` is a reserved key and cannot appear as a struct field name).

| schema | accepts |
| --- | --- |
| `{"$cue": "top"}` | any value |
| `{"$cue": "bottom"}` | nothing (always fails) |
| `{"$cue": "null"}` | `null` |
| `{"$cue": "bool"}` | any boolean |
| `{"$cue": "string"}` | any string |
| `{"$cue": "bytes"}` | bytes (string in JSON) |
| `{"$cue": "number"}` | any number |
| `{"$cue": "float"}` | any number (float bias) |
| `{"$cue": "int"}` | any integer |
| `{"$cue": ">=", "v": N}` | number ≥ N |
| `{"$cue": "<=", "v": N}` | number ≤ N |
| `{"$cue": ">", "v": N}` | number > N |
| `{"$cue": "<", "v": N}` | number < N |
| `{"$cue": "!=", "v": X}` | anything not equal to X |
| `{"$cue": "=~", "v": "pat"}` | string matching regex |
| `{"$cue": "!~", "v": "pat"}` | string not matching regex |
| `{"$cue": "&", "of": [...]}` | value matching all schemas (conjunction) |
| `{"$cue": "\|", "of": [...]}` | value matching any schema (disjunction) |
| `{"$cue": "list", "elem": schema}` | variable-length list |
| `{"$cue": "close", "v": {...}}` | closed struct (no extra fields) |
| plain object (no `"$cue"`) | open struct; field names suffixed `?` are optional |
| plain array | fixed-length list (element schemas by position) |
| plain scalar | exact value match |
