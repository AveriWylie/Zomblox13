--[[
	Room: a named footprint plus a height. Every side gets a port s1..sN centred
	on it and facing out, and the eight compass names are aliased onto whichever
	sides face closest, so a migration mates to "spawn.n" or "great_hall.s4" and
	never to a coordinate.

	Sides also come back as SURFACES: centre, outward yaw, usable span and usable
	height, with the shell already subtracted. That is what features hang off. A
	wall buy is "this surface, 8 studs left of centre, 4 up", which survives the
	room being widened; a world position would not.

	A door cannot be wider than the wall it sits in once that wall has thickness,
	so a port's width is capped at the side span less twice the shell. Rooms are
	the only primitive that caps a port this way, because they are the only one
	whose openings compete with each other for wall.
]]

local geom = require("../geom")
local ports = require("../ports")
local agent = require("../agent")
local footprint = require("../footprint")

local function build(opt)
	local height = opt.height or 18
	local shell = opt.shell or agent.DEFAULT_SHELL
	local poly = opt.poly and footprint.build("polygon", opt) or footprint.build(opt.footprint or "hexagon", opt)
	local centroid = geom.centroid(poly)
	local doorHeight = opt.doorHeight or math.min(height - 2, 12)

	local out, surfaces = {}, {}
	for i = 1, #poly do
		local mid, normal, span = geom.side(poly, i, centroid)
		local yaw = geom.yawOf(normal)
		local usable = math.max(0, span - shell * 2)
		local name = "s" .. i

		out[name] = ports.port(
			name,
			geom.v3(mid.x, opt.doorSill or 0, mid.z),
			yaw,
			math.min(opt.doorWidth or usable, usable),
			doorHeight,
			opt.doorSill or 0)

		--[[
			The surface's own frame: centre at floor level on the wall, +offset to
			the right as you stand in the room looking at it. Right of the outward
			normal is the normal turned 90 clockwise, which keeps "offset = -8"
			meaning the same hand whichever wall it is.
		]]
		surfaces[name] = {
			side = i,
			centre = geom.v3(mid.x, 0, mid.z),
			yaw = yaw,
			span = span,
			usableWidth = usable,
			usableHeight = math.max(0, height - shell),
		}
	end

	local alias = footprint.compassAliases(poly)

	return {
		kind = "room",
		shell = shell,
		params = {
			footprint = opt.poly and "polygon" or (opt.footprint or "hexagon"),
			height = height, sides = #poly, radius = opt.radius,
			doorHeight = doorHeight, poly = poly, centroid = centroid,
		},
		solids = { geom.solid(poly, 0, height) },
		ports = out,
		portAlias = alias,
		surfaces = surfaces,
		traverse = {
			length = 0,
			minWidth = math.huge,   -- a room never narrows a route
			clearance = height,
			maxSlope = 0,
		},
	}
end

return build
