--[[
	The rebuild. Runs a map's migrations in order against a fresh spec, resolves
	every frame from the anchor, validates, and writes the two artifacts.

	It is the whole point of the arrangement that this is not interactive and not
	clever. It replays a sequence. Running it twice on an unchanged sequence
	produces byte-identical output, and running it after an edit produces a diff
	that shows exactly what the edit moved.

	ON FAILURE IT WRITES NOTHING. A resolved state that did not pass the
	validators has no business on disk, because the Studio artifact is generated
	from it and a build nobody validated is worse than no build: it looks right
	until you walk it.

	This file has no filesystem access, because the Luau interpreter has none. It
	prints a sectioned stream and rebuild.sh does the writing, the hashing and the
	one piece of text assembly that turns the resolved state plus the emitter into
	the script Studio runs. Keeping the map logic in Luau and the file handling in
	the shell means the map logic can be run and read anywhere.
]]

local maps = require("../maps")
local Spec = require("../builder/spec")
local resolve = require("../builder/resolve")
local validate = require("../builder/validate")
local export = require("../builder/export")

local requested = select("#", ...) > 0 and select(1, ...) or nil
local name = requested or maps.default
local manifest = maps[name]
if type(manifest) ~= "table" or not manifest.migrations then
	error(string.format("no map named %q; maps/init.luau registers the ones there are", tostring(name)), 0)
end

local out = {}
local function say(fmt, ...)
	out[#out + 1] = select("#", ...) > 0 and string.format(fmt, ...) or fmt
end

say("map          %s", manifest.map)
say("phase        %d", manifest.phase or 0)
say("migrations   %d", #manifest.migrations)
say("")

----------------------------------------------------------------
-- replay
----------------------------------------------------------------

local spec = Spec.new(manifest.map)
local sequence = {}

for i, entry in ipairs(manifest.migrations) do
	if type(entry.run) ~= "function" then
		error(string.format("migration %d (%s) does not return a function", i, tostring(entry.file)), 0)
	end
	spec:beginMigration(entry.file)
	local before = #spec.order
	entry.run(spec)
	sequence[i] = {
		index = i,
		file = entry.file,
		sha256 = entry.sha256 ~= "" and entry.sha256 or nil,
		spacesAdded = #spec.order - before,
	}
	say("  %02d  %-34s %d space%s", i, entry.file,
		sequence[i].spacesAdded, sequence[i].spacesAdded == 1 and "" or "s")
end
spec:beginMigration("(resolved)")
say("")

----------------------------------------------------------------
-- resolve and check
----------------------------------------------------------------

local resolved = resolve.run(spec)
local report = validate(resolved)

say("spaces %d   links %d   gates %d   features %d   seams %d",
	#resolved.spaces, #resolved.edges, #resolved.gates, #resolved.features, #resolved.seams)

local b = resolved.bounds
say("envelope   x %.0f..%.0f   z %.0f..%.0f   y %.0f..%.0f   margin %.0f",
	b.minX, b.maxX, b.minZ, b.maxZ, b.floor, b.ceiling, b.margin)
say("")

--[[
	The tier table is the useful output of a passing run. "ok" says nothing; the
	order the map's objectives come in is what you came to check, and it is what
	tells you whether the lightning bow really does land around the first Panzer.
]]
say("reach order, from the anchor:")
local tiers = {}
for _, space in ipairs(resolved.spaces) do
	local t = report.walk.tier[space.id]
	tiers[#tiers + 1] = { id = space.id, tier = t, half = space.half, role = space.role, kind = space.kind }
end
table.sort(tiers, function(x, y)
	if (x.tier or 99) ~= (y.tier or 99) then return (x.tier or 99) < (y.tier or 99) end
	return x.id < y.id
end)
for _, row in ipairs(tiers) do
	say("  tier %-3s %-18s %-9s %-10s %s",
		tostring(row.tier or "-"), row.id, row.kind, row.half, row.role or "")
end

if #resolved.gates > 0 then
	say("")
	say("gates:")
	for _, gate in ipairs(resolved.gates) do
		say("  tier %-3s %-14s %-10s worked in %s%s",
			tostring(report.walk.gateTier[gate.id] or "never"), gate.id, gate.kind,
			tostring(gate.at),
			#gate.needs > 0 and ("  needs " .. table.concat(gate.needs, ", ")) or "")
	end
end

if #resolved.closers > 0 then
	say("")
	say("closing links:")
	for _, c in ipairs(resolved.closers) do
		say("  %-30s span %.4f   rise %.4f   facing %.2f deg   %s",
			c.from .. "." .. c.fromPort .. " -> " .. c.to .. "." .. c.toPort,
			c.span, c.rise, c.facing, c.closed and "closed" or "OPEN")
	end
end

if #resolved.seams > 0 then
	say("")
	say("seams held open:")
	for _, seam in ipairs(resolved.seams) do
		say("  %-24s %-22s for %s", seam.id, seam.address, seam.to)
	end
end

say("")
if #report.findings == 0 then
	say("no findings.")
else
	say("findings: %d error%s, %d warning%s",
		report.errors, report.errors == 1 and "" or "s",
		report.warnings, report.warnings == 1 and "" or "s")
	local order = { error = 1, warn = 2 }
	table.sort(report.findings, function(x, y)
		if order[x.level] ~= order[y.level] then return order[x.level] < order[y.level] end
		if x.check ~= y.check then return x.check < y.check end
		return x.text < y.text
	end)
	for _, f in ipairs(report.findings) do
		say("  %-5s %-12s %-18s %s", f.level, f.check, f.code, f.text)
	end
end

----------------------------------------------------------------
-- the stream rebuild.sh reads
----------------------------------------------------------------

print(table.concat(out, "\n"))
print("--8<-- status " .. (report.ok and "ok" or "fail"))

if report.ok then
	local projected = export.project(resolved, {
		sequence = sequence,
		progression = {
			tier = report.walk.tier,
			gateTier = report.walk.gateTier,
			rounds = report.walk.rounds,
		},
	})
	print("--8<-- json")
	print(export.json(projected))
	print("--8<-- lua")
	print(export.lua(projected))
end
print("--8<-- end")
