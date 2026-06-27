# https://cuelang.org/
#
# schema format:
#   {"$cue": "top"}                   -- any value (always passes)
#   {"$cue": "bottom"}                -- no value (always fails)
#   {"$cue": "null"}                  -- null type
#   {"$cue": "bool"}                  -- any boolean
#   {"$cue": "string"}                -- any string
#   {"$cue": "bytes"}                 -- bytes (represented as string in JSON)
#   {"$cue": "number"}                -- any number
#   {"$cue": "float"}                 -- any number (float bias)
#   {"$cue": "int"}                   -- any integer
#   {"$cue": ">=", "v": N}            -- number >= N
#   {"$cue": "<=", "v": N}            -- number <= N
#   {"$cue": ">", "v": N}             -- number > N
#   {"$cue": "<", "v": N}             -- number < N
#   {"$cue": "!=", "v": X}            -- not equal to X
#   {"$cue": "=~", "v": "pat"}        -- string matches regex
#   {"$cue": "!~", "v": "pat"}        -- string does not match regex
#   {"$cue": "&", "of": [...]}        -- conjunction (all must match)
#   {"$cue": "|", "of": [...]}        -- disjunction (one must match)
#   {"$cue": "list", "elem": schema}  -- variable-length list
#   {"$cue": "close", "v": {...}}     -- closed struct (no extra fields)
#   plain object (no "$cue")          -- open struct; "key?" = optional field
#   plain array                       -- fixed-length list (position-wise schemas)
#   plain scalar                      -- exact value match
#
# note: "$cue" is a reserved key in schema objects
def validate($schema):
	. as $input
	| if ($schema | type) == "object" and ($schema | has("$cue")) then
		$schema["$cue"] as $kind
		| if $kind == "top" then
			.
		elif $kind == "bottom" then
			error("bottom: always fails")
		elif $kind == "null" then
			if . == null then
				.
			else
				error("expected null, got \(type)")
			end
		elif $kind == "bool" then
			if type == "boolean" then
				.
			else
				error("expected bool, got \(type)")
			end
		elif $kind == "string" then
			if type == "string" then
				.
			else
				error("expected string, got \(type)")
			end
		elif $kind == "bytes" then
			if type == "string" then
				.
			else
				error("expected bytes (string), got \(type)")
			end
		elif $kind == "number" then
			if type == "number" then
				.
			else
				error("expected number, got \(type)")
			end
		elif $kind == "float" then
			if type == "number" then
				.
			else
				error("expected float, got \(type)")
			end
		elif $kind == "int" then
			if type == "number" and (. == floor) then
				.
			else
				error("expected int, got \(if type == "number" then "float" else type end)")
			end
		elif $kind == ">=" then
			if type == "number" and . >= $schema.v then
				.
			else
				error("constraint (>= \($schema.v)) failed: \(tojson)")
			end
		elif $kind == "<=" then
			if type == "number" and . <= $schema.v then
				.
			else
				error("constraint (<= \($schema.v)) failed: \(tojson)")
			end
		elif $kind == ">" then
			if type == "number" and . > $schema.v then
				.
			else
				error("constraint (> \($schema.v)) failed: \(tojson)")
			end
		elif $kind == "<" then
			if type == "number" and . < $schema.v then
				.
			else
				error("constraint (< \($schema.v)) failed: \(tojson)")
			end
		elif $kind == "!=" then
			if . != $schema.v then
				.
			else
				error("constraint (!= \($schema.v | tojson)) failed: \(tojson)")
			end
		elif $kind == "=~" then
			if type == "string" and test($schema.v) then
				.
			else
				error("constraint (=~ \($schema.v | tojson)) failed: \(tojson)")
			end
		elif $kind == "!~" then
			if type == "string" and (test($schema.v) | not) then
				.
			else
				error("constraint (!~ \($schema.v | tojson)) failed: \(tojson)")
			end
		elif $kind == "&" then
			reduce $schema.of[] as $s ($input;
				validate($s)
			)
		elif $kind == "|" then (
			[ $schema.of[] as $s | $input | try validate($s) ]
			| if length > 0 then
				.[0]
			else
				error("no disjunct matched: \($input | tojson)")
			end
		) elif $kind == "list" then
			if type != "array" then
				error("expected list, got \(type)")
			else
				reduce range(length) as $i ($input;
					$input[$i] | validate($schema.elem) | $input
				)
			end
		elif $kind == "close" then
			if type != "object" then
				error("expected struct, got \(type)")
			else
				($input | validate($schema.v)) as $validated
				| ($schema.v | keys | map(rtrimstr("?")) | sort) as $allowed
				| ($input | keys | sort) as $actual
				| (($actual - $allowed) | sort) as $extra
				| if ($extra | length) > 0 then
					error("unexpected fields in closed struct: \($extra | tojson)")
				else $validated end
			end
		else
			error("unknown schema kind: \($kind | tojson)")
		end
	elif ($schema | type) == "object" then
		if type != "object" then
			error("expected struct, got \(type)")
		else
			reduce ($schema | to_entries[]) as $field ($input;
				if ($field.key | endswith("?")) then
					($field.key | rtrimstr("?")) as $key
					| if $input | has($key) then (
						$input[$key] | validate($field.value) | $input
					) else $input end
				else
					$field.key as $key
					| if ($input | has($key)) | not then
						error("required field '\($key)' is missing")
					else (
						$input[$key] | validate($field.value) | $input
					) end
				end
			)
		end
	elif ($schema | type) == "array" then
		if type != "array" then
			error("expected array, got \(type)")
		elif length != ($schema | length) then
			error("expected array of length \($schema | length), got \(length)")
		else
			reduce range($schema | length) as $i ($input;
				$input[$i] | validate($schema[$i]) | $input
			)
		end
	else
		if . == $schema then
			.
		else
			error("expected \($schema | tojson), got \(tojson)")
		end
	end
;

def _jcue_ltrimws:
	sub("^([ \t\n\r]|//[^\n]*(\n|$))+"; "")
;

def _jcue_next_tok:
	_jcue_ltrimws
	| if length == 0 then
		{ t: "eof", v: null, rest: "" }
	elif test("^_\\|_") then
		{ t: "ident", v: "_|_", rest: .[3:] }
	elif test("^\\.\\.\\.") then
		{ t: "punc", v: "...", rest: .[3:] }
	elif test("^(>=|<=|!=|=~|!~)") then
		capture("^(?<op>>=|<=|!=|=~|!~)(?<r>[\\s\\S]*)")
		| { t: "op", v: .op, rest: .r }
	elif test("^[><]") then
		{ t: "op", v: .[0:1], rest: .[1:] }
	elif test("^[{}\\[\\](),?&|!:*]") then
		{ t: "punc", v: .[0:1], rest: .[1:] }
	elif test("^-?[0-9]") then
		capture("^(?<n>-?[0-9]+(?:\\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)(?<r>[\\s\\S]*)")
		| { t: "num", v: (.n | tonumber), rest: .r }
	elif test("^\"") then
		capture("^\"(?<s>(?:[^\"\\\\]|\\\\.)*)\"" + "(?<r>[\\s\\S]*)")
		| { t: "str", v: .s, rest: .r }
	elif test("^[A-Za-z_#]") then
		capture("^(?<id>[A-Za-z_#][A-Za-z0-9_#]*)(?<r>[\\s\\S]*)")
		| { t: "ident", v: .id, rest: .r }
	else
		error("jcue: unexpected character: \(.[0:1])")
	end
;

def _jcue_tokenize:
	{ rest: ., toks: [] }
	| until((.rest | _jcue_ltrimws | length) == 0; (.rest | _jcue_next_tok) as $tok
	| {
		rest: $tok.rest,
		toks: (.toks + [ { t: $tok.t, v: $tok.v } ]),
	})
	| .toks + [ { t: "eof", v: null } ]
;

def _jcue_peek:
	.toks[.pos] // { t: "eof", v: null }
;

def _jcue_adv:
	.pos += 1
;

def _jcue_eat_punc($v):
	if (_jcue_peek | .t == "punc" and .v == $v) then
		_jcue_adv
	else
		error("jcue: expected '\($v)' but got \(_jcue_peek | tojson)")
	end
;

# parse modes dispatched by $mode; each takes parser state {toks,pos} as input
# and returns {result, state} -- see from_cue for the entry point
def _jcue_parse_expr($mode):
	if $mode == "expr" or $mode == "disj" then
		(_jcue_parse_expr("conj")) as {result: $first, state: $s1}
		| { parts: [ $first ], state: $s1 }
		| until(((.state | _jcue_peek) as $t | $t.t != "punc" or $t.v != "|"); .state as $s
		| ($s | _jcue_adv | _jcue_parse_expr("conj")) as {result: $next, state: $s2}
		| { parts: (.parts + [ $next ]), state: $s2 })
		| if (.parts | length) == 1 then
			{ result: .parts[0], state: .state }
		else
			{ result: { "$cue": "|", of: .parts }, state: .state }
		end
	elif $mode == "conj" then
		(_jcue_parse_expr("unary")) as {result: $first, state: $s1}
		| { parts: [ $first ], state: $s1 }
		| until(((.state | _jcue_peek) as $t | $t.t != "punc" or $t.v != "&"); .state as $s
		| ($s | _jcue_adv | _jcue_parse_expr("unary")) as {result: $next, state: $s2}
		| { parts: (.parts + [ $next ]), state: $s2 })
		| if (.parts | length) == 1 then
			{ result: .parts[0], state: .state }
		else
			{ result: { "$cue": "&", of: .parts }, state: .state }
		end
	elif $mode == "unary" then
		. as $s0
		| ($s0 | _jcue_peek) as $tok
		| if $tok.t == "punc" and $tok.v == "*" then (
			$s0 | _jcue_adv | _jcue_parse_expr("primary")
		) elif $tok.t == "op" then
			($s0 | _jcue_adv | _jcue_parse_expr("primary")) as {result: $v, state: $s1}
			| { result: { "$cue": $tok.v, v: $v }, state: $s1 }
		else _jcue_parse_expr("primary") end
	elif $mode == "primary" then
		. as $s0
		| ($s0 | _jcue_peek) as $tok
		| if $tok.t == "ident" then
			($s0 | _jcue_adv) as $s1
			| if $tok.v == "string" then
				{ result: { "$cue": "string" }, state: $s1 }
			elif $tok.v == "int" then
				{ result: { "$cue": "int" }, state: $s1 }
			elif $tok.v == "float" then
				{ result: { "$cue": "float" }, state: $s1 }
			elif $tok.v == "bool" then
				{ result: { "$cue": "bool" }, state: $s1 }
			elif $tok.v == "null" then
				{ result: null, state: $s1 }
			elif $tok.v == "bytes" then
				{ result: { "$cue": "bytes" }, state: $s1 }
			elif $tok.v == "number" then
				{ result: { "$cue": "number" }, state: $s1 }
			elif $tok.v == "_" then
				{ result: { "$cue": "top" }, state: $s1 }
			elif $tok.v == "_|_" then
				{ result: { "$cue": "bottom" }, state: $s1 }
			elif $tok.v == "true" then
				{ result: true, state: $s1 }
			elif $tok.v == "false" then
				{ result: false, state: $s1 }
			elif $tok.v == "close" then (
				$s1 | _jcue_parse_expr("close")
			) else
				error("jcue: unknown identifier: \($tok.v)")
			end
		elif $tok.t == "str" then
			{ result: $tok.v, state: ($s0 | _jcue_adv) }
		elif $tok.t == "num" then
			{ result: $tok.v, state: ($s0 | _jcue_adv) }
		elif $tok.t == "punc" and $tok.v == "{" then (
			$s0 | _jcue_parse_expr("struct")
		) elif $tok.t == "punc" and $tok.v == "[" then (
			$s0 | _jcue_parse_expr("list")
		) elif $tok.t == "punc" and $tok.v == "(" then
			($s0 | _jcue_adv | _jcue_parse_expr("expr")) as {result: $r, state: $s1}
			| ($s1 | _jcue_eat_punc(")")) as $s2
			| { result: $r, state: $s2 }
		else
			error("jcue: unexpected token: \($tok | tojson)")
		end
	elif $mode == "struct" then
		(_jcue_eat_punc("{")) as $s1
		| { fields: {}, state: $s1 }
		| until((
			(.state | _jcue_peek) as $t
			| $t.t == "eof" or ($t.t == "punc" and $t.v == "}")
		); .state as $s
		| ($s | _jcue_peek) as $nameTok
		| (
			if $nameTok.t == "ident" or $nameTok.t == "str" then
				$nameTok.v
			else
				error("jcue: expected field name, got \($nameTok | tojson)")
			end
		) as $name
		| ($s | _jcue_adv) as $s2
		| ($s2 | _jcue_peek) as $suffTok
		| (
			if $suffTok.t == "punc" and $suffTok.v == "?" then
				{ suffix: "?", state: ($s2 | _jcue_adv) }
			elif $suffTok.t == "punc" and $suffTok.v == "!" then
				{ suffix: "", state: ($s2 | _jcue_adv) }
			else { suffix: "", state: $s2 } end
		) as {suffix: $suf, state: $s3}
		| ($s3 | _jcue_eat_punc(":")) as $s4
		| ($s4 | _jcue_parse_expr("expr")) as {result: $val, state: $s5}
		| ($s5 | _jcue_peek) as $sepTok
		| (
			if $sepTok.t == "punc" and $sepTok.v == "," then
				$s5 | _jcue_adv
			else $s5 end
		) as $s6
		| { fields: (.fields + { ($name + $suf): $val }), state: $s6 })
		| .fields as $fields
		| (.state | _jcue_eat_punc("}")) as $sFinal
		| { result: $fields, state: $sFinal }
	elif $mode == "list" then
		(_jcue_eat_punc("[")) as $s1
		| ($s1 | _jcue_peek) as $firstTok
		| if $firstTok.t == "punc" and $firstTok.v == "]" then
			{ result: [], state: ($s1 | _jcue_adv) }
		elif $firstTok.t == "punc" and $firstTok.v == "..." then
			($s1 | _jcue_adv) as $s2
			| ($s2 | _jcue_peek) as $afterDots
			| if $afterDots.t == "punc" and $afterDots.v == "]" then
				{
					result: { "$cue": "list", elem: { "$cue": "top" } },
					state: ($s2 | _jcue_adv),
				}
			else
				($s2 | _jcue_parse_expr("expr")) as {result: $elem, state: $s3}
				| ($s3 | _jcue_eat_punc("]")) as $s4
				| { result: { "$cue": "list", elem: $elem }, state: $s4 }
			end
		else
			{ elems: [], state: $s1 }
			| until((
				(.state | _jcue_peek) as $t
				| $t.t == "eof" or ($t.t == "punc" and ($t.v == "]" or $t.v == "..."))
			); .state as $s
			| ($s | _jcue_parse_expr("expr")) as {result: $e, state: $s2}
			| ($s2 | _jcue_peek) as $sepTok
			| (
				if $sepTok.t == "punc" and $sepTok.v == "," then
					$s2 | _jcue_adv
				else $s2 end
			) as $s3
			| { elems: (.elems + [ $e ]), state: $s3 })
			| .elems as $elems
			| .state as $sAfter
			| ($sAfter | _jcue_peek) as $endTok
			| if $endTok.t == "punc" and $endTok.v == "..." then
				($sAfter | _jcue_adv) as $s2
				| ($s2 | _jcue_peek) as $afterDots2
				| (
					if $afterDots2.t == "punc" and $afterDots2.v == "]" then
						$s2
					else
						($s2 | _jcue_parse_expr("expr")) as {state: $s3}
						| $s3
					end
				) as $s4
				| ($s4 | _jcue_eat_punc("]")) as $s5
				| { result: $elems, state: $s5 }
			else
				($sAfter | _jcue_eat_punc("]")) as $sFinal
				| { result: $elems, state: $sFinal }
			end
		end
	elif $mode == "close" then
		(_jcue_eat_punc("(")) as $s1
		| ($s1 | _jcue_parse_expr("struct")) as {result: $inner, state: $s2}
		| ($s2 | _jcue_eat_punc(")")) as $s3
		| { result: { "$cue": "close", v: $inner }, state: $s3 }
	else
		error("jcue: unknown parse mode: \($mode)")
	end
;

def _jcue_parse_expr:
	_jcue_parse_expr("expr")
;

# from_cue parses a CUE type expression or "#Name: expr" definition into a jcue schema
def from_cue($text):
	($text | _jcue_tokenize) as $toks
	| { toks: $toks, pos: 0 }
	| if (_jcue_peek | .t == "ident" and (.v | test("^#"))) then
		_jcue_adv
		| _jcue_eat_punc(":")
	else . end
	| _jcue_parse_expr
	| .result
;
