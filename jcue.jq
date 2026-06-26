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
