--[[
	The spawn yard: spawn, the pathway bays, the junction and the tram dock.

	Separate from castle_front rather than replacing it, so neither sequence has
	to satisfy the other while this one is still finding its shape.
]]

return {
	map = "spawn_yard",
	phase = 0,
	migrations = {
		{ file = "0001_envelope", run = require("./0001_envelope"), sha256 = "4ce910fe1c3bd40c2f0a00bbe77fdafb115f4b31bde61484505ff6e32ed40344" },
		{ file = "0002_spawn_and_bays", run = require("./0002_spawn_and_bays"), sha256 = "004635bcf04fb86d63de080f506192303e1d98e9ffa6c4c4e9b8bfde88ff7030" },
	},
}
