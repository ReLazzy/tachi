# Terrain, Surfaces and Environment

## Contract

Road behavior is composed from three independent inputs:

1. **Geometry/contact:** ground normal, forward slope, grounded/airborne transition
   and landing impact.
2. **Base surface:** asphalt, gravel, sand, snow, ice, mud or shallow water.
3. **Environment:** weather, wetness, snow cover, temperature and time-of-day
   visibility.

Time of day does not directly change tire grip. It changes light and temperature;
temperature only affects grip when moisture can freeze. Weather modifies a
surface through that surface's validated response, so wet asphalt, wet sand and
wet ice do not become the same material.

Deep water, deformable snow/sand, tire temperature, physical aquaplaning lift and
dynamic puddle accumulation are outside the first slice. `shallow_water` is a
bounded drive-through approximation: it preserves forward/lateral momentum,
strongly reduces steering and braking, and adds high drag. It is not a buoyancy
simulation and therefore does not make the kart float or become fully immobile.

Longitudinal drive is limited by available rear grip. Dry asphalt normally accepts
the requested launch torque; sand and packed snow produce progressive drive slip,
visible wheelspin and weaker acceleration. Surface stability also scales steering
assist plus yaw/lateral damping, so ice and water no longer snap the kart back to
its body direction while it is sliding.

## Vertical states

- `GRIP`, drift states and Flow require valid ground contact.
- `AIRBORNE` disables tire/engine/brake authority while preserving inertial planar
  motion with bounded air damping.
- A grounded transition after meaningful air time creates `LANDING_RECOVERY`.
  Impact applies a bounded speed loss and temporarily reduced tire authority.
- Uphill/downhill acceleration comes from the signed road tangent and gravity.
- Ramps create jumps through ordinary collision geometry; input never commands an
  authoritative airborne state.

## Weather and time controls

The laboratory cycles weather with `F2` and time of day with `F3`. These are local
diagnostic environment selections. A future network host owns both IDs and sends
them as session state, never inside a player input frame.

Rain and snowfall have separate world-space particle layers. Cloud cover, sky
palette, fog, key-light color, intensity and direction respond to the selected
weather/time profile. These are presentation-only consumers of the same resolved
environment state and never alter vehicle physics directly.

Material patches are non-blocking detection areas laid nearly flush with the base
road: they change the contact material without becoming curbs. The ramp remains
real collision geometry, but its entry is sunk into the road so ordinary forward
motion can climb it. There is deliberately no arcade jump command in this slice.

The hill laboratory on the gravel side has a ground-accessible climb, elevated
hairpin platform and two connected descending turn segments. It is intended for
comparing coast/brake behavior and turn-in while gravity is adding speed.

## Acceptance

- Every surface and environment profile passes strict finite/range validation.
- Rain reduces dry-asphalt grip; freezing moisture reduces it further.
- Sand and snow have ordered drive slip/acceleration; ice and shallow water retain
  more lateral momentum and provide much weaker steering/braking than asphalt.
- Uphill motion loses acceleration relative to flat ground; downhill gains it.
- Airborne frames cannot earn Flow or apply tire forces; landing recovery is
  finite and returns to grounded handling.
- Scene smoke includes traversable non-blocking surface patches, an accessible
  ramp, a climb/hairpin/turning descent, bumps and visible weather layers.
