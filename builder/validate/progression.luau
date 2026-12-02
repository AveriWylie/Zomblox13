--[[
	Progression: the lock-and-key check. Three dragons, three generators, power
	behind both sets, PaP behind power, debris doors in between. Written down as
	gates and gated links, that is a graph, and the question "is every gate
	reachable before it is needed" is a fixpoint over it.

	The walk starts in the anchor with nothing open and repeats two moves until
	neither changes anything:

	  open a gate   if the space you work it in is reachable, and every gate and
	                space it needs is already satisfied
	  cross a link  if either end is reachable and the link is ungated or its gate
	                is open

	What survives to the end as unreachable or unopened is a real fault, and the
	reason is always one of the needs that never came true. The classic one is a
	gate whose own objective sits behind itself, which is called out by name
	because it is easy to write and impossible to see by reading the spec.

	The TIER each thing lands in is the round of the walk that reached it. It is
	not a round number in the game, but it orders the map's objectives, which is
	what you want when checking that the lightning bow really does come up around
	the first Panzer and the staffs really do come after.
]]

local function listUnmet(gate, reachable, opened)
	local unmet = {}
	if gate.at and not reachable[gate.at] then
		unmet[#unmet + 1] = string.format("its own space %q is not reachable", gate.at)
	end
	for _, need in ipairs(gate.needs) do
		if not opened[need] then
			unmet[#unmet + 1] = string.format("gate %q is not open", need)
		end
	end
	for _, need in ipairs(gate.needsNodes) do
		if not reachable[need] then
			unmet[#unmet + 1] = string.format("space %q is not reachable", need)
		end
	end
	return unmet
end

return function(resolved)
	local findings = {}
	local function fail(level, code, fmt, ...)
		findings[#findings + 1] = { level = level, code = code, text = string.format(fmt, ...) }
	end

	local gates = {}
	for _, gate in ipairs(resolved.gates) do
		gates[gate.id] = gate
	end

	-- a gated link naming a gate nobody declared would silently become a wall
	for _, edge in ipairs(resolved.edges) do
		if edge.gate and not gates[edge.gate] then
			fail("error", "unknown_gate",
				"the link %s -> %s is gated by %q, which no migration declares",
				edge.from, edge.to, edge.gate)
		end
	end

	local anchor = resolved.frame.anchor
	local reachable = { [anchor] = true }
	local tier = { [anchor] = 0 }
	local opened, gateTier = {}, {}
	local round = 0

	while true do
		round = round + 1
		local moved = false

		for _, gate in ipairs(resolved.gates) do
			if not opened[gate.id] and #listUnmet(gate, reachable, opened) == 0 then
				opened[gate.id] = true
				gateTier[gate.id] = round
				moved = true
			end
		end

		for _, edge in ipairs(resolved.edges) do
			if not edge.gate or opened[edge.gate] then
				local a, b = reachable[edge.from], reachable[edge.to]
				if a and not b then
					reachable[edge.to] = true
					tier[edge.to] = round
					moved = true
				elseif b and not a and edge.twoWay ~= false then
					reachable[edge.from] = true
					tier[edge.from] = round
					moved = true
				end
			end
		end

		if not moved then break end
	end

	for _, space in ipairs(resolved.spaces) do
		if not reachable[space.id] then
			local blockers = {}
			for _, edge in ipairs(resolved.edges) do
				if edge.to == space.id or edge.from == space.id then
					local other = edge.to == space.id and edge.from or edge.to
					blockers[#blockers + 1] = string.format("%s behind gate %q",
						other, tostring(edge.gate))
				end
			end
			fail("error", "unreachable",
				"%s can never be entered; its only ways in are %s",
				space.id, #blockers > 0 and table.concat(blockers, " and ") or "nothing at all")
		end
	end

	for _, gate in ipairs(resolved.gates) do
		if not opened[gate.id] then
			local unmet = listUnmet(gate, reachable, opened)
			--[[
				The self-lock: the gate's own objective is in a space that only this
				gate opens. Worth its own wording because the fixpoint reports it the
				same way as any other dead need, and the fix is completely different.
			]]
			local selfLocked = false
			if gate.at and not reachable[gate.at] then
				for _, edge in ipairs(resolved.edges) do
					if edge.gate == gate.id and (edge.to == gate.at or edge.from == gate.at) then
						selfLocked = true
					end
				end
			end
			if selfLocked then
				fail("error", "self_locked",
					"gate %q is worked in %s, and %s is only opened by %q; it locks itself",
					gate.id, gate.at, gate.at, gate.id)
			else
				fail("error", "gate_never_opens",
					"gate %q never opens: %s", gate.id, table.concat(unmet, ", and "))
			end
		end
	end

	for _, feature in ipairs(resolved.features) do
		if not reachable[feature.node] then
			fail("error", "feature_unreachable",
				"%s sits in %s, which can never be entered", feature.id, feature.node)
		end
		for _, need in ipairs(feature.needs) do
			if not gates[need] then
				fail("error", "unknown_gate",
					"%s needs gate %q, which no migration declares", feature.id, need)
			elseif not opened[need] then
				fail("error", "feature_gated_out",
					"%s needs gate %q, which never opens", feature.id, need)
			elseif tier[feature.node] and gateTier[need] and tier[feature.node] > gateTier[need] + 0 then
				-- reachable, and only after what it needs; nothing to say
			end
		end
	end

	--[[
		A seam is a port held open for the other half. Mating one within its own
		half spends the breach the trenches were going to come through, and it is
		the sort of thing a later migration does by accident when it needs a wall.
	]]
	local mates = {}
	for _, edge in ipairs(resolved.edges) do
		mates[edge.from .. "." .. edge.fromPort] = edge
		mates[edge.to .. "." .. edge.toPort] = edge
	end
	for _, seam in ipairs(resolved.seams) do
		local used = mates[seam.node .. "." .. seam.port]
		if used then
			local otherId = used.from == seam.node and used.to or used.from
			local other = resolved.byId[otherId]
			if other and other.half == seam.half then
				fail("error", "seam_spent",
					"seam %q on %s is mated to %s, which is in the same half; it was reserved for %s",
					seam.id, seam.address, otherId, seam.to)
			end
		end
	end

	return findings, {
		tier = tier,
		gateTier = gateTier,
		reachable = reachable,
		opened = opened,
		rounds = round,
	}
end
