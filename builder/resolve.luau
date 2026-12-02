--[[
	Resolve: turn a spec into world frames, and report everything that could not
	be made to fit.

	The pass is a fixpoint over the mate links. Any link whose parent space is
	already placed places its child, and the loop repeats until nothing more can
	be placed. That is order-independent on purpose: a migration may mate onto a
	space defined later in the same file, and the sequence should not care.

	Three outcomes are errors rather than warnings, because none of them has a
	sensible resolved state:
	  - a space nothing reaches, so it has no frame at all
	  - a mate link whose child is already placed, which is a loop closing by
	    accident; mark it with m:close and the gap gets measured instead
	  - a port address that names a space or a port that does not exist

	Everything else comes back in `issues` for the validators to judge.

	The mating is the yaw-only form of the Studio snap:
	  childPivot = parentPort * CFrame.Angles(0, math.pi, 0) * childEntry:Inverse()
	solved in closed form instead of composed, so it is exact rather than nearly
	exact after forty links.
]]

local geom = require("./geom")
local ports = require("./ports")

local resolve = {}

local function addr(self, address, what)
	local nodeId, portName, err = ports.split(address)
	if not nodeId then
		error(string.format("%s: %s", what, err), 0)
	end
	local node = self.nodes[nodeId]
	if not node then
		error(string.format("%s: no space named %q", what, nodeId), 0)
	end
	local port, canonical = ports.find(node, portName)
	if not port then
		error(string.format("%s: space %q has no port %q; it has %s",
			what, nodeId, portName, table.concat(ports.names(node), ", ")), 0)
	end
	return node, port, canonical
end

function resolve.run(spec)
	assert(spec.anchorId, "the spec has no anchor")
	assert(spec.bounds, "the spec has no envelope; call m:envelope{...} in the first migration")

	local issues = {}
	local function note(level, code, fmt, ...)
		issues[#issues + 1] = { level = level, code = code, text = string.format(fmt, ...) }
	end

	local placed = { [spec.anchorId] = true }
	local mated = {}       -- resolved mate links, in resolution order
	local closers = {}

	-- fixpoint over the mate links, so the order a migration wrote them in does not matter
	local pending = {}
	for _, link in ipairs(spec.links) do
		if link.kind == "mate" then pending[#pending + 1] = link end
	end

	local progress = true
	while progress do
		progress = false
		local still = {}
		for _, link in ipairs(pending) do
			local parentNode, parentPort = addr(spec, link.from, "link from " .. link.from)
			local childNode, childPort, childCanonical = addr(spec, link.to, "link to " .. link.to)
			if placed[parentNode.id] then
				if placed[childNode.id] then
					error(string.format(
						"link %s -> %s closes a loop: %q is already placed. Mark it with m:close so the gap is measured.",
						link.from, link.to, childNode.id), 0)
				end
				local frame, target = ports.mate(parentNode.frame, parentPort, childPort)
				childNode.frame = frame
				placed[childNode.id] = true
				progress = true

				local ok, problems = ports.fits(parentPort, childPort)
				if not ok then
					note("warn", "port_fit", "%s -> %s: %s", link.from, link.to, table.concat(problems, "; "))
				end
				--[[
					Sills, not offsets. A corridor that climbed five studs has an exit
					five up and no step at all, because its floor climbed with it; what
					makes a step is one opening's threshold sitting above the other's.
				]]
				local step = math.abs((parentPort.sill or 0) - (childPort.sill or 0))
				if step > 0.01 then
					note("warn", "sill_step", "%s -> %s: a %.2f stud step over the threshold",
						link.from, link.to, step)
				end

				mated[#mated + 1] = {
					link = link,
					from = parentNode.id, fromPort = parentPort.name,
					to = childNode.id, toPort = childCanonical,
					at = target.pos,
				}
			else
				still[#still + 1] = link
			end
		end
		pending = still
	end

	if #pending > 0 then
		local names = {}
		for _, link in ipairs(pending) do
			names[#names + 1] = link.to .. " (from " .. link.from .. ")"
		end
		error("nothing reaches these spaces, so they have no frame: " .. table.concat(names, ", "), 0)
	end

	for _, id in ipairs(spec.order) do
		if not placed[id] then
			error(string.format("space %q is in the spec but no link places it", id), 0)
		end
	end

	--[[
		Closing links. The gap is three numbers because a loop can fail to close in
		three ways and the fix differs: a span mismatch is a run length to change, a
		facing mismatch is a turn to change, and a height mismatch is a rise.
	]]
	for _, link in ipairs(spec.links) do
		if link.kind == "close" then
			local aNode, aPort = addr(spec, link.from, "close link " .. link.from)
			local bNode, bPort = addr(spec, link.to, "close link " .. link.to)
			local a = ports.toWorld(aNode.frame, aPort)
			local b = ports.toWorld(bNode.frame, bPort)
			local d = geom.sub(b.pos, a.pos)
			local span = math.sqrt(d.x * d.x + d.z * d.z)
			local facing = math.abs(((b.yaw - a.yaw - 180) % 360 + 540) % 360 - 180)
			local rise = math.abs(d.y)

			local record = {
				link = link,
				from = aNode.id, fromPort = aPort.name,
				to = bNode.id, toPort = bPort.name,
				span = span, facing = facing, rise = rise,
				tolerance = link.tolerance,
				closed = span <= link.tolerance and rise <= link.tolerance and facing <= 1,
			}
			closers[#closers + 1] = record
			if not record.closed then
				--[[
					An error, not a warning. A loop that does not close is a hole in the
					map, and the three numbers in the message are the fix: span is a run
					to lengthen, rise is a rise to change, facing is a turn that is off.
				]]
				note("error", "loop_gap",
					"loop %s <-> %s is %.2f studs apart, %.2f off in height and %.1f degrees off square",
					link.from, link.to, span, rise, facing)
			end
		end
	end

	----------------------------------------------------------------
	-- world state: everything below is derived, nothing is decided
	----------------------------------------------------------------

	local spaces, byId = {}, {}
	for _, id in ipairs(spec.order) do
		local node = spec.nodes[id]
		local worldSolids, polys = {}, {}
		for i, s in ipairs(node.solids) do
			worldSolids[i] = geom.solidToWorld(node.frame, s)
			polys[i] = worldSolids[i].poly
		end
		local b = geom.bounds(polys)
		local y0, y1 = math.huge, -math.huge
		for _, s in ipairs(worldSolids) do
			y0 = math.min(y0, s.y0)
			y1 = math.max(y1, s.y1)
		end

		local worldPorts = {}
		for name, port in pairs(node.ports) do
			worldPorts[name] = ports.toWorld(node.frame, port)
		end

		local worldSurfaces
		if node.surfaces then
			worldSurfaces = {}
			for name, surface in pairs(node.surfaces) do
				worldSurfaces[name] = {
					side = surface.side,
					centre = geom.toWorld(node.frame, surface.centre),
					yaw = geom.wrap(node.frame.yaw + surface.yaw),
					span = surface.span,
					usableWidth = surface.usableWidth,
					usableHeight = surface.usableHeight,
				}
			end
		end

		local space = {
			id = id,
			kind = node.kind,
			half = node.half,
			role = node.role,
			since = node.since,
			shell = node.shell,
			placedBy = node.placedBy,
			frame = { pos = node.frame.pos, yaw = node.frame.yaw },
			bounds = { minX = b.minX, maxX = b.maxX, minZ = b.minZ, maxZ = b.maxZ, minY = y0, maxY = y1 },
			solids = worldSolids,
			ports = worldPorts,
			portAlias = node.portAlias,
			surfaces = worldSurfaces,
			traverse = node.traverse,
			params = node.params,
		}
		spaces[#spaces + 1] = space
		byId[id] = space
	end

	local edges = {}
	for _, m in ipairs(mated) do
		local node = spec.nodes[m.to]
		edges[#edges + 1] = {
			from = m.from, fromPort = m.fromPort,
			to = m.to, toPort = m.toPort,
			kind = "mate", gate = m.link.gate, twoWay = m.link.twoWay,
			at = m.at,
			traverse = node.traverse,
			since = m.link.since,
		}
	end
	for _, c in ipairs(closers) do
		edges[#edges + 1] = {
			from = c.from, fromPort = c.fromPort,
			to = c.to, toPort = c.toPort,
			kind = "close", gate = c.link.gate, twoWay = c.link.twoWay,
			gap = { span = c.span, rise = c.rise, facing = c.facing, closed = c.closed },
			traverse = spec.nodes[c.to].traverse,
			since = c.link.since,
		}
	end

	--[[
		Features resolve against a surface or against the space's own pivot. On a
		surface, +offset is to the right as you stand in the space looking at that
		wall, and height is up from the floor, so "wall = n, offset = -8, height = 4"
		survives the room being widened. The feature faces back into the space.
	]]
	local features = {}
	for _, f in ipairs(spec.features) do
		local node = spec.nodes[f.node]
		local pos, yaw
		if f.wall then
			local _, canonical = ports.find(node, f.wall)
			local surface = node.surfaces and node.surfaces[canonical or f.wall]
			if not surface then
				error(string.format("feature %q wants wall %q on %q, which has no such surface",
					f.id, f.wall, f.node), 0)
			end
			if math.abs(f.offset) + 1 > surface.usableWidth / 2 then
				note("warn", "feature_overhang",
					"feature %q sits %.1f along a wall with %.1f usable either side of centre",
					f.id, math.abs(f.offset), surface.usableWidth / 2)
			end
			local localPos = geom.add(
				geom.add(surface.centre, geom.rotY(geom.v3(f.offset, 0, 0), surface.yaw)),
				geom.v3(0, f.height, 0))
			pos = geom.toWorld(node.frame, localPos)
			yaw = geom.wrap(node.frame.yaw + surface.yaw + 180)
		else
			pos = geom.toWorld(node.frame, geom.add(f.at, geom.v3(0, f.height, 0)))
			yaw = geom.wrap(node.frame.yaw + (f.yaw or 0))
		end
		features[#features + 1] = {
			id = f.id, node = f.node, kind = f.kind, half = f.half,
			wall = f.wall, offset = f.offset, height = f.height,
			needs = f.needs, since = f.since,
			pos = pos, yaw = yaw,
		}
	end

	local seams = {}
	for id, seam in pairs(spec.seams) do
		local node, port, canonical = addr(spec, seam.address, "seam " .. id)
		seams[#seams + 1] = {
			id = id, address = seam.address, node = node.id, port = canonical,
			to = seam.to, note = seam.note, since = seam.since, half = node.half,
			world = ports.toWorld(node.frame, port),
		}
	end
	table.sort(seams, function(a, b) return a.id < b.id end)

	local gates = {}
	for _, gate in pairs(spec.gates) do
		gates[#gates + 1] = gate
	end
	table.sort(gates, function(a, b) return a.id < b.id end)

	return {
		map = spec.name,
		frame = {
			anchor = spec.anchorId,
			units = "studs",
			axes = { up = "+Y", forward = "-Z", right = "+X" },
			bearing = "0 = forward, + = clockwise from above",
		},
		bounds = spec.bounds,
		spaces = spaces,
		byId = byId,
		edges = edges,
		gates = gates,
		features = features,
		seams = seams,
		closers = closers,
		issues = issues,
	}
end

return resolve
