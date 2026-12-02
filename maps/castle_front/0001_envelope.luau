--[[
	0001 — the envelope and nothing else.

	The outer bounds of the whole map: castle, trenches, no man's land and the
	ground the background sits beyond. Phase 4 builds the mountains and the rocket
	vista from these numbers, and the clearance check fails any space that leaves
	them, so nothing in the background ever has to intrude on play space.

	The floor goes well below zero because the dig undermined the castle: the
	undercroft and the flooded tunnels sit under the courtyard, and the trenches
	cut below the castle's own ground line.

	Nothing is placed here. A migration that only declares bounds is still a
	migration, because the bounds are state the rest of the sequence reads.
]]

return function(m)
	m:envelope({
		width = 760,        -- east to west: castle, then the seam, then the trench field
		depth = 700,        -- north to south
		floor = -90,        -- the deepest the excavation reaches under the castle
		ceiling = 260,      -- the tallest tower, with room for the dragons above it
		margin = 30,        -- play space keeps this far inside the bounds
	})
end
