# Zomblox 13 — the map builder

The structural layer of the first map: a castle overlooking an active excavation
front, where the trenches cut up to the castle walls. This repository holds the
builder, the validators, and the map written as an ordered sequence of
migrations. It is separate from AS-CORE, the SHAYVERI backend, and shares no
code with it; AS-CORE bakes assets for this game, and this builds the shape the
game is played in.

It does **not** hold game code. Nothing here ships or runs while anybody is
playing. It is a build-time generator whose output is geometry in the place file.

## The one rule

> **Exactly one absolute coordinate exists in the map, and it is the anchor.**

Every other space is placed by mating one of its ports to a port on a space that
is already standing. That rule is enforced in `builder/spec.luau`, not trusted:
`m:space` refuses an `at =`.

Everything else follows from it. Widen the spawn hall and the corridor on its
north wall moves with the wall, and the gallery, the stair and the undercroft
move with the corridor. Nothing downstream has to be re-tuned, because nothing
downstream knows where it is. That is what makes the sequence replayable rather
than re-measured, and it is why a script with no place in a sequence is worth
nothing: run it second instead of third and it builds a different map, or no map.

## The migration analogy

It is a schema built from migrations, not from a dump.

| database            | here                                |
| ------------------- | ----------------------------------- |
| schema              | the spec                            |
| ordered delta       | a migration file                    |
| materialised view   | `out/<map>.resolved.json`           |
| applied result      | the geometry in the place file      |
| migration checksum  | `sha256` in the manifest            |

`maps/<map>/manifest.luau` is the ordered list and the only place that order is
recorded. Each entry `require`s its own migration, so the sequence is static: the
interpreter cannot be handed a different file than the one the manifest names.

## Running it

```bash
brew install luau
```

```bash
zomblox13/tools/rebuild.sh
```

```bash
luau zomblox13/tools/selftest.luau
```

`rebuild.sh` replays the sequence, resolves every frame from the anchor,
validates, and writes two artifacts. **On failure it writes nothing**, because a
resolved state nobody checked has no business on disk: the Studio script is
generated from it, and a build that was never validated looks right until you
walk it.

`--dry` reports without writing, which is the mode to iterate in. `--record`
rewrites the manifest's hashes once a change is meant.

The map logic is all Luau and has no filesystem access, which is deliberate: it
cannot write a file, read one it was not given, or rewrite its own record of what
ran. `rebuild.sh` does the three things that need a disk — hashes, the artifacts,
and the text assembly that puts the resolved state and the emitter into one
script.

```bash
luau-analyze builder maps tools
```

That is the lint pass, and it should report nothing at all.

The Roblox globals the emitter needs — `game`, `workspace`, `Instance`, `CFrame`,
`Vector3`, `Color3`, `Enum` — are declared in `builder/studio/.luaurc`, which
sits in that folder so it covers only that folder. So the emitter may use the
Roblox API and nothing else may: `Instance.new` in `geom.luau` is an unknown
global and gets flagged. The README claims the emitter is the only file that
touches the Roblox API, and that is where the claim is enforced rather than
trusted.

## Editing it

There is no interpreter to point at. `.luau` files are analysed by a language
server and run from the terminal, and nothing in between needs configuring.

In Cursor or VS Code, install `JohnnyMorganz.luau-lsp`. It runs the same analysis
engine as the `luau-analyze` above, so what the editor underlines and what the
lint pass prints are the same thing, and it resolves both `require("../geom")`
and `require("@self/overlap")` so go-to-definition works across the builder.
`.vscode/settings.json` at the repository root sets the require mode, turns off
the Rojo sourcemap watcher, and keeps the language server out of `out/`.
`.vscode/tasks.json` puts the selftest, the dry run, the rebuild and the lint on
the command palette. Both are gitignored, so they are yours and not the
project's; `.luaurc` is the part that commits.

IntelliJ opens the project fine, but there is no JetBrains Luau plugin, so it
treats `.luau` as plain text unless you add a Lua plugin and a file type
association, and even then it knows Lua rather than Luau. Worth keeping IntelliJ
for AS-CORE's `src/`, where Gradle and the debugger earn their keep, and editing
this repository somewhere with `luau-lsp`.

## The artifacts

Both are generated, both are committed, and both land in `out/`.

**`<map>.resolved.json`** is the world state. Spaces with their resolved frames
and bounds, world ports, usable wall surfaces, links with their pathway
dimensions and gates, features with world positions, seams, and the progression
tiers. It is committed because it is the record: a diff shows that widening one
room moved three corridors and nothing else. It is deterministic to four decimal
places, keys sorted, numbers printed the one way — an export that reorders itself
between runs makes every diff unreadable, which is the same as keeping no record.

**`<map>.studio.luau`** is that resolved state as a Lua literal with
`builder/studio/emitter.luau` underneath it. Paste it into Studio's command bar
or hand it to the Studio MCP's `execute_luau`. Self-contained, so what ran in
Studio is a thing in git, and generated only from a state that passed.

## The two volumes

Every space carries both:

- the **walkable envelope**, the space players and zombies need, which is the
  primitive's own solids
- the **detail shell**, a band outside it reserved for barriers, trim, pillars
  and debris

Detail may go anywhere in the shell and never in the envelope. This is the
rough-opening principle: frame the opening oversize and the jamb and trim fit
without recutting the wall. Phase 5 adds the finer geometry, and it only stays
cheap because phase 0 guaranteed the room for it. The emitter honours the same
split — floors go below the envelope, ceilings above it, walls outside it.

## What the validators check

Run on the resolved state, so they are pure arithmetic over data.

**overlap** — no two walkable envelopes occupy the same space. Solids are
compared rather than bounding boxes, because a bent corridor is several legs and
a stair is a run with headroom, and either one checked as a single box reports
overlaps that are not there and misses ones that are. Mated neighbours are
expected to touch, so the test runs with slack and a linked pair is only reported
once it reaches further in than the wall it shares.

**envelope** — three questions that all come down to the same promise, that the
finer geometry has somewhere to go. Every space inside the map bounds less the
margin; two unlinked spaces at least `shellA + shellB` apart, sideways where
their heights overlap and vertically where their footprints do; and the agent
fits, meaning the envelope clears radius 2 and height 5 plus a margin and a ramp
stays under the slope the agent will climb. Steps are exempt from the slope
limit, because pathfinding climbs a staircase it would refuse as a slope.

**progression** — the lock-and-key graph. Dragons, generators, power behind both
sets, PaP behind power. The walk starts in the anchor with nothing open and
repeats two moves to a fixpoint: open a gate whose space is reachable and whose
needs are satisfied, cross a link that is ungated or whose gate is open. What
survives as unreachable or unopened is a real fault. The self-lock — a gate whose
own objective sits behind itself — is called out by name, because it is easy to
write and impossible to see by reading the spec.

The resolver raises rather than reports for the four cases that have no sensible
resolved state: a space nothing reaches, a mate link that closes a loop by
accident, a port address that names nothing, and a coordinate outside the anchor.

`tools/selftest.luau` is a broken spec per check, asserting the check fires. A
rebuild reporting no findings proves the pipeline ran and proves nothing about a
single validator, and a validator that silently never fires is worse than none,
because the map gets built on the strength of it.

## Loops

The map loops back on itself, and a chain of mated spaces does not close a loop
on its own. One link in each loop is marked with `m:close`, and the resolver
measures the gap there in three numbers:

- **span** — a run to lengthen
- **rise** — a rise to change
- **facing** — a turn that is off

An unmarked link that would close a loop is an error, because silently ignoring
one is how a loop ends up a few studs out and nobody knows which run to shorten.
An open loop is an error too, so no artifact is written for a map with a hole in
it. A closing link is the one place in the sequence where a measurement is
allowed, because it is the one place the chain has to meet something already
standing.

## Conventions

| | |
| --- | --- |
| units | studs |
| up | `+Y` |
| forward | `-Z`, matching Roblox's `LookVector` |
| right | `+X` |
| bearing | `0` = forward, positive = clockwise from above |
| north | `-Z`, so "the north wall" and "the wall you face at yaw 0" are the same wall |

A port faces **outward** from its space. `geom.rotY` matches
`CFrame.Angles(0, rad(yaw), 0)` column for column, so a frame resolved in the
layout pass and a CFrame built in Studio describe the same place.

Mating is the yaw-only form of the Studio snap,

```
childPivot = parentPort * CFrame.Angles(0, math.pi, 0) * childEntry:Inverse()
```

solved in closed form instead of composed, so it stays exact rather than nearly
exact after forty links. The whole layout pass is yaw only: spaces sit level,
vertical travel is carried by a port's `y` offset, and overlap and clearance stay
2D convex tests plus a height interval.

### Port names

Rooms expose `s1..sN`, one per side, and alias the eight compass names onto
whichever sides face closest. Both names reach the same opening, so a door is one
door however it is addressed. For every n-gon side 1 faces `+X`; `rect` keeps its
own order, north then east, south, west. An octagon gets all eight compass names,
a hexagon six of them, a square four.

Corridors expose `entry` and `exit`. Stairs and ramps expose `bottom` and `top`.
Models expose whatever the caller declares.

## Writing a migration

```lua
local prim = require("../../builder/primitives")

return function(m)
	m:space("gallery", prim.room({
		footprint = "octagon", radius = 23, height = 22,
		shell = 2, doorWidth = 10, doorHeight = 10,
	}), {
		mate = "hall_revive.exit", by = "s",
		half = "castle", role = "hub",
	})
end
```

Then add it to `manifest.luau` in order, and rebuild.

| call | what it does |
| --- | --- |
| `m:envelope{...}` | the map's outer bounds. Once, in the first migration. |
| `m:anchor(id, prim, {at=, yaw=})` | the one absolute placement. Once. |
| `m:space(id, prim, {mate=, by=, gate=})` | everything else |
| `m:close(portA, portB, {tolerance=})` | a link that closes a loop |
| `m:gate(id, {kind=, at=, needs=})` | a lock in the progression graph |
| `m:feature(node, {id=, kind=, wall=, offset=, height=, needs=})` | a perk, wall buy, pedestal, dig spot |
| `m:seam(id, port, {to=})` | a port reserved for the other half |

A feature on a wall is placed by surface and offset: `+offset` is to the right as
you stand in the space looking at that wall, and `height` is up from the floor,
so `wall = "n", offset = -8, height = 4` survives the room being widened. On the
floor instead, give `at = {x, y, z}` local to the space's pivot.

Seams are ports left deliberately unmated, on the walls the dig broke through.
Reserving one costs nothing. Not reserving it costs a restructure, because by the
time the trenches arrive the spaces around it will have closed in on the
clearance a breach needs. Mating a seam within its own half is an error.

## The primitives

| | |
| --- | --- |
| `prim.room` | a named footprint and a height. `rect`, `square`, `triangle`, `hexagon`, `octagon`, `circle`, `ngon`, or `polygon` for the cases a named shape cannot cover. |
| `prim.corridor` | a hexagonal section and a `path`: `{ {fwd=30}, {fwd=24, rise=10}, {turn=45}, {fwd=16} }`. A cursor walks the path and each step lays down the solid it swept. A turn lays a junction solid at the corner, because the inside of an unclaimed bend is where detail puts a pillar in a doorway. |
| `prim.stairs` | the primitive that moves a player a storey, through a `top` port at `y = rise` rather than a pitched frame. `turn` splits the run about a landing. `ramp = true` for a slope. |
| `prim.model` | a space the layout pass only knows the outside of: a box, a name, and declared ports. |

`prim.model` is the escape hatch, and it matters. Without it the primitive
library becomes the ceiling and every room ends up the same octagon. The contract
is the box and the ports and nothing else, so the castle's hero pieces can be
built by hand while the spec still knows where they stop and what they open onto.

Adding a primitive means adding a file under `builder/primitives/` and listing it
in `init.luau`. The resolver, the validators and the exporter read five fields —
`kind`, `shell`, `params`, `solids`, `ports` — and only the emitter switches on
`kind`.

## Layout

```text
builder/
  geom.luau            yaw-only transforms, convex overlap, polygon gaps
  ports.luau           the port record and the mating solve
  agent.luau           the pathfinding agent, the margins, the shell default
  footprint.luau       named room shapes and the compass aliasing
  spec.luau            the API a migration is handed, and the one rule
  resolve.luau         spec -> world frames, and the loop gaps
  export.luau          deterministic JSON and Lua literal
  primitives/          corridor, room, stairs, model
  validate/            overlap, envelope, progression
  studio/emitter.luau  the only code that touches the Roblox API
maps/
  init.luau            the catalogue
  castle_front/        manifest plus the numbered migrations
tools/
  rebuild.sh           the entry point
  rebuild.luau         the replay
  selftest.luau        a broken spec per check
  record_hashes.py     --record
out/                   the two artifacts, generated and committed
```

## Where this sits in the plan

- **0. Builder and validators** — this repository.
- **1. Castle structure.** The spec written outward from spawn, with the feature
  slots, the power and dragon gates, and the reserved seam ports. Done when every
  route walks and pathfinding reaches every space.
- **2. Trench connections.** The trench network, excavation site, generators, dig
  spot slots and the plane's sky route, attached to the seam ports. Done when the
  combined graph validates, the loops close, and each half has its objectives and
  weapon slots.
- **3. Playtest slice.** Rounds, zombie spawns, one gun, before any detail. Bad
  training loops and spawn pressure only show up with zombies chasing you, and
  they are cheap to fix in greybox and expensive after detail.
- **4. Background.** Skybox, mountains, terrain beyond the playable bounds, the
  rocket vista, all keyed off the resolved bounds so none of it intrudes.
- **5. Specific geometry.** Barriers, trim, pillars, debris, inside the detail
  shell. Rerun the envelope and pathfinding checks after each pass.
- **6. Full game logic.** Perks, power, dragons, generators, the blizzard and
  plane clocks, wonder weapons, Panzer, the anti-gravity coil. Systems read
  positions and roles off the tagged spaces and feature markers, never hardcoded
  names. The SCORE telemetry hooks go in here.
- **7. Graphics.** Materials, lighting, blizzard and dimming effects, audio.

After that the loop is telemetry, a spec tweak, a rebuild, and detail only needs
redoing in spaces whose dimensions changed.

The sequence in `maps/castle_front/` is a phase 0 slice, not phase 1: spawn hall,
the corridor off it, the gallery, the tower stair, the undercroft, one dragon
gate, the rocket pad as a hand-built model, a loop back to spawn, and the two
undercroft seams. It exists to prove the pipeline end to end — every primitive,
a gate, features on walls and floors, a closing loop and reserved seams — and
phase 1 writes the castle properly over the top of it.
