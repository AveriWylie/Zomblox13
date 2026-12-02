--[[
	Overlap: no two walkable envelopes may occupy the same space.

	Spaces joined by a link are expected to touch, because mating puts them mouth
	to mouth on a shared face. So the test runs with a slack term that shrinks
	both shapes slightly, and a pair that is linked is only reported once it is
	further in than a stud. Anything else is reported at full strength, because an
	unlinked space passing through another is a hole in the map.

	The depth reported is the smallest separating distance found, which is the
	number worth having: it says how far the space has to move, or how much
	shorter a run has to be, to come clear.

	Solids are compared rather than bounding boxes. A bent corridor is several
	legs and a stair is a run with headroom, and either one checked as a single
	box reports overlaps that are not there and misses ones that are.
]]

local geom = require("../geom")

local TOUCH = 0.1          -- a shared face is not an overlap
local LINKED_ALLOWANCE = 1.0   -- how far a neighbour may poke in before it matters

local function key(a, b)
	if a < b then return a .. "|" .. b end
	return b .. "|" .. a
end

return function(resolved)
	local findings = {}
	local linked = {}
	for _, edge in ipairs(resolved.edges) do
		linked[key(edge.from, edge.to)] = true
	end

	local spaces = resolved.spaces
	for i = 1, #spaces do
		for j = i + 1, #spaces do
			local a, b = spaces[i], spaces[j]
			--[[
				Bounding boxes first. Most pairs in a map of any size are nowhere near
				each other, and this turns the whole check from quadratic in solids into
				quadratic in spaces with a cheap constant.
			]]
			if not (a.bounds.maxX < b.bounds.minX or b.bounds.maxX < a.bounds.minX
				or a.bounds.maxZ < b.bounds.minZ or b.bounds.maxZ < a.bounds.minZ
				or a.bounds.maxY < b.bounds.minY or b.bounds.maxY < a.bounds.minY) then

				local isLinked = linked[key(a.id, b.id)] or false
				local worst, where = 0, nil
				for ai, sa in ipairs(a.solids) do
					for bi, sb in ipairs(b.solids) do
						local hit, depth = geom.solidsOverlap(sa, sb, TOUCH)
						if hit and depth > worst then
							worst, where = depth, { ai, bi }
						end
					end
				end

				local threshold = isLinked and LINKED_ALLOWANCE or 0
				if worst > threshold then
					findings[#findings + 1] = {
						level = isLinked and "warn" or "error",
						code = "overlap",
						a = a.id, b = b.id, depth = worst, solids = where, linked = isLinked,
						text = string.format(
							"%s and %s overlap by %.2f studs%s",
							a.id, b.id, worst,
							isLinked and " at the door they share, which is more than a shared face" or ""),
					}
				end
			end
		end
	end

	table.sort(findings, function(x, y)
		if x.depth ~= y.depth then return x.depth > y.depth end
		return x.a .. x.b < y.a .. y.b
	end)
	return findings
end
