--[[
	0003 — the first gate, the features that hang off it, the loop back to spawn,
	and the seam ports held open for the trenches.

	The gate is a dragon, and it does two jobs the way the design asks: it opens a
	door and it starts the bow quest. Phase 1 adds the other two dragons and
	phase 2 adds the three generators, and power will need all six. The point of
	declaring one now is that the progression check has something real to walk:
	the mouth is in the gallery, the gallery is reachable from spawn, and the door
	it opens leads somewhere that is reachable no other way.

	The loop back to spawn is here because DE loops, and a chain of mated spaces
	does not close a loop on its own. hall_east is mated at one end and CLOSED at
	the other, and the resolver measures the gap at the closing link in three
	numbers: span, rise and facing. Those three say which run to lengthen, which
	rise to change and which turn is off. The last leg's length below is what the
	gap report converged on; it is derived from the gallery's wall radius, which is
	why it is not a round number. A closing link is the one place in the sequence
	where a measurement is allowed, because it is the one place the chain has to
	meet something already standing.

	The seams are ports left deliberately unmated, on the undercroft walls the dig
	broke through. Reserving them now costs nothing. Not reserving them costs a
	restructure, because by phase 2 the spaces around them will have closed in on
	the clearance a breach needs.
]]

local prim = require("../../builder/primitives")

return function(m)
	----------------------------------------------------------------
	-- the dragon, and the door it opens
	----------------------------------------------------------------

	m:gate("dragon_1", {
		kind = "dragon",
		at = "gallery",
		label = "the gallery dragon",
	})

	m:feature("gallery", {
		id = "dragon_1_mouth", kind = "dragon_mouth",
		wall = "n", offset = 0, height = 6,
	})

	m:feature("gallery", {
		id = "bow_pedestal", kind = "bow_pedestal",
		at = { 0, 0, 0 },
		needs = { "dragon_1" },
	})

	--[[
		The rocket stair and pad sit behind the dragon. The pad is a MODEL rather
		than a primitive: it gets built by hand, and the spec only holds its box and
		its one port. That is the escape hatch that stops every space in the castle
		from being an octagon, and the contract is the box and the port, nothing
		more. Remodel what is inside it and the rebuild stays valid.
	]]
	m:space("rocket_stair", prim.stairs({
		rise = 18, run = 26, width = 8, headroom = 9, stepRise = 1,
	}), {
		mate = "gallery.ne", by = "bottom",
		gate = "dragon_1",
		half = "castle",
	})

	m:space("rocket_pad", prim.model({
		asset = nil,                      -- unbuilt; the placeholder box marks the room it gets
		size = { x = 34, y = 26, z = 34 },
		ports = {
			{ name = "in", offset = { x = 0, y = 0, z = 17 }, yaw = 180, width = 8, height = 9 },
		},
		shell = 0,
	}), {
		mate = "rocket_stair.top", by = "in",
		half = "castle",
		role = "rocket_pad",
	})

	m:feature("spawn_hall", {
		id = "perk_revive", kind = "perk",
		wall = "e", offset = -9, height = 3,
	})

	m:feature("spawn_hall", {
		id = "wallbuy_smg", kind = "wallbuy",
		wall = "w", offset = 7, height = 4,
	})

	----------------------------------------------------------------
	-- the loop back to spawn
	----------------------------------------------------------------

	m:space("hall_east", prim.corridor({
		width = 10, height = 10, chamfer = 2,
		path = {
			{ fwd = 30, rise = -2 },
			{ turn = 90 },
			-- both of these came off the gap report; 21.2492 is the gallery's wall
			-- offset, 23 cos 22.5, which is what the chain has to reach back across
			{ fwd = 86.2492, rise = -3 },
			{ turn = 90 },
			{ fwd = 28.2492 },
		},
	}), {
		mate = "gallery.e", by = "entry",
		half = "castle",
	})

	m:close("hall_east.exit", "spawn_hall.e", { tolerance = 0.5 })

	----------------------------------------------------------------
	-- held open for the trenches
	----------------------------------------------------------------

	m:seam("breach_undercroft_w", "undercroft.w", {
		to = "trenches",
		note = "where the excavation broke into the foundations; the flooded tunnel comes in here",
	})

	m:seam("breach_undercroft_s", "undercroft.s", {
		to = "trenches",
		note = "collapsed wall section onto the dig floor, the lower of the two breaches",
	})
end
