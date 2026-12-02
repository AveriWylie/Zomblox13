--[[
	Ports and the one rule that makes a rebuild reproducible: a space is never
	placed at a coordinate, it is mated to a port on a space already placed. The
	anchor is the single exception and the single absolute number in the whole
	map.

	A port is local to its primitive: an offset from the primitive's own origin, a
	yaw it faces along, and the opening it presents. Mating solves for the child's
	frame so the two openings sit mouth to mouth. Two spaces mated this way share
	a face exactly, which is why the overlap check runs with a slack term instead
	of exempting neighbours outright.

	Because a port's address is "<node>.<port>", a migration refers to geometry by
	name. Change a room's radius and everything downstream of it moves with the
	port it was mated to, which is the property that lets the sequence be replayed
	after an edit instead of re-tuned by hand.
]]

local geom = require("./geom")

local ports = {}

--[[
	offset   where the opening sits in the primitive's local space, y included
	yaw      the direction it faces, degrees, outward from the space
	width    clear opening across; the mate check compares these
	height   clear opening up
	sill     the threshold above the WALKABLE FLOOR at this opening, almost always 0

	The last one is the one worth explaining. offset.y is where the opening is in
	the primitive's own space, and for a corridor that climbed twenty studs that is
	twenty, which is not a step: the floor climbed with it. sill is the height you
	have to lift your foot, and comparing sills across a mate is what catches a
	raised threshold mated to a floor-level opening.
]]
function ports.port(name, offset, yaw, width, height, sill)
	return {
		name = name,
		offset = offset,
		yaw = geom.wrap(yaw),
		width = width,
		height = height,
		sill = sill or 0,
	}
end

-- a port carried into world space by its node's resolved frame
function ports.toWorld(frame, port)
	return {
		name = port.name,
		pos = geom.toWorld(frame, port.offset),
		yaw = geom.wrap(frame.yaw + port.yaw),
		width = port.width,
		height = port.height,
		sill = port.sill,
	}
end

--[[
	The frame a child must take for its own port to meet a parent's port head on.

	Solved rather than searched, so it is exact: the child's world yaw follows
	from the parent's facing turned 180, and its position follows from pushing
	its own port offset back through that yaw.
]]
function ports.mate(parentFrame, parentPort, childPort)
	local target = ports.toWorld(parentFrame, parentPort)
	local yaw = geom.wrap(target.yaw + 180 - childPort.yaw)
	local pos = geom.sub(target.pos, geom.rotY(childPort.offset, yaw))
	return geom.frame(pos, yaw), target
end

-- "spawn_hall.s3" into its two halves, so migrations can name a port in one string
function ports.split(address)
	local node, port = string.match(address, "^([%w_]+)%.([%w_]+)$")
	if not node then
		return nil, nil, string.format("port address %q is not <node>.<port>", tostring(address))
	end
	return node, port
end

--[[
	Whether two openings can honestly meet. A narrower child port against a wider
	parent is fine, the wall closes the difference; the other way round leaves the
	child's opening hanging over solid wall, which greyboxes as a doorway into
	nothing and is worth catching in the spec rather than in Studio.
]]
function ports.fits(parentPort, childPort, tolerance)
	tolerance = tolerance or 0.01
	local problems = {}
	if childPort.width > parentPort.width + tolerance then
		problems[#problems + 1] = string.format(
			"opening is %.2f wide against a %.2f parent", childPort.width, parentPort.width)
	end
	if childPort.height > parentPort.height + tolerance then
		problems[#problems + 1] = string.format(
			"opening is %.2f tall against a %.2f parent", childPort.height, parentPort.height)
	end
	return #problems == 0, problems
end

--[[
	Look a port up by its canonical name or by a compass alias. Rooms hang n, ne,
	e and the rest on whichever sides face closest, and both names reach the same
	opening, so a door is one door however a migration addresses it.
]]
function ports.find(node, name)
	local port = node.ports[name]
	if port then
		return port, name
	end
	local aliased = node.portAlias and node.portAlias[name]
	if aliased and node.ports[aliased] then
		return node.ports[aliased], aliased
	end
	return nil, nil
end

-- every port name a node answers to, canonical first, sorted so reports are stable
function ports.names(node)
	local out = {}
	for name in pairs(node.ports) do
		out[#out + 1] = name
	end
	table.sort(out)
	if node.portAlias then
		local aliases = {}
		for name in pairs(node.portAlias) do
			aliases[#aliases + 1] = name
		end
		table.sort(aliases)
		for _, name in ipairs(aliases) do
			out[#out + 1] = name
		end
	end
	return out
end

return ports
