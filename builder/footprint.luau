--[[
	Footprints: the shapes a room can be, by name, so a migration writes
	footprint = "octagon" and never a vertex list. Vertices are available for the
	cases a named shape cannot cover, which is the escape hatch that stops the
	library from being the ceiling.

	Winding is clockwise looking down (+X right, -Z forward). For every n-gon,
	SIDE 1 faces +X and the sides run round towards -Z, which is what lets the
	eight compass names land on eight distinct sides. "rect" is its own shape and
	keeps its own order: side 1 is north, then east, south, west.

	Every consumer goes through geom.side, which takes the outward normal from the
	centroid, so a hand-written polygon wound the other way still resolves its
	ports correctly.

	"circle" is a 16-gon. Roblox has no curved floor primitive worth greyboxing
	with, and a 16-gon reads as round at corridor scale while staying convex,
	which the overlap and clearance tests both need.
]]

local geom = require("./geom")

local footprint = {}

local shapes = {
	rect = function(o)
		return geom.rect(o.width or o.size and o.size[1] or 40, o.length or o.size and o.size[3] or 30)
	end,
	square = function(o)
		local s = o.size or o.width or 30
		return geom.rect(s, s)
	end,
	triangle = function(o) return geom.ngon(3, o.radius or 20) end,
	hexagon = function(o) return geom.ngon(6, o.radius or 24) end,
	octagon = function(o) return geom.ngon(8, o.radius or 22) end,
	circle = function(o) return geom.ngon(o.segments or 16, o.radius or 14) end,
	ngon = function(o) return geom.ngon(o.sides or 6, o.radius or 20) end,
	polygon = function(o)
		assert(o.poly and #o.poly >= 3, "polygon footprint needs a poly of 3 or more corners")
		local out = {}
		for i, p in ipairs(o.poly) do
			out[i] = p.x and geom.v2(p.x, p.z) or geom.v2(p[1], p[2])
		end
		return out
	end,
}

--[[
	The eight compass names, as outward directions. North is -Z because that is
	Roblox's LookVector, so "the north wall" and "the wall you face on spawning
	with yaw 0" are the same wall, and nobody has to hold two conventions.
]]
footprint.COMPASS = { "n", "ne", "e", "se", "s", "sw", "w", "nw" }

local compassDir = {
	n  = geom.v2( 0, -1),
	ne = geom.v2( 0.7071, -0.7071),
	e  = geom.v2( 1,  0),
	se = geom.v2( 0.7071,  0.7071),
	s  = geom.v2( 0,  1),
	sw = geom.v2(-0.7071,  0.7071),
	w  = geom.v2(-1,  0),
	nw = geom.v2(-0.7071, -0.7071),
}

function footprint.build(shape, opt)
	local make = shapes[shape]
	if not make then
		local names = {}
		for k in pairs(shapes) do names[#names + 1] = k end
		table.sort(names)
		error(string.format("unknown footprint %q; have %s", tostring(shape), table.concat(names, ", ")))
	end
	return make(opt or {})
end

--[[
	Hang compass names on whichever sides face closest to them. A rect gets n, e,
	s and w exactly; a hexagon gets six of the eight; a 16-gon gets all eight on
	the nearest facet. Aliases are names for sides, not extra ports, so a door is
	one opening however it is addressed.

	Two compass names never land on one side: the nearer wins and the loser goes
	unassigned rather than quietly sharing an opening, because two migrations
	mating to what they think are different walls is exactly the kind of mistake
	this phase exists to catch.
]]
function footprint.compassAliases(poly)
	local centroid = geom.centroid(poly)
	local best, alias = {}, {}
	for _, name in ipairs(footprint.COMPASS) do
		local want = compassDir[name]
		local pick, score = nil, -math.huge
		for i = 1, #poly do
			local _, normal = geom.side(poly, i, centroid)
			local dot = normal.x * want.x + normal.z * want.z
			if dot > score then pick, score = i, dot end
		end
		if pick and score > 0.3 then
			local held = best[pick]
			if not held or score > held.score then
				if held then alias[held.name] = nil end
				best[pick] = { name = name, score = score }
				alias[name] = "s" .. pick
			end
		end
	end
	return alias
end

return footprint
