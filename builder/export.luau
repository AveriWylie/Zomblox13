--[[
	The resolved state, written out two ways: JSON for git and for the next edit,
	and a Lua literal for the Studio artifact.

	Both are DETERMINISTIC, which here means byte-identical for an unchanged spec.
	Keys come out sorted, numbers come out rounded to four decimals and printed
	the one way, and nothing is serialised straight off an internal table. That
	matters more than it sounds: a resolved state that reorders itself between
	runs makes every diff unreadable, and an unreadable diff is the same as no
	record at all. The whole point of committing the resolved state is being able
	to see that widening one room moved three corridors and nothing else.

	The projection below is explicit rather than a dump. Internals stay internal,
	so adding a field to a node does not silently change the committed artifact,
	and the artifact can be read as the documented world state it is meant to be.
]]

local export = {}

local DP = 10000   -- four decimal places, which is far finer than a stud matters

local function num(v)
	if v == nil then return nil end
	if v ~= v then error("a number came out NaN; the spec has a divide by zero in it") end
	if v == math.huge then return "Infinity" end
	if v == -math.huge then return "-Infinity" end
	local rounded = math.floor(v * DP + 0.5) / DP
	if rounded == 0 then rounded = 0 end   -- so -0 never reaches the file
	return rounded
end

local function fmt(v)
	local text = string.format("%.4f", v)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	if text == "-0" then text = "0" end
	return text
end

local function sortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	return keys
end

local function isArray(t)
	return #t > 0 or next(t) == nil
end

local function escape(s)
	s = string.gsub(s, "\\", "\\\\")
	s = string.gsub(s, '"', '\\"')
	s = string.gsub(s, "\n", "\\n")
	s = string.gsub(s, "\t", "\\t")
	s = string.gsub(s, "\r", "\\r")
	return s
end

local function encode(value, indent, lua)
	local pad = string.rep("\t", indent)
	local inner = string.rep("\t", indent + 1)
	local t = type(value)

	if value == nil then
		return lua and "nil" or "null"
	elseif t == "boolean" then
		return tostring(value)
	elseif t == "number" then
		local n = num(value)
		if type(n) == "string" then
			-- JSON has no infinity; Lua does, and the Studio side reads it back as one
			return lua and (n == "Infinity" and "math.huge" or "-math.huge") or ('"' .. n .. '"')
		end
		return fmt(n)
	elseif t == "string" then
		return '"' .. escape(value) .. '"'
	elseif t == "table" then
		if isArray(value) then
			if #value == 0 then return lua and "{}" or "[]" end
			local parts = {}
			for i, v in ipairs(value) do
				parts[i] = inner .. encode(v, indent + 1, lua)
			end
			local open, close = lua and "{" or "[", lua and "}" or "]"
			return open .. "\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. close
		end
		local keys = sortedKeys(value)
		if #keys == 0 then return "{}" end
		local parts = {}
		for i, k in ipairs(keys) do
			local name = lua and ("[" .. '"' .. escape(tostring(k)) .. '"' .. "]") or ('"' .. escape(tostring(k)) .. '"')
			parts[i] = inner .. name .. (lua and " = " or ": ") .. encode(value[k], indent + 1, lua)
		end
		return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
	end
	error("cannot serialise a " .. t)
end

function export.json(value)
	return encode(value, 0, false) .. "\n"
end

function export.lua(value)
	return encode(value, 0, true)
end

----------------------------------------------------------------------
-- the projection: what the committed world state actually contains
----------------------------------------------------------------------

local function v3(v)
	return { x = v.x, y = v.y, z = v.z }
end

local function poly(p)
	local out = {}
	for i, c in ipairs(p) do out[i] = { x = c.x, z = c.z } end
	return out
end

function export.project(resolved, meta)
	local spaces = {}
	for i, space in ipairs(resolved.spaces) do
		local solids = {}
		for j, s in ipairs(space.solids) do
			solids[j] = { poly = poly(s.poly), y0 = s.y0, y1 = s.y1 }
		end

		local portsOut = {}
		for name, port in pairs(space.ports) do
			portsOut[name] = {
				pos = v3(port.pos), yaw = port.yaw,
				width = port.width, height = port.height,
			}
		end

		local surfacesOut
		if space.surfaces then
			surfacesOut = {}
			for name, surface in pairs(space.surfaces) do
				surfacesOut[name] = {
					side = surface.side, centre = v3(surface.centre), yaw = surface.yaw,
					span = surface.span,
					usableWidth = surface.usableWidth, usableHeight = surface.usableHeight,
				}
			end
		end

		--[[
			params goes out as-is for the emitter's benefit: it is the only thing that
			knows how to turn a space back into geometry, and it reads width, height,
			chamfer, rise, steps and the footprint from here.
		]]
		local params = {}
		for k, v in pairs(space.params or {}) do
			if k == "poly" then
				params.poly = poly(v)
			elseif k == "centroid" then
				params.centroid = { x = v.x, z = v.z }
			elseif k == "path" or k == "legs" then
				params[k] = nil   -- the path is a build-time input, not world state
			elseif type(v) ~= "function" then
				params[k] = v
			end
		end

		spaces[i] = {
			id = space.id, kind = space.kind, half = space.half, role = space.role,
			since = space.since, shell = space.shell, placedBy = space.placedBy,
			frame = { pos = v3(space.frame.pos), yaw = space.frame.yaw },
			bounds = space.bounds,
			solids = solids,
			ports = portsOut,
			portAlias = space.portAlias,
			surfaces = surfacesOut,
			traverse = space.traverse,
			params = params,
		}
	end

	local edges = {}
	for i, edge in ipairs(resolved.edges) do
		edges[i] = {
			from = edge.from, fromPort = edge.fromPort,
			to = edge.to, toPort = edge.toPort,
			kind = edge.kind, gate = edge.gate, twoWay = edge.twoWay,
			since = edge.since, gap = edge.gap,
			traverse = edge.traverse,
		}
	end

	local gates = {}
	for i, gate in ipairs(resolved.gates) do
		gates[i] = {
			id = gate.id, kind = gate.kind, at = gate.at, needs = gate.needs,
			needsNodes = gate.needsNodes, cost = gate.cost, label = gate.label,
			since = gate.since,
		}
	end

	local features = {}
	for i, f in ipairs(resolved.features) do
		features[i] = {
			id = f.id, node = f.node, kind = f.kind, half = f.half,
			wall = f.wall, offset = f.offset, height = f.height,
			needs = f.needs, since = f.since,
			pos = v3(f.pos), yaw = f.yaw,
		}
	end

	local seams = {}
	for i, s in ipairs(resolved.seams) do
		seams[i] = {
			id = s.id, address = s.address, node = s.node, port = s.port,
			to = s.to, note = s.note, since = s.since, half = s.half,
			pos = v3(s.world.pos), yaw = s.world.yaw,
			width = s.world.width, height = s.world.height,
		}
	end

	return {
		map = resolved.map,
		frame = resolved.frame,
		bounds = resolved.bounds,
		sequence = meta and meta.sequence,
		spaces = spaces,
		edges = edges,
		gates = gates,
		features = features,
		seams = seams,
		progression = meta and meta.progression,
	}
end

return export
