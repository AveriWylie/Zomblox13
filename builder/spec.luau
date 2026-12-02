--[[
	The spec builder a migration is handed. It accumulates spaces, links, gates,
	features and seams, and it enforces the one rule the whole scheme rests on:

	  EXACTLY ONE absolute coordinate exists in the map, and it is the anchor.

	Every other space is placed by mating one of its ports to a port on a space
	already placed. Nothing else is accepted, so there is no way to write a
	migration that drifts when an upstream room is resized. Widen the spawn hall
	and the corridor on its north wall moves with the wall, along with everything
	downstream of it. That is the property that makes the sequence replayable
	instead of re-tuned, and it is enforced here rather than trusted.

	Each entry records the migration that introduced it, so the resolved export
	says not just where a space is but which step in the sequence put it there.

	API, in the order a migration uses it:

	  m:envelope{...}                     the map's outer bounds, once
	  m:anchor(id, prim, {at=, yaw=})     the one absolute placement, once
	  m:space(id, prim, {mate=, by=})     everything else
	  m:close(portA, portB, {...})        a link that closes a loop
	  m:gate(id, {kind=, at=, needs=})    a lock in the progression graph
	  m:feature(node, {...})              a perk, wall buy, pedestal, dig spot
	  m:seam(id, port, {to=})             a port reserved for the other half
]]

local geom = require("./geom")
local agent = require("./agent")

local Spec = {}
Spec.__index = Spec

local function vec(v)
	if v == nil then return geom.v3(0, 0, 0) end
	if v.x then return geom.v3(v.x, v.y or 0, v.z or 0) end
	return geom.v3(v[1] or 0, v[2] or 0, v[3] or 0)
end

function Spec.new(name)
	return setmetatable({
		name = name,
		bounds = nil,
		order = {},        -- node ids, in the order migrations added them
		nodes = {},
		links = {},
		gates = {},
		features = {},
		seams = {},
		migration = "(none)",
		anchorId = nil,
	}, Spec)
end

-- the runner stamps this before each migration runs, so every entry is traceable
function Spec:beginMigration(id)
	self.migration = id
end

local function require_(self, cond, fmt, ...)
	if not cond then
		error(string.format("[%s] " .. fmt, self.migration, ...), 0)
	end
end

--[[
	The map envelope. Background terrain, mountains and the rocket vista all key
	off these numbers in phase 4, and the clearance check fails any space that
	pokes out of them, so the background never has to intrude on play space.
]]
function Spec:envelope(opt)
	require_(self, not self.bounds, "the envelope is already set")
	local width = opt.width or 600
	local depth = opt.depth or 600
	self.bounds = {
		minX = -width / 2, maxX = width / 2,
		minZ = -depth / 2, maxZ = depth / 2,
		floor = opt.floor or -80,
		ceiling = opt.ceiling or (opt.height or 240),
		margin = opt.margin or 24,            -- play space keeps this far off the wall
	}
	return self
end

local function addNode(self, id, prim, opt)
	require_(self, type(id) == "string" and id ~= "", "a space needs a string id")
	require_(self, not self.nodes[id], "space %q already exists", id)
	require_(self, type(prim) == "table" and prim.ports, "space %q was not given a primitive", id)

	local node = {
		id = id,
		kind = prim.kind,
		shell = prim.shell or agent.DEFAULT_SHELL,
		params = prim.params,
		solids = prim.solids,
		ports = prim.ports,
		portAlias = prim.portAlias,
		surfaces = prim.surfaces,
		traverse = prim.traverse,
		half = opt.half or "castle",
		role = opt.role,
		since = self.migration,
	}
	self.nodes[id] = node
	self.order[#self.order + 1] = id
	return node
end

--[[
	The anchor: the only space placed at a coordinate, and the root every other
	frame resolves back to. Move it and the whole map moves rigidly, which is the
	only way the map should ever move as a whole.
]]
function Spec:anchor(id, prim, opt)
	opt = opt or {}
	require_(self, not self.anchorId, "the anchor is already %q; everything after it mates", tostring(self.anchorId))
	local node = addNode(self, id, prim, opt)
	node.frame = geom.frame(vec(opt.at), opt.yaw or 0)
	node.placedBy = "anchor"
	self.anchorId = id
	return self
end

--[[
	A space placed by mating. `mate` names a port already in the graph and `by`
	names the port on this space that meets it; `by` defaults to the first of
	entry, bottom, s1, which covers corridors, stairs and rooms without being
	asked.

	`gate` on the link is what makes this a door rather than an opening, and it is
	the edge the progression check walks.
]]
function Spec:space(id, prim, opt)
	opt = opt or {}
	require_(self, self.anchorId, "space %q comes before any anchor", id)
	require_(self, opt.at == nil, "space %q names a coordinate; mate it to a port instead", id)
	require_(self, type(opt.mate) == "string", "space %q needs mate = \"<space>.<port>\"", id)

	local node = addNode(self, id, prim, opt)
	node.placedBy = "mate"

	local by = opt.by
	if not by then
		for _, candidate in ipairs({ "entry", "bottom", "s1" }) do
			if prim.ports[candidate] then
				by = candidate
				break
			end
		end
	end
	require_(self, by, "space %q has no entry, bottom or s1; name one with by =", id)

	self.links[#self.links + 1] = {
		from = opt.mate,
		to = id .. "." .. by,
		gate = opt.gate,
		kind = "mate",
		twoWay = opt.oneWay ~= true,
		since = self.migration,
	}
	return self
end

--[[
	A link between two spaces that are both already placed. DE loops back on
	itself and chaining alone will not close a loop exactly, so a closing link is
	marked rather than inferred: the resolver measures the gap at it and reports
	the number to adjust a run length by. An unmarked link that would close a loop
	is an error, because silently ignoring one is how a loop ends up a few studs
	out and nobody knows which run to shorten.
]]
function Spec:close(portA, portB, opt)
	opt = opt or {}
	self.links[#self.links + 1] = {
		from = portA,
		to = portB,
		gate = opt.gate,
		kind = "close",
		twoWay = opt.oneWay ~= true,
		tolerance = opt.tolerance or 0.5,
		since = self.migration,
	}
	return self
end

--[[
	A lock in the progression graph: dragons, generators, power, PaP, a debris
	door. `at` is the space you have to stand in to work it, and `needs` lists
	gates that must already be open. Power needing the three dragons and the three
	generators is one line here, and the check that you can actually reach all six
	before power is the whole point of the progression validator.
]]
function Spec:gate(id, opt)
	opt = opt or {}
	require_(self, not self.gates[id], "gate %q already exists", id)
	self.gates[id] = {
		id = id,
		kind = opt.kind or "door",
		at = opt.at,
		needs = opt.needs or {},
		needsNodes = opt.needsNodes or {},
		cost = opt.cost,
		label = opt.label,
		since = self.migration,
	}
	return self
end

--[[
	Something that lives in a space: a perk, a wall buy, PaP, a staff pedestal, a
	dig spot, the rocket pad, a dragon's mouth. Placed on a wall by surface and
	offset, or on the floor by a local offset from the space's pivot.

	`needs` lists the gates that must be open for it to matter, which is what lets
	the progression check say "the fire staff part is behind power, and power needs
	the generators, and generator 2 is behind power" before it is built in Studio.
]]
function Spec:feature(nodeId, opt)
	require_(self, self.nodes[nodeId], "feature on unknown space %q", tostring(nodeId))
	require_(self, opt and opt.id, "a feature needs an id")
	require_(self, opt.wall or opt.at, "feature %q needs wall = or at =", tostring(opt.id))
	self.features[#self.features + 1] = {
		id = opt.id,
		node = nodeId,
		kind = opt.kind or "marker",
		wall = opt.wall,
		offset = opt.offset or 0,
		height = opt.height or 0,
		at = opt.at and vec(opt.at) or nil,
		yaw = opt.yaw,
		needs = opt.needs or {},
		half = self.nodes[nodeId].half,
		since = self.migration,
	}
	return self
end

--[[
	A port held open for the other half of the map. Phase 1 builds the castle and
	leaves these on the outer walls and in the undercroft; phase 2 mates the
	trenches onto them without restructuring anything already standing.

	Reserving them now is cheap and not reserving them is not: a wall with no port
	on it is a wall whose neighbours have closed in on the clearance a breach
	would need.
]]
function Spec:seam(id, address, opt)
	opt = opt or {}
	require_(self, not self.seams[id], "seam %q already exists", id)
	self.seams[id] = {
		id = id,
		address = address,
		to = opt.to or "trenches",
		note = opt.note,
		since = self.migration,
	}
	return self
end

return Spec
