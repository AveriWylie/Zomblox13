--[[
	Stairs or a ramp: the primitive that moves a player a storey, and it does it
	through port "top" sitting at y = rise rather than by pitching the frame.
	Everything downstream of a stair is still a level space, just higher up, which
	is what keeps the whole resolve pass yaw-only and exact.

	A corridor with a rise does the same job more gently; stairs are for the
	castle's towers, where the flight is steep and turns back on itself. turn
	works as it does on a corridor, degrees clockwise looking down, and splits the
	run into two legs about a landing.

	The solid claims floor to headroom above the landing across the whole run,
	which is deliberately generous. A space passing under a stair with less than
	that is a space you crack your head in, and it is far cheaper to catch here
	than after the trim goes on.
]]

local geom = require("../geom")
local ports = require("../ports")
local agent = require("../agent")

local function build(opt)
	local rise = opt.rise or 12
	local run = opt.run or 18
	local width = opt.width or 8
	local head = opt.headroom or agent.MIN_CLEARANCE + 3
	local turn = geom.wrap(opt.turn and -opt.turn or 0)
	local shell = opt.shell or agent.DEFAULT_SHELL
	local ramp = opt.ramp == true
	local stepRise = opt.stepRise or 1
	local steps = ramp and 0 or (opt.steps or math.max(2, math.floor(rise / stepRise + 0.5)))

	local legA, legB
	if turn == 0 then
		legA, legB = run, 0
	else
		legA = opt.legA or run / 2
		legB = opt.legB or run / 2
	end

	-- the landing takes its share of the rise in proportion to its share of the run
	local landingRise = legB > 0 and rise * (legA / (legA + legB)) or rise
	local solids = {}
	solids[1] = geom.solid(
		geom.polyPlaced(geom.rect(width, legA), 0, -legA / 2, 0), 0, landingRise + head)

	local mouth = geom.v3(0, landingRise, -legA)
	if legB > 0 then
		local dir = geom.facing(turn)
		local mid = geom.add(mouth, geom.scale(dir, legB / 2))
		solids[2] = geom.solid(
			geom.polyPlaced(geom.rect(width, legB), mid.x, mid.z, turn), landingRise, rise + head)
		mouth = geom.add(geom.add(mouth, geom.scale(dir, legB)), geom.v3(0, rise - landingRise, 0))
	end

	local slope = math.deg(math.atan2(rise, run))

	return {
		kind = ramp and "ramp" or "stairs",
		shell = shell,
		params = {
			rise = rise, run = run, width = width, headroom = head, turn = turn,
			legA = legA, legB = legB, steps = steps, landingRise = landingRise,
		},
		solids = solids,
		ports = {
			bottom = ports.port("bottom", geom.v3(0, 0, 0), 180, width, head),
			top = ports.port("top", geom.v3(mouth.x, mouth.y, mouth.z), turn, width, head),
		},
		--[[
			A stair's slope is reported but not failed on: a staircase is steps, and
			pathfinding climbs steps it would refuse as a slope. A ramp is failed on,
			because a ramp really is a slope.
		]]
		traverse = {
			length = math.sqrt(run * run + rise * rise),
			minWidth = width,
			clearance = head,
			maxSlope = ramp and slope or 0,
			stepped = not ramp,
		},
	}
end

return build
