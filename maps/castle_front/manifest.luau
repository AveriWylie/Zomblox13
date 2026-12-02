--[[
	The ordered sequence. This is the whole contract: run these files in this
	order against a fresh spec and you get this map, every time, down to the
	fourth decimal.

	The analogy is a schema built from migrations rather than from a dump. The
	spec is the schema, each file is an ordered delta, the resolved state is the
	materialised view, and the Studio artifact is the applied result. A script
	with no place in a sequence is worth nothing: run it second instead of third
	and it builds a different map, or no map.

	Each entry requires its migration here rather than being resolved by name at
	run time, so the sequence is static: the interpreter cannot be handed a
	different file than the one the manifest names.

	sha256 is recorded by the rebuild tool with --record and checked on every run.
	A mismatch means a file changed since the sequence was last recorded, which is
	fine and expected while a phase is in progress; it is not fine once a phase is
	closed, and that is the difference the check makes visible. The hash is taken
	by the tool rather than in Luau because the Luau interpreter has no filesystem,
	which is also why it cannot quietly rewrite its own record.
]]

return {
	map = "castle_front",
	phase = 0,
	migrations = {
		{ file = "0001_envelope", run = require("./0001_envelope"), sha256 = "2ad2ee7e96b17a13ed795bed48004de8c749644b094d26d7b9245cc03d7903ed" },
		{ file = "0002_spawn_and_undercroft", run = require("./0002_spawn_and_undercroft"), sha256 = "9b9aa000ef66580e680e8cfbe39decbea7111937df17535d192e72d5a855051c" },
		{ file = "0003_dragon_gate_and_seams", run = require("./0003_dragon_gate_and_seams"), sha256 = "5c7becc6c60a2c003eb026adab89ade7a4361c6a7c27dd47d6cf3747be036e4b" },
	},
}
