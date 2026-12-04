--[[
	Every map the builder knows, by name. A map is its manifest, and a manifest is
	an ordered list of migrations, so this file is the whole catalogue.

	Maps are registered here rather than discovered on disk because the Luau
	interpreter has no filesystem and because discovery would make the build
	depend on directory listing order, which is not a thing to depend on.

	Requires here use @self, which is this init file's own directory. A plain "./x"
	inside an init.luau resolves against the PARENT of that directory, not against
	the directory, so "./x" would look for a sibling of the folder. @self says what
	is meant and does not change if the folder moves.
]]

return {
	default = "castle_front",
	castle_front = require("@self/castle_front/manifest"),
	spawn_yard = require("@self/spawn_yard/manifest"),
}
