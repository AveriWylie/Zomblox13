--[[
	Geometry for the layout pass. Yaw only: every space sits level and turns about
	Y, and vertical travel is carried by a port's y offset instead of a pitched
	frame. That keeps overlap and clearance as 2D convex tests plus a height
	interval, which is cheap, exact, and the same answer every run.

	FORWARD is -Z, matching Roblox's LookVector, and rotY matches
	CFrame.Angles(0, rad(yaw), 0) column for column. The emitter leans on that: a
	frame resolved here and a CFrame built there describe the same place.
]]

local geom = {}

local cos, sin, rad, sqrt = math.cos, math.sin, math.rad, math.sqrt

geom.EPS = 1e-6

function geom.v3(x, y, z)
	return { x = x or 0, y = y or 0, z = z or 0 }
end

function geom.add(a, b)
	return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
end

function geom.sub(a, b)
	return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

function geom.scale(a, k)
	return { x = a.x * k, y = a.y * k, z = a.z * k }
end

-- rotation about +Y, degrees, in Roblox's handedness
function geom.rotY(v, yaw)
	local c, s = cos(rad(yaw)), sin(rad(yaw))
	return { x = v.x * c + v.z * s, y = v.y, z = -v.x * s + v.z * c }
end

-- a frame is a position and a yaw; no pitch, no roll, nothing to accumulate error in
function geom.frame(pos, yaw)
	return { pos = pos, yaw = geom.wrap(yaw or 0) }
end

-- degrees into [0, 360), so two frames that face the same way compare equal
function geom.wrap(deg)
	local d = deg % 360
	if d < 0 then d = d + 360 end
	if d > 360 - geom.EPS then d = 0 end
	return d
end

-- local point into world, through a frame
function geom.toWorld(frame, localPos)
	return geom.add(frame.pos, geom.rotY(localPos, frame.yaw))
end

geom.FORWARD = geom.v3(0, 0, -1)

-- the unit vector a port of this yaw points along
function geom.facing(yaw)
	return geom.rotY(geom.FORWARD, yaw)
end

----------------------------------------------------------------------
-- 2D, in the XZ plane. Footprints are convex polygons wound either way;
-- every test below is wind-agnostic so a primitive can list corners in
-- whatever order reads best in its own file.
----------------------------------------------------------------------

function geom.v2(x, z)
	return { x = x or 0, z = z or 0 }
end

function geom.flat(v)
	return { x = v.x, z = v.z }
end

-- a footprint carried through a frame, so solids can be compared in world space
function geom.polyToWorld(frame, poly)
	local out = {}
	for i, p in ipairs(poly) do
		local w = geom.toWorld(frame, geom.v3(p.x, 0, p.z))
		out[i] = { x = w.x, z = w.z }
	end
	return out
end

local function axes(poly)
	local out = {}
	for i = 1, #poly do
		local a, b = poly[i], poly[(i % #poly) + 1]
		local ex, ez = b.x - a.x, b.z - a.z
		local len = sqrt(ex * ex + ez * ez)
		if len > geom.EPS then
			out[#out + 1] = { x = -ez / len, z = ex / len }   -- edge normal, unit
		end
	end
	return out
end

local function project(poly, axis)
	local lo, hi = math.huge, -math.huge
	for _, p in ipairs(poly) do
		local d = p.x * axis.x + p.z * axis.z
		if d < lo then lo = d end
		if d > hi then hi = d end
	end
	return lo, hi
end

--[[
	Separating-axis overlap with a slack term. Returns false as soon as one axis
	separates the two, and otherwise the smallest overlap found, which is the
	number worth reporting: it says how far a space has to move to come clear.

	slack > 0 shrinks both shapes, so shapes that merely share a face read as
	clear. slack < 0 grows them, which is how the clearance check asks whether
	two spaces are at least that far apart.

	It returns two values either way, false and 0 on a miss, so the depth is
	always a number. Returning one value on a miss and two on a hit reads fine and
	leaves every caller holding a value the checker cannot prove is not nil.
]]
function geom.polyOverlap(a, b, slack)
	slack = slack or 0
	local least = math.huge
	for _, set in ipairs({ axes(a), axes(b) }) do
		for _, axis in ipairs(set) do
			local alo, ahi = project(a, axis)
			local blo, bhi = project(b, axis)
			local depth = math.min(ahi, bhi) - math.max(alo, blo) - slack
			if depth <= 0 then
				return false, 0
			end
			if depth < least then least = depth end
		end
	end
	return true, least
end

-- height intervals, with the same slack convention
function geom.spanOverlap(a0, a1, b0, b1, slack)
	slack = slack or 0
	local depth = math.min(a1, b1) - math.max(a0, b0) - slack
	if depth <= 0 then
		return false, 0
	end
	return true, depth
end

--[[
	A solid is one convex footprint and the height band above it. A space is a
	list of solids rather than a single box, because a bent corridor is two legs
	and a stair is a run with headroom, and pretending either is one box is what
	makes a greybox pass its own overlap check and still be wrong in Studio.
]]
function geom.solid(poly, y0, y1)
	return { poly = poly, y0 = y0, y1 = y1 }
end

function geom.solidToWorld(frame, s)
	return {
		poly = geom.polyToWorld(frame, s.poly),
		y0 = s.y0 + frame.pos.y,
		y1 = s.y1 + frame.pos.y,
	}
end

function geom.solidsOverlap(sa, sb, slack)
	local spanHit, spanDepth = geom.spanOverlap(sa.y0, sa.y1, sb.y0, sb.y1, slack)
	if not spanHit then
		return false, 0
	end
	local polyHit, polyDepth = geom.polyOverlap(sa.poly, sb.poly, slack)
	if not polyHit then
		return false, 0
	end
	return true, math.min(spanDepth, polyDepth)
end

-- rectangle footprint centred on the frame origin, the shape most primitives want
function geom.rect(width, length)
	local hw, hl = width / 2, length / 2
	return { geom.v2(-hw, -hl), geom.v2(hw, -hl), geom.v2(hw, hl), geom.v2(-hw, hl) }
end

--[[
	Regular n-gon turned so SIDE 1 faces +X, not so corner 1 sits there. Sides are
	what ports and walls attach to, and a polygon whose sides face the axes hands
	every compass name an unambiguous side: an octagon gets all eight, a square
	gets e, s, w, n in that order.

	Turned the other way, every side of an octagon faces exactly between two
	compass points and the aliasing is a coin toss, which is worse than useless.

	radius is to the corners, so the distance to a wall is radius * cos(pi/n).
]]
function geom.ngon(sides, radius)
	local poly = {}
	local half = 180 / sides
	for i = 1, sides do
		local a = rad((i - 1) * 360 / sides - half)
		poly[i] = geom.v2(cos(a) * radius, -sin(a) * radius)
	end
	return poly
end

function geom.bounds(polys)
	local b = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for _, poly in ipairs(polys) do
		for _, p in ipairs(poly) do
			if p.x < b.minX then b.minX = p.x end
			if p.x > b.maxX then b.maxX = p.x end
			if p.z < b.minZ then b.minZ = p.z end
			if p.z > b.maxZ then b.maxZ = p.z end
		end
	end
	return b
end

local function segDist(p, q, r, s)
	-- closest approach of two segments, used only once the two are known apart
	local function pointSeg(pt, a, b)
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		local t = 0
		if len2 > geom.EPS then
			t = ((pt.x - a.x) * dx + (pt.z - a.z) * dz) / len2
			t = math.max(0, math.min(1, t))
		end
		local cx, cz = a.x + dx * t - pt.x, a.z + dz * t - pt.z
		return sqrt(cx * cx + cz * cz)
	end
	return math.min(pointSeg(p, r, s), pointSeg(q, r, s), pointSeg(r, p, q), pointSeg(s, p, q))
end

-- gap between two convex footprints; 0 once they touch or cross
function geom.polyGap(a, b)
	if geom.polyOverlap(a, b, 0) then
		return 0
	end
	local best = math.huge
	for i = 1, #a do
		local a1, a2 = a[i], a[(i % #a) + 1]
		for j = 1, #b do
			local b1, b2 = b[j], b[(j % #b) + 1]
			local d = segDist(a1, a2, b1, b2)
			if d < best then best = d end
		end
	end
	return best
end

-- the yaw whose facing() is this XZ direction; the inverse of geom.facing
function geom.yawOf(dir)
	local deg = math.deg(math.atan2(-dir.x, -dir.z))
	return geom.wrap(deg)
end

-- midpoint of side i of a footprint, and the outward unit normal there
function geom.side(poly, i, centroid)
	local a, b = poly[i], poly[(i % #poly) + 1]
	local mid = geom.v2((a.x + b.x) / 2, (a.z + b.z) / 2)
	local ex, ez = b.x - a.x, b.z - a.z
	local len = sqrt(ex * ex + ez * ez)
	local n = geom.v2(-ez / len, ex / len)
	-- the edge normal has two signs; take the one pointing away from the middle
	if (mid.x - centroid.x) * n.x + (mid.z - centroid.z) * n.z < 0 then
		n = geom.v2(-n.x, -n.z)
	end
	return mid, n, sqrt(ex * ex + ez * ez)
end

function geom.centroid(poly)
	local x, z = 0, 0
	for _, p in ipairs(poly) do
		x, z = x + p.x, z + p.z
	end
	return geom.v2(x / #poly, z / #poly)
end

-- a footprint moved and turned without a full frame, for primitives built in legs
function geom.polyPlaced(poly, cx, cz, yaw)
	return geom.polyToWorld(geom.frame(geom.v3(cx, 0, cz), yaw), poly)
end

return geom
