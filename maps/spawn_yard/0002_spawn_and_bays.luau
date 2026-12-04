--[[
	0002 — the spawn hall, the pathway out of it as bays, the junction the paths
	meet at, and the tram dock.

	BAYS, not a corridor. A corridor has two ports and no way to branch off its
	side, so a run that has to open east partway along it cannot be one. A bay is
	a floor plate with a port per edge, and a run is bays chained end to end, so
	an exit exists wherever a bay edge is. It also matches what is actually built:
	a deck between girders, then the next deck.

	Every mate here is flat. The tram sits level with spawn, which is the whole
	reason the dock is reached across bays rather than down a flight. The stairway
	is a later increment and hangs off bay_junction's north port, which is why
	that port is left unspent.

	The spawn hall keeps the castle_front dimensions as a starting box. Nothing
	downstream carries a coordinate, so changing width or length here reflows the
	bays, the dock and the car without touching them.
]]

local prim = require("../../builder/primitives")

local DECK = { height = 14, shell = 2 }
local DOOR = { width = 10, height = 11 }

return function(m)
	m:anchor("spawn_hall", prim.room({
		footprint = "rect",
		width = 46, length = 34, height = 20,
		shell = 2.5, doorWidth = DOOR.width, doorHeight = DOOR.height,
	}), {
		at = { 0, 0, 0 },
		yaw = 0,
		half = "castle",
		role = "spawn",
	})

	m:space("bay_1", prim.room({
		footprint = "rect",
		width = 16, length = 22, height = DECK.height,
		shell = DECK.shell, doorWidth = DOOR.width, doorHeight = DOOR.height,
	}), {
		mate = "spawn_hall.n", by = "s",
		half = "castle",
	})

	--[[
		The point the left and right paths meet. Square, so all four edges carry
		the same span and a path can leave any of them later without the port
		width changing under it. North is held for the stairway.

		It is wider than the bay feeding it because the dock hangs off its east
		edge: at 22 the dock's south corner came within 3.16 of bay_1 and the two
		shells wanted 4. The junction's half-width is what holds them apart.
	]]
	m:space("bay_junction", prim.room({
		footprint = "rect",
		width = 30, length = 26, height = DECK.height,
		shell = DECK.shell, doorWidth = DOOR.width, doorHeight = DOOR.height,
	}), {
		mate = "bay_1.n", by = "s",
		half = "castle",
		role = "junction",
	})

	m:space("tram_deck", prim.room({
		footprint = "rect",
		width = 26, length = 20, height = DECK.height,
		shell = DECK.shell, doorWidth = DOOR.width, doorHeight = DOOR.height,
	}), {
		mate = "bay_junction.e", by = "w",
		half = "castle",
		role = "tram_dock",
	})

	m:gate("tram_gate", {
		kind = "door",
		at = "tram_deck",
		cost = 1250,
		label = "the tram gate",
	})

	--[[
		The car is a model: a box, a name and the one face you step in through.
		What makes it a tram is phase 6 moving it, so the layout pass only holds
		where it stops. Gated rather than open, so the dock reads as fenced off
		while the car is still standing in it.
	]]
	m:space("tram_car", prim.model({
		asset = nil,
		size = { x = 14, y = 12, z = 14 },
		ports = {
			{ name = "dock", offset = { x = -7, y = 0, z = 0 }, yaw = 90,
				width = DOOR.width, height = DOOR.height },
		},
	}), {
		mate = "tram_deck.e", by = "dock",
		gate = "tram_gate",
		half = "castle",
		role = "tram_car",
	})
end
