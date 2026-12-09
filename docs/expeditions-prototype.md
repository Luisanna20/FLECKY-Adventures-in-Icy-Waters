# Expeditions in Demo v0.4.0

Completing the ten-fish tutorial unlocks the headquarters on IceFloe_00.
The existing victory scene leads to the free-swimming base. Landing on the
headquarters floe opens a mouse-operated sea chart with ten sectors; only
Icy Crossing is currently implemented. Close the chart with its button or Esc.
Leave and climb back onto the floe to open it again.

The first expedition loads `scenes/rescue_mission.tscn`, freeing the base scene.
It uses shared water, terrain and character systems. Four floes form a route
with three crossings for the stranded seal pup. A continuous, irregular glacier
coast encloses the scene above and below water with matching mesh collisions.

The mission now uses bait and rescue instead of damaging the shark with ice.
E catches a nearby fish in front of Flecky and keeps that same fish in her
mouth. Left click or Q throws it 18 metres forward along Flecky's facing, with
the same previewed arc regardless of camera direction. While carrying a fish
on ice, Flecky turns toward the normal camera's heading to allow aiming.
The shark swims to the landing point, catches the fish and stays occupied for
14 seconds. Fish
swim individually across the bay on changing routes, retaining fleeing,
obstacle avoidance and their animations; caught fish replenish.
Aim into open water away from the pup's route. Orange marks warn about land or
proximity to the crossing; green marks identify clear bait positions. A cast
onto land or from deep underwater is refused without consuming the held fish.

Swim to the next floe and press V to call the pup. It checks that the shark is
occupied, the route has at least nine metres of clearance, and enough feeding
time remains. Each crossing requires a fresh bait. The pup swims only one leg
per call, then rests. A failed crossing returns it to the last safe floe. After
the third crossing it is rescued. After 3.5 seconds the game automatically
returns to active free swimming at the base, where the rescued pup appears.
B also returns manually. There are no shark hit points or automatic wins from standing behind
ice. The tutorial keeps its existing fishing, jumps and shark encounter.

The mission uses the normal third-person camera throughout discovery, casting
and pup crossings. F retains its climb/enter-water interaction. Pause freezes
the feeding and crossing timers and restores captured mouse control on resume.
Mission text is currently Russian; the existing victory transition is localized
RU/UK/EN.

Without a distraction, a shark within 16 metres notices swimming Flecky. A
2.4-second warning precedes pursuit, followed by a 0.9-second attack windup
with a committed target. Contact during its charge removes one of three hearts,
then grants 5.5 seconds of protection. Ice is safe. Losing all hearts returns
Flecky to the pup's latest safe floe and restores health without resetting
rescue progress. A floating bait takes priority over pursuit; feeding protects
the crossing window. A screen-edge direction marker keeps the shark's state
visible when it is outside the normal camera view.

Tutorial and rescue flags are stored in `user://expeditions.cfg`. On later
starts, Continue enters base mode; New Game resets campaign flags and starts
the ten-fish tutorial. Achievements and settings stay separate. A rescued pup appears
at headquarters. Command-line QA runs do not write campaign or achievement saves.

Terrain meshes and their collision shapes are shared between scene builds.
The ten rock variants now each calculate their convex hull once, rather than
repeating the expensive calculation for all 157 placed boulders. The level nodes
are still freed during transitions. Headless measurements changed from roughly
13 seconds per scene to 2 seconds on the first bay build and 0.26 seconds for a
subsequent mission build. Rendered scene transitions measured about 0.3 seconds
on the development machine; these are scene-build measurements, not a promise
about total startup time on every PC.

Validation: rendered `tests/expedition_integration.gd` exercises the map and
transitions, shared seabed mesh, 72 boundary rays, actual catch/throw/voice
input events, mouth attachment, forward throws with a reversed camera,
fish travel over eight seconds, shark warning/attack/contact and ice safety,
feeding, refusal of unsafe bait, three crossings with fresh fish,
camera continuity, checkpoint recovery, pause/resume and
return with the rescued flag. Travel between test setups is repositioned; this
does not replace human play-testing of pacing and controls. Recent logs are
under `build/rescue_bait_qa/`. Pass `--capture-qa` to capture temporary map,
mouth, crossing and rescue images there; remove these after inspection. Normal
runs do not create screenshots. The existing rendered gameplay smoke test
checks that tutorial systems still work.

`tests/campaign_release.gd` also exercises the complete flow with ten actual
catch input events, the victory screen, a headquarters landing, the rescue,
automatic return with active movement, persisted Continue and New Game reset.
It uses a dedicated temporary save file and can run against the exported PCK.

This is the first playable campaign slice. The other nine sectors, authored
mission scenery and wider play-balancing are future work.
