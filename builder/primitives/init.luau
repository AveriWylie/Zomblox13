--[[
	The primitive registry. A migration asks for prim.room{...} and gets back a
	plain table: kind, shell, params, solids, ports. Nothing in a primitive knows
	where it will stand, which is why the same primitive call always produces the
	same shape and the sequence can be replayed.

	Adding a primitive means adding a file here and nothing else. The resolver,
	the validators and the exporter all read the five fields above and never the
	kind, except the emitter, which switches on kind to pick geometry.

	Requires here use @self, which is this init file's own directory. A plain "./x"
	inside an init.luau resolves against the PARENT of that directory, not against
	the directory, so "./x" would look for a sibling of the folder. @self says what
	is meant and does not change if the folder moves.
]]

return {
	corridor = require("@self/corridor"),
	room = require("@self/room"),
	stairs = require("@self/stairs"),
	model = require("@self/model"),
}
