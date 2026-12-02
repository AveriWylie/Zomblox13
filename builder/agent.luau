--[[
	The two volumes every space carries, and the numbers that size them.

	WALKABLE ENVELOPE is the space players and zombies need: the primitive's own
	solids. DETAIL SHELL is a band outside the envelope reserved for barriers,
	trim, pillars and debris. Detail may go anywhere in the shell and never in the
	envelope.

	This is the rough-opening principle: frame the opening oversize and the jamb
	and trim fit without recutting the wall. Phase 5 adds the finer geometry, and
	it only stays cheap if phase 0 guaranteed the room for it. A validator that
	enforces the shell now is worth more than a careful hand later.

	AGENT is the pathfinding agent the envelope has to clear, plus a margin.
	Radius 2 and height 5 are the numbers the zombie and player agents use, so a
	corridor narrower than 2 * (radius + margin) is a corridor pathfinding will
	refuse even though it looks walkable in Studio.
]]

local agent = {}

agent.RADIUS = 2
agent.HEIGHT = 5

-- margin on top of the agent, so a corridor at the minimum is tight rather than impassable
agent.MARGIN_SIDE = 1
agent.MARGIN_HEAD = 2

-- the narrowest and lowest a walkable space may be
agent.MIN_WIDTH = (agent.RADIUS + agent.MARGIN_SIDE) * 2      -- 6
agent.MIN_CLEARANCE = agent.HEIGHT + agent.MARGIN_HEAD        -- 7

-- steeper than this and the agent walks it as a wall, so a sloped run has to stay under it
agent.MAX_SLOPE_DEG = 35

-- the shell a space gets when it does not name one; 0 for hand-built models, which own their detail
agent.DEFAULT_SHELL = 2

return agent
