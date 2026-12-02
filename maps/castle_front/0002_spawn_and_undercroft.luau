--[[
	0002 — the spawn hall, the first corridor, the gallery above it, and the stair
	down into the undercroft.

	This is the one migration that contains a coordinate, and it is the anchor.
	Everything after it is mated to a port, which is what makes the sequence
	replayable: widen the spawn hall here and the corridor on its north wall moves
	with the wall, and the gallery, the stair and the undercroft move with the
	corridor. Nothing downstream has to be re-tuned, because nothing downstream
	knows where it is.

	The flow follows DE outward from spawn: a hall, the corridor past the first
	perk, up into a gallery, then down the tower stair into the undercroft where
	the dig broke through. The gallery is an octagon because it is the room routes
	fan out from, and an octagon gives eight walls to fan out through.
]]

local prim = require("../../builder/primitives")

return function(m)
	m:anchor("spawn_hall", prim.room({
		footprint = "rect",
		width = 46, length = 34, height = 20,
		shell = 2.5, doorWidth = 10, doorHeight = 11,
	}), {
		at = { 0, 0, 0 },
		yaw = 0,
		half = "castle",
		role = "spawn",
	})

	--[[
		The hallway off spawn: straight, then climbing, which is the shape of the
		run up out of DE's spawn. The rise is in the corridor rather than in a stair
		because a gentle climb reads as one continuous space, and the agent walks a
		13 degree slope without complaint.
	]]
	m:space("hall_revive", prim.corridor({
		width = 10, height = 10, chamfer = 2,
		path = { { fwd = 26 }, { fwd = 22, rise = 5 } },
	}), {
		mate = "spawn_hall.n", by = "entry",
		half = "castle",
	})

	m:space("gallery", prim.room({
		footprint = "octagon",
		radius = 23, height = 22,
		--[[
			The doorway is 10 tall, not 11, because the corridor it meets is 10 and a
			child opening wider or taller than its parent hangs over solid wall. The
			port fit check says so by name; this is what it said.
		]]
		shell = 2, doorWidth = 10, doorHeight = 10,
	}), {
		mate = "hall_revive.exit", by = "s",
		half = "castle",
		role = "hub",
	})

	--[[
		Down into the foundations. A quarter-turn flight, mated by its TOP port, so
		the gallery stays put and the stair hangs below it. Mating by the far port is
		how anything descends: the primitive does not care which end is attached.
	]]
	--[[
		26 of rise, not 15. At 15 the undercroft's ceiling lands exactly on the
		gallery's floor and there is nowhere for either slab to go, which is what
		the shell check said: stacked 0.00 apart, shells need 4.50.
	]]
	m:space("undercroft_stair", prim.stairs({
		rise = 26, run = 24, width = 9, turn = 90, headroom = 9, stepRise = 1,
	}), {
		mate = "gallery.w", by = "top",
		half = "castle",
	})

	m:space("undercroft", prim.room({
		footprint = "rect",
		width = 42, length = 30, height = 15,
		shell = 2.5, doorWidth = 9, doorHeight = 9,
	}), {
		mate = "undercroft_stair.bottom", by = "n",
		half = "castle",
		role = "dig_breach",
	})
end
