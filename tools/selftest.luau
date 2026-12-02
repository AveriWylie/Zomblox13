--[[
	Deliberately broken specs, one per check, asserting the check fires.

	A rebuild that reports no findings proves the pipeline ran. It does not prove
	a single validator works, and a validator that silently never fires is worse
	than no validator, because the map gets built on the strength of it. So every
	check gets a probe that must trip it, and every condition that should stop the
	resolve outright gets a probe that must raise.

	    luau tools/selftest.luau

	When a check's wording changes, this is the file that says whether it still
	catches the thing it was written for.
]]

local Spec = require("../builder/spec")
local resolve = require("../builder/resolve")
local validate = require("../builder/validate")
local prim = require("../builder/primitives")

local function env(m, over)
	local opt = { width = 760, depth = 700, floor = -90, ceiling = 260, margin = 30 }
	for k, v in pairs(over or {}) do opt[k] = v end
	m:envelope(opt)
end

local function merged(base, over)
	local out = {}
	for k, v in pairs(base) do out[k] = v end
	for k, v in pairs(over or {}) do out[k] = v end
	return out
end

local function hall(over)
	return prim.corridor(merged({
		width = 10, height = 10, chamfer = 2, path = { { fwd = 30 } },
	}, over))
end

local function room(over)
	return prim.room(merged({
		footprint = "rect", width = 40, length = 30, height = 18,
		shell = 2, doorWidth = 10, doorHeight = 10,
	}, over))
end

-- build a probe spec and collect the codes every check produced
local function codesOf(build)
	local m = Spec.new("probe")
	m:beginMigration("probe")
	build(m)
	local resolved = resolve.run(m)
	local report = validate(resolved)
	local codes = {}
	for _, f in ipairs(report.findings) do
		codes[f.code] = true
	end
	return codes
end

----------------------------------------------------------------
-- checks that must fire
----------------------------------------------------------------

local MUST_FIRE = {
	{ "overlap", "overlap", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		-- out of a's north wall, round two corners, and back over a's own footprint
		m:space("h", hall({ path = {
			{ fwd = 20 }, { turn = 90 }, { fwd = 10 }, { turn = 90 }, { fwd = 5 },
		} }), { mate = "a.n", by = "entry" })
		m:space("b", room(), { mate = "h.exit", by = "n" })
	end },

	{ "out_of_envelope", "out_of_envelope", function(m)
		env(m, { width = 90, depth = 90 })
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("h", hall({ path = { { fwd = 120 } } }), { mate = "a.n", by = "entry" })
	end },

	{ "shell_contested", "shell_contested", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		-- a stub of a corridor, so a and b end up 3 apart while their shells want 4
		m:space("h", hall({ path = { { fwd = 3 } } }), { mate = "a.n", by = "entry" })
		m:space("b", room(), { mate = "h.exit", by = "s" })
	end },

	{ "agent_width", "agent_width", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("h", hall({ width = 4 }), { mate = "a.n", by = "entry" })
	end },

	{ "agent_clearance", "agent_clearance", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("h", hall({ height = 5 }), { mate = "a.n", by = "entry" })
	end },

	{ "agent_slope", "agent_slope", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("r", prim.stairs({ rise = 20, run = 18, width = 9, ramp = true, headroom = 9 }),
			{ mate = "a.n", by = "bottom" })
	end },

	{ "agent_door", "agent_door", function(m)
		env(m)
		m:anchor("a", room({ doorWidth = 4 }), { at = { 0, 0, 0 } })
		m:space("h", hall(), { mate = "a.n", by = "entry" })
	end },

	{ "port_fit", "port_fit", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("h", hall({ width = 16, height = 14 }), { mate = "a.n", by = "entry" })
	end },

	{ "sill_step", "sill_step", function(m)
		env(m)
		m:anchor("a", room({ doorSill = 3 }), { at = { 0, 0, 0 } })
		m:space("h", hall(), { mate = "a.n", by = "entry" })
	end },

	{ "loop_gap", "loop_gap", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("h", hall({ path = {
			{ fwd = 30 }, { turn = 90 }, { fwd = 40 }, { turn = 90 }, { fwd = 37 },
		} }), { mate = "a.n", by = "entry" })
		m:close("h.exit", "a.s", { tolerance = 0.5 })
	end },

	{ "gate_never_opens", "gate_never_opens", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:gate("g", { kind = "door", at = "nowhere" })
		m:space("b", room(), { mate = "a.n", by = "s", gate = "g" })
	end },

	{ "self_locked", "self_locked", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:gate("g", { kind = "dragon", at = "b" })   -- the mouth is in b, and only g opens b
		m:space("b", room(), { mate = "a.n", by = "s", gate = "g" })
	end },

	{ "unknown_gate", "unknown_gate", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("b", room(), { mate = "a.n", by = "s", gate = "ghost" })
	end },

	{ "feature_overhang", "feature_overhang", function(m)
		env(m)
		m:anchor("a", room({ width = 40 }), { at = { 0, 0, 0 } })
		m:feature("a", { id = "far", kind = "perk", wall = "n", offset = 19, height = 3 })
	end },

	{ "seam_spent", "seam_spent", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:seam("breach", "a.n", { to = "trenches" })
		m:space("b", room(), { mate = "a.n", by = "s", half = "castle" })
	end },
}

----------------------------------------------------------------
-- conditions that must stop the resolve outright
----------------------------------------------------------------

local MUST_RAISE = {
	{ "an unmarked link that closes a loop", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("b", room(), { mate = "a.n", by = "s" })
		-- written straight into links, because m:space cannot express it
		m.links[#m.links + 1] =
			{ from = "b.n", to = "a.s", kind = "mate", twoWay = true, since = "probe" }
	end },

	{ "a space nothing places", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		local orphan = room()
		orphan.id = "orphan"
		orphan.half = "castle"
		orphan.since = "probe"
		m.nodes.orphan = orphan
		m.order[#m.order + 1] = "orphan"
	end },

	{ "a coordinate outside the anchor", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("b", room(), { mate = "a.n", by = "s", at = { 10, 0, 0 } })
	end },

	{ "a port that does not exist", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:space("b", room(), { mate = "a.nowhere", by = "s" })
	end },

	{ "two anchors", function(m)
		env(m)
		m:anchor("a", room(), { at = { 0, 0, 0 } })
		m:anchor("b", room(), { at = { 100, 0, 0 } })
	end },
}

----------------------------------------------------------------

local failures = 0

print("checks that must fire")
for _, probe in ipairs(MUST_FIRE) do
	local name, want, build = probe[1], probe[2], probe[3]
	local ok, result = pcall(codesOf, build)
	if not ok then
		print(string.format("  FAIL  %-22s raised instead: %s", name, tostring(result)))
		failures = failures + 1
	elseif result[want] then
		print(string.format("  ok    %-22s %s", name, want))
	else
		local got = {}
		for code in pairs(result) do got[#got + 1] = code end
		table.sort(got)
		print(string.format("  FAIL  %-22s wanted %s, got %s",
			name, want, #got > 0 and table.concat(got, ", ") or "nothing"))
		failures = failures + 1
	end
end

print("")
print("conditions that must stop the resolve")
for _, probe in ipairs(MUST_RAISE) do
	local name, build = probe[1], probe[2]
	local ok, err = pcall(codesOf, build)
	if ok then
		print(string.format("  FAIL  %-38s resolved anyway", name))
		failures = failures + 1
	else
		local first = string.gsub(tostring(err), "\n.*", "")
		print(string.format("  ok    %-38s %s", name, string.sub(first, 1, 78)))
	end
end

print("")
if failures == 0 then
	print(string.format("all %d probes behaved", #MUST_FIRE + #MUST_RAISE))
else
	print(string.format("%d PROBLEM%s", failures, failures == 1 and "" or "S"))
	error("selftest failed", 0)
end
