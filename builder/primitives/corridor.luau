--[[
	Corridor with a hexagonal section, built from a path rather than a length: a
	cursor starts at port "entry" and the path steps move it, each step laying
	down the solid it swept.

	  path = { {fwd = 30}, {fwd = 24, rise = 10}, {turn = 45}, {fwd = 16} }

	  fwd    forward along the cursor's facing, in studs
	  rise   vertical travel across that same step, so fwd+rise is a sloped run
	  turn   degrees CLOCKWISE looking down, matching the bearing convention

	A turn step lays a junction solid the width of the corridor at the corner.
	Without it the inside of every bend is a notch the envelope does not claim and
	detail is free to fill, which is how a greybox ends up with a pillar in the
	middle of a doorway.

	Local origin is at "entry", which faces back out of the corridor, and "exit"
	is wherever the path ends, at whatever height the rises have accumulated. The
	section is hex: flat floor, walls pulled in by chamfer top and bottom, flat
	ceiling. Only the emitter cares; the layout pass sees the full box, because
	that is the volume detail must stay out of.
]]

local geom = require("../geom")
local ports = require("../ports")
local agent = require("../agent")

local function build(opt)
	local width = opt.width or 10
	local height = opt.height or 10
	local chamfer = opt.chamfer or math.min(2, width / 4)
	local shell = opt.shell or agent.DEFAULT_SHELL
	local path = opt.path or { { fwd = opt.length or 32, rise = opt.rise or 0 } }

	-- the cursor: where the next step starts and which way it goes
	local pos, yaw = geom.v3(0, 0, 0), 0
	local solids, legs = {}, {}
	local runLength, maxSlope = 0, 0

	for i, step in ipairs(path) do
		if step.turn then
			-- clockwise from above is negative yaw in Roblox's handedness
			local before = yaw
			yaw = geom.wrap(yaw - step.turn)
			solids[#solids + 1] = geom.solid(
				geom.polyPlaced(geom.rect(width, width), pos.x, pos.z, before),
				pos.y, pos.y + height)
			legs[#legs + 1] = { kind = "turn", at = pos, from = before, to = yaw, width = width }
		end
		local fwd = step.fwd or 0
		if fwd > 0 then
			local rise = step.rise or 0
			local dir = geom.facing(yaw)
			local mid = geom.add(pos, geom.scale(dir, fwd / 2))
			local finish = geom.add(geom.add(pos, geom.scale(dir, fwd)), geom.v3(0, rise, 0))
			--[[
				A sloped run claims the band from its lowest floor to headroom above
				its highest, because a player on the low end still needs clearance and
				anything crossing above it has to clear the high end.
			]]
			local floor = math.min(pos.y, finish.y)
			local ceil = math.max(pos.y, finish.y) + height
			solids[#solids + 1] = geom.solid(
				geom.polyPlaced(geom.rect(width, fwd), mid.x, mid.z, yaw), floor, ceil)
			legs[#legs + 1] = {
				kind = rise ~= 0 and "slope" or "run",
				from = pos, to = finish, yaw = yaw, length = fwd, rise = rise, width = width,
			}
			runLength = runLength + math.sqrt(fwd * fwd + rise * rise)
			if rise ~= 0 then
				local slope = math.abs(math.deg(math.atan2(math.abs(rise), fwd)))
				if slope > maxSlope then maxSlope = slope end
			end
			pos = finish
		elseif not step.turn then
			error(string.format("corridor path step %d does nothing; give it fwd or turn", i))
		end
	end

	return {
		kind = "corridor",
		shell = shell,
		params = {
			section = "hex", width = width, height = height, chamfer = chamfer,
			path = path, legs = legs, runLength = runLength, maxSlope = maxSlope,
		},
		solids = solids,
		ports = {
			entry = ports.port("entry", geom.v3(0, 0, 0), 180, width, height),
			exit = ports.port("exit", pos, yaw, width, height),
		},
		-- what the progression report quotes as this edge's pathway dimensions
		traverse = { length = runLength, minWidth = width, clearance = height, maxSlope = maxSlope },
	}
end

return build
