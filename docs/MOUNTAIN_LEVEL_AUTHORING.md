# Mountain Level Authoring

## Decision

Use the Godot editor plus Terrain3D for the first proper mountain route. Do not
build an in-game terrain editor during the laboratory milestone: that would add a
second editor, serialization format, undo/redo system and collision baker before
the route itself is proven.

The current `main.tscn` terrain remains a physics test fixture. Its climb, crest
and descent are separate rotated boxes. Their joins and the outer box boundaries
can produce abrupt contacts that feel like an invisible obstacle, especially in
the dark. The authored mountain must use one continuous heightfield for the main
ground and visible barriers whose meshes match their collision.

## Recommended workflow

1. Install Terrain3D from Godot's `AssetLib`, enable it in **Project Settings →
   Plugins**, and create a separate `scenes/maps/mountain_lab.tscn`.
2. Add a `Terrain3D` node and keep its data inside the project. Start with a
   modest terrain; resolution can be increased after the driving line is useful.
3. Sculpt one continuous mountain mass first: climb, crest, long braking zone,
   linked hairpins and a return route. Avoid overlapping box colliders as road
   ground.
4. Paint visual road/ground materials, then place our non-blocking surface zones
   for `asphalt`, `gravel`, `sand`, `snow`, `ice`, `mud` and `shallow_water`.
   Surface detection remains metadata-driven; painted color alone must not change
   physics.
5. Put visible guardrails only where falling is undesirable. Collision must not
   extend beyond the visible rail, rock or wall.
6. Add named spawn/reset transforms at the start, before each descent and after
   each difficult hairpin. They will feed the planned safe reset registry.
7. Test the route at night and in every weather profile, then verify collision
   shapes from Godot's **Debug → Visible Collision Shapes** while running from the
   editor.

## First mountain layout

The first useful layout should test vehicle behavior, not map size:

- a wide start area for transmission and reverse tests;
- a sustained climb where first/high-gear launch and engine load are obvious;
- a crest with a smooth, optional light-air transition rather than a mandatory
  jump;
- a long descent for coast, engine-braking and progressive pedal tests;
- two linked hairpins for braking weight transfer, handbrake and countersteer;
- one loose-surface branch and one wet/icy branch;
- a safe return road so every run does not require reset.

## Scene boundary

The authored map should become a replaceable child scene. It owns terrain,
surface areas, static collision, lighting anchors and reset markers. The main
scene continues to own the kart, environment/weather controller, cameras, HUD and
telemetry. A map must never write vehicle transforms except through an explicit
reset request handled by the authoritative controller.

## Acceptance gate

- The full intended route is driveable without catching on a collider seam.
- Every blocking collider has matching visible geometry.
- Surface changes are telemetry-visible and do not create a physical curb.
- Downhill braking and engine braking differ measurably from flat ground.
- Each route section has a reachable, non-overlapping reset marker.
- The route remains readable in night, rain, snow and fog profiles.

