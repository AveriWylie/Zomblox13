--[[
	0001 — the envelope and nothing else.

	The yard is one area rather than a whole map, so the bounds are tighter than
	the castle's. They still leave room north of the junction for the stairway
	increment and east of the dock for wherever the tram goes, because the
	clearance check fails anything that leaves them and widening them later means
	re-reading every finding.
]]

return function(m)
	m:envelope({
		width = 600,        -- east to west: the yard, the dock, and the tram's run beyond it
		depth = 600,        -- north to south: spawn at the near end, the stair bay at the far
		floor = -80,        -- the yard sits on fill; the undercroft increment goes below it
		ceiling = 220,      -- the gantries overhead, with room for the crane above them
		margin = 30,
	})
end
