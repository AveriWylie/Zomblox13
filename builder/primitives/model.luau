--[[
	A space the layout pass only knows the outside of: a box, a name, and the
	ports the caller declares on it. This is how a hand-built or baked asset joins
	the sequence without the sequence pretending to generate it, and it is the
	reason the primitive library is not the ceiling. Without it every room ends up
	the same octagon.

	The contract is the box and the ports and nothing else. Remodel what sits
	behind the name and the rebuild stays valid as long as the box and the ports
	still hold. The castle's hero pieces get built by hand; the spec still knows
	where they stop and what they open onto.

	Shell defaults to 0: a hand-built model owns its own detail, so reserving a
	band around it would only push its neighbours away for no reason.
]]

local geom = require("../geom")
local ports = require("../ports")
local agent = require("../agent")

local function build(opt)
	local size = opt.size or geom.v3(20, 16, 20)
	local shell = opt.shell or 0
	local out = {}

	for _, p in ipairs(opt.ports or {}) do
		assert(p.name, "a model port needs a name")
		out[p.name] = ports.port(
			p.name,
			p.offset or geom.v3(0, 0, 0),
			p.yaw or 0,
			p.width or agent.MIN_WIDTH,
			p.height or agent.MIN_CLEARANCE,
			p.sill or 0)
	end

	return {
		kind = "model",
		shell = shell,
		params = { asset = opt.asset or opt.name, size = size, placeholder = opt.asset == nil },
		--[[
			Origin at the base centre, so a model's pivot is where it meets the floor
			and the resolved frame reads the same as every other space's.
		]]
		solids = opt.solids or { geom.solid(geom.rect(size.x, size.z), 0, size.y) },
		ports = out,
		surfaces = opt.surfaces,
		traverse = opt.traverse or
			{ length = 0, minWidth = math.huge, clearance = size.y, maxSlope = 0 },
	}
end

return build
