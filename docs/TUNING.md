# Vehicle Tuning

## Current status

Canonical build selection and the first tested stat-to-physics mappings are
implemented. Runtime build-selection UI, hot swap, replay comparison, and final
balance remain future work.

## First matrix

- Bases: light, balanced, heavy.
- Wheels: Grip and Drift.
- Power units: Sprint and Speed.
- Deferred: chassis/suspension expansion, cosmetics, unlocks, progression.

The first matrix stays small so each trade-off is understandable. Additional
wheel and power-unit definitions remain disabled until they have balance fixtures
and runtime-effect tests.

## Stat intent

| Stat | Intended observable effect |
| --- | --- |
| Weight | Contact resistance/stability versus agility |
| Acceleration | Recovery toward target speed |
| Top speed | Sustained straight-line cap |
| Grip | Lateral force/corner stability and surface response |
| Handling | Steering/yaw response |
| Drift | Rear breakaway and recovery only; it deliberately does not multiply Flow points |

Every stat needs a runtime-effect test. Final values obey canonical limits and are
computed by the host from IDs. Current values remain provisional under
[DECISIONS.md](DECISIONS.md).

Hot swapping is a laboratory-only request. It is accepted only by the host in a
safe grounded/non-contact state, resets transient movement safely, and broadcasts
the authoritative build/state. Future races lock builds before countdown.
