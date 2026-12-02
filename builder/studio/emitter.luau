--[[
	The Studio side. Takes a resolved state and builds the greybox, and it is the
	only code in the project that touches the Roblox API.

	It requires nothing, because it does not run from the filesystem: the rebuild
	tool inlines this file under a literal copy of the resolved state and writes
	one script you paste into the command bar or hand to execute_luau. So what
	runs in Studio is a committed artifact, and a build cannot be made from a
	spec that did not pass the validators.

	WHAT IT TOUCHES. Everything goes under Workspace.Zomblox13.Layout, which is
	cleared on every run. Workspace.Zomblox13.Detail is created if missing and
	never touched, because phase 5's barriers and trim live there, positioned
	relative to each space's pivot. A rebuild must not cost a day of detailing.

	WHERE THE GEOMETRY SITS. Floors go below the envelope, ceilings above it and
	walls outside it, every one of them in the detail shell. The walkable envelope
	the validators checked is left empty, which is the promise phase 5 is owed.

	Every space is a Model tagged zb13_space with its id, half, role and the
	migration that introduced it as attributes, so phase 6's systems read
	positions and roles out of the world instead of hardcoding names.
]]

return function(resolved)
	local CollectionService = game:GetService("CollectionService")

	local WALL, SLAB = 2, 1       -- wall thickness and floor/ceiling thickness
	local rad = math.rad

	local palette = {
		castle = {
			floor = Color3.fromRGB(104, 112, 124), wall = Color3.fromRGB(122, 132, 146),
			material = Enum.Material.Brick,
		},
		trenches = {
			floor = Color3.fromRGB(92, 78, 60), wall = Color3.fromRGB(112, 92, 66),
			material = Enum.Material.WoodPlanks,
		},
	}
	local SEAM_COLOUR = Color3.fromRGB(176, 96, 72)   -- the breaches the trenches come through

	----------------------------------------------------------------
	-- scaffolding
	----------------------------------------------------------------

	local root = workspace:FindFirstChild("Zomblox13")
	if not root then
		root = Instance.new("Folder")
		root.Name = "Zomblox13"
		root.Parent = workspace
	end

	local old = root:FindFirstChild("Layout")
	if old then old:Destroy() end

	local layout = Instance.new("Folder")
	layout.Name = "Layout"
	layout.Parent = root

	if not root:FindFirstChild("Detail") then
		local detail = Instance.new("Folder")
		detail.Name = "Detail"
		detail.Parent = root
	end

	local function part(parent, name, size, cframe, colour, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cframe
		p.Color = colour
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end

	local function v3(t)
		return Vector3.new(t.x, t.y, t.z)
	end

	local function yawCF(pos, yaw)
		return CFrame.new(pos) * CFrame.Angles(0, rad(yaw), 0)
	end

	--[[
		Recover a rectangle's centre, yaw and dimensions from its four world
		corners. Corridor legs, stair flights and rect rooms all come through as
		four-corner solids, so one reader covers them and the emitter never has to
		re-derive what the resolver already placed.
	]]
	local function rectOf(poly)
		local cx, cz = 0, 0
		for _, c in ipairs(poly) do
			cx, cz = cx + c.x, cz + c.z
		end
		cx, cz = cx / #poly, cz / #poly
		--[[
			geom.rect lists corners from (-w/2, -l/2) clockwise, so edge 1->2 runs
			across the rectangle and edge 1->4 runs along it. The along edge is the
			local +Z axis carried through the frame, and rotY(+Z, yaw) is
			(sin yaw, 0, cos yaw), so the yaw falls straight out of atan2 on it.
		]]
		local a, b, d = poly[1], poly[2], poly[4]
		local across = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		local along = math.sqrt((d.x - a.x) ^ 2 + (d.z - a.z) ^ 2)
		local yaw = math.deg(math.atan2(d.x - a.x, d.z - a.z))
		return { x = cx, z = cz }, yaw, across, along
	end

	local function boundsOf(solids)
		local b = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
		for _, s in ipairs(solids) do
			for _, c in ipairs(s.poly) do
				b.minX = math.min(b.minX, c.x)
				b.maxX = math.max(b.maxX, c.x)
				b.minZ = math.min(b.minZ, c.z)
				b.maxZ = math.max(b.maxZ, c.z)
			end
		end
		return b
	end

	----------------------------------------------------------------
	-- which ports actually carry a door, and which are held for the seam
	----------------------------------------------------------------

	local used, reserved = {}, {}
	for _, edge in ipairs(resolved.edges) do
		used[edge.from .. "." .. edge.fromPort] = true
		used[edge.to .. "." .. edge.toPort] = true
	end
	for _, seam in ipairs(resolved.seams) do
		reserved[seam.node .. "." .. seam.port] = seam.id
	end

	----------------------------------------------------------------
	-- per-kind geometry
	----------------------------------------------------------------

	--[[
		A wall with an opening becomes two jambs and a lintel. The opening is
		centred on the side, as the port is, so the three pieces follow from the
		span and the port width alone. No opening and it is one slab.
	]]
	local function emitWall(model, space, surface, port, colour, material, height)
		local out = surface.yaw
		local centre = v3(surface.centre)
		local push = CFrame.Angles(0, rad(out), 0).LookVector * (WALL / 2)
		local base = centre + push

		local function slab(name, span, alongOffset, y0, y1)
			if span <= 0.01 or y1 - y0 <= 0.01 then return end
			local right = CFrame.Angles(0, rad(out), 0).RightVector
			local pos = base + right * alongOffset + Vector3.new(0, (y0 + y1) / 2, 0)
			part(model, name, Vector3.new(span, y1 - y0, WALL), yawCF(pos, out), colour, material)
		end

		local openWidth = port and used[space.id .. "." .. surface.name] and port.width or 0
		if openWidth <= 0 then
			slab("Wall_" .. surface.name, surface.span, 0, 0, height)
			local seam = reserved[space.id .. "." .. surface.name]
			if seam then
				-- the breach to be: a marker on the wall, not an opening in it
				local flag = part(model, "Seam_" .. seam,
					Vector3.new(math.min(port and port.width or 8, surface.span), 2, WALL + 0.4),
					yawCF(base + Vector3.new(0, 1.2, 0), out), SEAM_COLOUR, Enum.Material.Neon)
				flag.CanCollide = false
				flag:SetAttribute("SeamId", seam)
			end
			return
		end

		local jamb = (surface.span - openWidth) / 2
		slab("Jamb_" .. surface.name .. "_a", jamb, -(openWidth + jamb) / 2, 0, height)
		slab("Jamb_" .. surface.name .. "_b", jamb, (openWidth + jamb) / 2, 0, height)
		slab("Lintel_" .. surface.name, openWidth, 0, port.height, height)
	end

	local function emitRoom(model, space, skin)
		local height = space.params.height
		local b = boundsOf(space.solids)
		local y = space.frame.pos.y

		--[[
			The floor spans the footprint's bounding box rather than the polygon. An
			octagon on a square floor reads as an octagon once its walls are up, and
			the corners that stick out sit under the shell where detail will cover
			them anyway. Walls are exact; the floor only has to be underneath.
		]]
		part(model, "Floor",
			Vector3.new(b.maxX - b.minX, SLAB, b.maxZ - b.minZ),
			CFrame.new((b.minX + b.maxX) / 2, y - SLAB / 2, (b.minZ + b.maxZ) / 2),
			skin.floor, skin.material)
		part(model, "Ceiling",
			Vector3.new(b.maxX - b.minX, SLAB, b.maxZ - b.minZ),
			CFrame.new((b.minX + b.maxX) / 2, y + height + SLAB / 2, (b.minZ + b.maxZ) / 2),
			skin.floor, skin.material)

		for name, surface in pairs(space.surfaces or {}) do
			surface.name = name
			emitWall(model, space, surface, space.ports[name], skin.wall, skin.material, height)
		end
	end

	local function emitCorridor(model, space, skin)
		local height = space.params.height
		local chamfer = space.params.chamfer or 0

		for i, solid in ipairs(space.solids) do
			local centre, yaw, across, along = rectOf(solid.poly)
			local floorY = solid.y0
			-- the solid's top carries headroom for the rise; the ceiling follows the floor
			local lift = solid.y1 - solid.y0 - height

			part(model, "Floor" .. i, Vector3.new(across, SLAB, along),
				CFrame.new(centre.x, floorY - SLAB / 2, centre.z) * CFrame.Angles(0, rad(yaw), 0),
				skin.floor, skin.material)
			part(model, "Ceiling" .. i, Vector3.new(across, SLAB, along),
				CFrame.new(centre.x, floorY + height + lift + SLAB / 2, centre.z) * CFrame.Angles(0, rad(yaw), 0),
				skin.floor, skin.material)

			for _, side in ipairs({ -1, 1 }) do
				local base = CFrame.new(centre.x, floorY, centre.z) * CFrame.Angles(0, rad(yaw), 0)
				local pos = base * Vector3.new(side * (across + WALL) / 2, (height + lift) / 2, 0)
				part(model, "Wall" .. i .. (side < 0 and "L" or "R"),
					Vector3.new(WALL, height + lift, along),
					CFrame.new(pos) * CFrame.Angles(0, rad(yaw), 0), skin.wall, skin.material)

				--[[
					The hex section: a plank at 45 degrees in each of the four corners.
					A rotated box rather than a wedge, because a box's orientation is
					unambiguous and a wedge's is the sort of thing you discover is
					mirrored only after the whole castle is built.
				]]
				if chamfer > 0 then
					for _, atTop in ipairs({ false, true }) do
						local h = atTop and (height + lift - chamfer / 2) or (chamfer / 2)
						local tilt = (side < 0) == atTop and 45 or -45
						local pc = base * Vector3.new(
							side * (across / 2 - chamfer / 2), h, 0)
						part(model, "Chamfer" .. i .. (side < 0 and "L" or "R") .. (atTop and "T" or "B"),
							Vector3.new(chamfer * math.sqrt(2), WALL, along),
							CFrame.new(pc) * CFrame.Angles(0, rad(yaw), 0) * CFrame.Angles(0, 0, rad(tilt)),
							skin.wall, skin.material)
					end
				end
			end
		end
	end

	local function emitStairs(model, space, skin)
		local p = space.params
		local base = yawCF(v3(space.frame.pos), space.frame.yaw)

		local function flight(startCF, run, rise, steps, label)
			if run <= 0 then return end
			if steps == 0 then
				-- a ramp: one plank, pitched
				local pitch = math.deg(math.atan2(rise, run))
				local pos = startCF * Vector3.new(0, rise / 2, -run / 2)
				part(model, "Ramp" .. label, Vector3.new(p.width, SLAB, math.sqrt(run * run + rise * rise)),
					CFrame.new(pos) * (startCF - startCF.Position) * CFrame.Angles(rad(pitch), 0, 0),
					skin.floor, skin.material)
				return
			end
			local tread, riser = run / steps, rise / steps
			for s = 1, steps do
				--[[
					Each step is a box from the ground up to its own tread, not a floating
					slab. It costs nothing in greybox and it means a player who falls off
					the side cannot end up under the flight.
				]]
				local top = riser * s
				local pos = startCF * Vector3.new(0, top / 2, -(tread * (s - 0.5)))
				part(model, "Step" .. label .. s, Vector3.new(p.width, top, tread),
					CFrame.new(pos) * (startCF - startCF.Position), skin.floor, skin.material)
			end
		end

		flight(base, p.legA, p.landingRise, p.steps > 0 and math.max(1, math.floor(p.steps * p.legA / p.run + 0.5)) or 0, "A")
		if p.legB and p.legB > 0 then
			local landing = base * CFrame.new(0, p.landingRise, -p.legA) * CFrame.Angles(0, rad(p.turn), 0)
			flight(landing, p.legB, p.rise - p.landingRise,
				p.steps > 0 and math.max(1, p.steps - math.floor(p.steps * p.legA / p.run + 0.5)) or 0, "B")
		end
	end

	local function emitModel(model, space, skin)
		--[[
			A placeholder for a space that will be built by hand. Transparent and
			non-colliding, so it marks the box the hand-built piece has to stay inside
			without getting in the way of walking the route.
		]]
		local size = space.params.size
		local box = part(model, "Placeholder",
			Vector3.new(size.x, size.y, size.z),
			yawCF(v3(space.frame.pos) + Vector3.new(0, size.y / 2, 0), space.frame.yaw),
			skin.wall, Enum.Material.ForceField)
		box.Transparency = 0.6
		box.CanCollide = false
		box:SetAttribute("Asset", space.params.asset or "unassigned")
	end

	local emitters = {
		room = emitRoom, corridor = emitCorridor,
		stairs = emitStairs, ramp = emitStairs, model = emitModel,
	}

	----------------------------------------------------------------
	-- the build
	----------------------------------------------------------------

	for _, space in ipairs(resolved.spaces) do
		local model = Instance.new("Model")
		model.Name = space.id
		model.Parent = layout

		local skin = palette[space.half] or palette.castle
		local emit = emitters[space.kind]
		if not emit then
			error("no emitter for a " .. tostring(space.kind))
		end
		emit(model, space, skin)

		local pivot = Instance.new("Part")
		pivot.Name = "Pivot"
		pivot.Size = Vector3.new(1, 1, 1)
		pivot.Anchored = true
		pivot.Transparency = 1
		pivot.CanCollide = false
		pivot.CFrame = yawCF(v3(space.frame.pos), space.frame.yaw)
		pivot.Parent = model
		model.PrimaryPart = pivot

		model:SetAttribute("SpaceId", space.id)
		model:SetAttribute("Half", space.half)
		model:SetAttribute("Kind", space.kind)
		model:SetAttribute("Role", space.role or "")
		model:SetAttribute("Since", space.since)
		model:SetAttribute("Shell", space.shell)
		CollectionService:AddTag(model, "zb13_space")
		CollectionService:AddTag(model, "zb13_half_" .. space.half)
		if space.role then
			CollectionService:AddTag(model, "zb13_role_" .. space.role)
		end
	end

	--[[
		Features as markers, not as geometry. Phase 6 reads position, kind and the
		gates each one waits on straight off these, which is what keeps perks,
		dragons, generators and dig spots out of hardcoded coordinates.
	]]
	local features = Instance.new("Folder")
	features.Name = "Features"
	features.Parent = layout

	for _, f in ipairs(resolved.features) do
		local marker = part(features, f.id, Vector3.new(2, 2, 1),
			yawCF(v3(f.pos), f.yaw), Color3.fromRGB(240, 196, 96), Enum.Material.Neon)
		marker.CanCollide = false
		marker.Transparency = 0.35
		marker:SetAttribute("FeatureId", f.id)
		marker:SetAttribute("FeatureKind", f.kind)
		marker:SetAttribute("Space", f.node)
		marker:SetAttribute("Half", f.half)
		marker:SetAttribute("Needs", table.concat(f.needs, ","))
		CollectionService:AddTag(marker, "zb13_feature")
		CollectionService:AddTag(marker, "zb13_feature_" .. f.kind)
	end

	local count = 0
	for _, descendant in ipairs(layout:GetDescendants()) do
		if descendant:IsA("BasePart") then count = count + 1 end
	end

	print(string.format("[zomblox13] built %q: %d spaces, %d features, %d parts",
		resolved.map, #resolved.spaces, #resolved.features, count))

	return layout
end
