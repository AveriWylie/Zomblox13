--[[
	Envelope clearance, which is three questions that all come down to the same
	promise: that the finer geometry of phase 5 has somewhere to go.

	1. INSIDE THE MAP. Every space sits within the map envelope, less its margin.
	   Phase 4's background keys off these bounds, so a space that pokes out is a
	   space the mountains will be built through.

	2. THE DETAIL SHELL IS UNCONTESTED. Two unlinked spaces must stand at least
	   shellA + shellB apart, horizontally where their heights overlap and
	   vertically where their footprints do. Barriers, trim, pillars and debris
	   go in that band. Two rooms a stud apart pass the overlap check and still
	   leave nowhere to put a wall, which is the failure this catches.

	3. THE AGENT FITS. The walkable envelope clears the pathfinding agent plus a
	   margin, and a ramp stays under the slope the agent will climb. A corridor
	   narrower than the agent is a corridor pathfinding refuses even though it
	   looks walkable, and that is a bug you find much later and much harder.
]]

local geom = require("../geom")
local agent = require("../agent")

local function key(a, b)
	if a < b then return a .. "|" .. b end
	return b .. "|" .. a
end

return function(resolved)
	local findings = {}
	local function fail(level, code, fmt, ...)
		findings[#findings + 1] = { level = level, code = code, text = string.format(fmt, ...) }
	end

	local bounds = resolved.bounds
	local inner = {
		minX = bounds.minX + bounds.margin, maxX = bounds.maxX - bounds.margin,
		minZ = bounds.minZ + bounds.margin, maxZ = bounds.maxZ - bounds.margin,
	}

	for _, space in ipairs(resolved.spaces) do
		local b = space.bounds
		local out = {}
		if b.minX < inner.minX then out[#out + 1] = string.format("%.1f past the west edge", inner.minX - b.minX) end
		if b.maxX > inner.maxX then out[#out + 1] = string.format("%.1f past the east edge", b.maxX - inner.maxX) end
		if b.minZ < inner.minZ then out[#out + 1] = string.format("%.1f past the north edge", inner.minZ - b.minZ) end
		if b.maxZ > inner.maxZ then out[#out + 1] = string.format("%.1f past the south edge", b.maxZ - inner.maxZ) end
		if b.minY < bounds.floor then out[#out + 1] = string.format("%.1f below the floor", bounds.floor - b.minY) end
		if b.maxY > bounds.ceiling then out[#out + 1] = string.format("%.1f above the ceiling", b.maxY - bounds.ceiling) end
		if #out > 0 then
			fail("error", "out_of_envelope", "%s leaves the map envelope: %s", space.id, table.concat(out, ", "))
		end

		-- the agent, against this space's own narrowest point
		local t = space.traverse
		if t then
			if t.minWidth ~= math.huge and t.minWidth < agent.MIN_WIDTH then
				fail("error", "agent_width",
					"%s is %.1f wide; the agent needs %.1f (radius %.1f plus %.1f margin, doubled)",
					space.id, t.minWidth, agent.MIN_WIDTH, agent.RADIUS, agent.MARGIN_SIDE)
			end
			if t.clearance and t.clearance < agent.MIN_CLEARANCE then
				fail("error", "agent_clearance",
					"%s has %.1f of headroom; the agent needs %.1f",
					space.id, t.clearance, agent.MIN_CLEARANCE)
			end
			--[[
				Steps are exempt. Pathfinding climbs a staircase it would refuse as a
				continuous slope, so only ramps and sloped corridor runs are judged here.
			]]
			if t.maxSlope and t.maxSlope > agent.MAX_SLOPE_DEG and not t.stepped then
				fail("error", "agent_slope",
					"%s rises at %.1f degrees; the agent walks up to %.1f, so make it stairs or lengthen the run",
					space.id, t.maxSlope, agent.MAX_SLOPE_DEG)
			end
		end

		-- a doorway narrower than the agent is a doorway nothing walks through
		for name, port in pairs(space.ports) do
			if port.width < agent.MIN_WIDTH then
				fail("error", "agent_door",
					"%s.%s is a %.1f stud opening; the agent needs %.1f",
					space.id, name, port.width, agent.MIN_WIDTH)
			end
			if port.height < agent.MIN_CLEARANCE then
				fail("error", "agent_door",
					"%s.%s is %.1f tall; the agent needs %.1f",
					space.id, name, port.height, agent.MIN_CLEARANCE)
			end
		end
	end

	local linked = {}
	for _, edge in ipairs(resolved.edges) do
		linked[key(edge.from, edge.to)] = true
	end

	local spaces = resolved.spaces
	for i = 1, #spaces do
		for j = i + 1, #spaces do
			local a, b = spaces[i], spaces[j]
			if not linked[key(a.id, b.id)] then
				local want = a.shell + b.shell
				if want > 0 then
					local reach = want + 0.001
					if not (a.bounds.maxX + reach < b.bounds.minX or b.bounds.maxX + reach < a.bounds.minX
						or a.bounds.maxZ + reach < b.bounds.minZ or b.bounds.maxZ + reach < a.bounds.minZ
						or a.bounds.maxY + reach < b.bounds.minY or b.bounds.maxY + reach < a.bounds.minY) then

						local worstH, worstV = math.huge, math.huge
						for _, sa in ipairs(a.solids) do
							for _, sb in ipairs(b.solids) do
								-- sideways, but only where the two share height
								if geom.spanOverlap(sa.y0, sa.y1, sb.y0, sb.y1, 0) then
									worstH = math.min(worstH, geom.polyGap(sa.poly, sb.poly))
								end
								-- and up and down, but only where the two share ground
								if geom.polyOverlap(sa.poly, sb.poly, 0) then
									local gap = math.max(sb.y0 - sa.y1, sa.y0 - sb.y1)
									worstV = math.min(worstV, math.max(0, gap))
								end
							end
						end

						if worstH < want then
							fail("error", "shell_contested",
								"%s and %s stand %.2f apart; their detail shells need %.2f (%.1f + %.1f)",
								a.id, b.id, worstH, want, a.shell, b.shell)
						elseif worstV < want then
							fail("error", "shell_contested",
								"%s and %s are stacked %.2f apart; their detail shells need %.2f (%.1f + %.1f)",
								a.id, b.id, worstV, want, a.shell, b.shell)
						end
					end
				end
			end
		end
	end

	return findings
end
