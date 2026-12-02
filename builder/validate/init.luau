--[[
	Runs the three checks and returns one report. Order matters only for reading:
	overlaps first because a space inside another space makes every later number
	meaningless, then clearance, then progression.

	The report carries the progression walk's tiers alongside the findings, since
	the useful thing about a passing run is not the word "ok" but the order the
	map's objectives come in.

	Requires here use @self, which is this init file's own directory. A plain "./x"
	inside an init.luau resolves against the PARENT of that directory, not against
	the directory, so "./x" would look for a sibling of the folder. @self says what
	is meant and does not change if the folder moves.
]]

local overlap = require("@self/overlap")
local envelope = require("@self/envelope")
local progression = require("@self/progression")

return function(resolved)
	local report = { findings = {}, errors = 0, warnings = 0 }

	local function absorb(name, found)
		for _, f in ipairs(found) do
			f.check = name
			report.findings[#report.findings + 1] = f
			if f.level == "error" then
				report.errors = report.errors + 1
			else
				report.warnings = report.warnings + 1
			end
		end
	end

	-- issues the resolver itself raised, chiefly loop gaps and doorway mismatches
	absorb("resolve", resolved.issues)
	absorb("overlap", overlap(resolved))
	absorb("envelope", envelope(resolved))

	local progressionFindings, walk = progression(resolved)
	absorb("progression", progressionFindings)
	report.walk = walk
	report.ok = report.errors == 0

	return report
end
