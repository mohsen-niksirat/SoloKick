# SoloKick performance plan

## 3.0.15 · Build 43

During team creation, reuse each packed model and its unmodified bounds until the last player spawns. Each actor still has a separate rig. Clear the temporary references after spawning. Resolve the distance tier before the first draw on Low and Lite. Distant runners advance their gait without running full animation selection. The standard path still handles actions and contact. Lite turf uses vertex lighting.

Two 60-second runs per format with seed 313, after kickoff and 30 warm-up frames. Windows used the existing shader cache and a 1280×720 window. Android ran the isolated debug probe on the Poco X5 Pro. Scene time ends at scene_changed and excludes countdown.

| Platform | Players | FPS | p95 ms | Scene ms |
|---|---|---|---|---|
| Radeon R7 Lite | 7 | 24.43 / 25.73 | 92.09 / 71.96 | 2746 / 574 |
| Radeon R7 Lite | 11 | 24.04 / 30.00 | 90.25 / 36.86 | 628 / 857 |
| Poco Auto High | 7 | 53.71 / 53.88 | 22.51 / 22.51 | See phone.log |
| Poco Auto High | 11 | 59.59 / 59.56 | 18.39 / 18.59 | See phone.log |

Build 42 reference on this machine gave 25.19 / 18.35 FPS in 7v7 and 15.80 / 12.48 in 11v11. The first reference launch took 149.86 seconds to playable with a fresh cache. No equivalent cold measurement was taken for build 43. Background load varied, so the samples do not isolate the effect of individual changes. Windows still misses the 33.3 ms p95 target. Low-end Android and extended thermal checks remain open. Logs are in builds/qa-315.

## 3.0.14 · Build 42

Lite and Low reuse up to 145 limb poses across kits. Stationary players share one pose. The full rig resumes around the ball and for replays. During staged offline play, only actors within 2.5 metres horizontally, the carrier and players with active commands or actions requiring resolution enter the sorted contact list. All players still move on the physics clock.

The probe now waits for kickoff and 30 rendered frames before sampling. The first cold Windows launch stalled for about 180 seconds in one frame, invalidating the old wall-clock warm-up. Loading stalls remain unresolved. The timing columns in the log cover decisions, neighbour collection plus command application, and movement plus contact resolution. Memory is Godot static memory, not process working set.

| Two 60-second runs | FPS | p95 frame time (ms) | Physics ticks/s |
|---|---|---|---|
| Radeon R7, 720p Lite, 7 | 20.90 / 20.11 | 122.67 / 135.97 | 59.3 / 57.8 |
| Radeon R7, 720p Lite, 11 | 16.52 / 18.73 | 144.67 / 124.20 | 58.7 / 59.2 |
| Poco X5 Pro, Auto High, 7 | 52.50 / 52.82 | 23.28 / 23.09 | 60 / 60 |
| Poco X5 Pro, Auto High, 11 | 59.54 / 59.54 | 18.45 / 18.72 | 60 / 60 |

In the intermediate 11-player PC run before contact filtering, movement plus contact cost 2.441 ms per active tick. Final runs measured 1.711 and 1.708 ms. Desktop FPS remained below build 40 measurements, with different warm-up and machine load. Repeat a paired comparison under controlled load before drawing a version-wide conclusion. Prioritize frame spikes and cold startup on Windows. Test on lower-end Android hardware separately. Local results are in builds/qa-314.

## 3.0.13 · Build 40

Choose Graphics in Settings or the pause menu. Auto starts at High, drops after two consecutive two-second windows below 34 FPS (25 on Low), and jumps to Lite after sustained severe slowdown below 15 FPS. Auto keeps its reduced level until the user switches modes or restarts. An existing Performance preference maps to Low. Existing High users can pin High manually.

| Profile | FPS cap | 3D scale | Main reductions |
| --- | ---: | ---: | --- |
| High | 60 | 100% | Original match detail, no 11v11 sun shadows |
| Medium | 60 | 85% | Disable shadows and glow |
| Low | 30 | 72% | Half-resolution preview, simplify distant arm posing beyond 20 m |
| Lite | 30 | 55% | Simple turf, hide decorative stands, trim, lettering and particles, simplify arm posing beyond 12 m |

Windows at 720 pixels tall or less keeps native rendering to avoid intermediate scaling. HUD remains at window resolution. Physics stays at 60 Hz. The trial at 30 Hz did not materially improve FPS and was removed.

## Match workload

Lite and Low switch distant bots to a single MultiMesh with articulated legs and arms. The full rig remains on the human player, nearby opponents, ball challenges, diving keepers, celebrations and replay. Different entry and exit distances limit rapid switching. The proxy carries kit, skin, boot and hair colours. Facial detail, body customisation and jersey text are simplified at distance. This representation changes no collision shapes or ball contact tests.

The staged offline match computes nearby pairs once per tick in roster order. The empty centre of a flat pitch uses planar movement, with the engine collision solver retained at the perimeter and for non-planar moves. This depends on the centre remaining free of layer-1 obstacles. Practice and network controllers retain their direct motion path. Physics remains at 60 Hz across quality tiers.

## Repeatable test

Use the Android Performance QA debug preset to run the automatic test with a separate application ID. On desktop set APPDATA to an isolated directory containing sk29- and add -- --sk-perf --repeat to the engine command. Use a 1280×720 window. Add --snapshot to record the initial view in user data. The probe follows the blue striker, runs both teams under AI with seed 313 and logs SK313 entries. Each measured interval lasts 60 seconds after a six-second warm-up. Frame times use wall time. Ticks per second include any catch-up delays. Phones start on Auto and desktop runs use Lite. These tests are separate from the playable game.

## Build 40 validation

Two 60-second AI runs per format with the final movement changes, a following camera and a six-second warm-up. Debug builds, standard pitch, fixed seed. The ranges describe two short runs, not a sustained guarantee. Draw counts are single-frame samples.

| Platform | Format | FPS run 1 / run 2 | p95 frame ms | p99 frame ms | Physics ticks/s |
|---|---|---|---|---|---|
| Radeon R7, Windows ANGLE, 1280×720 Lite | 7 | 23.76 / 27.39 | 79.61 / 62.89 | 129.49 / 85.85 | 59.9 / 60.1 |
| Same PC | 11 | 23.57 / 19.18 | 82.85 / 154.32 | 176.75 / 228.28 | 58.4 / 56.1 |
| Poco X5 Pro, Auto stayed High | 7 | 49.43 / 52.12 | 22.49 / 23.67 | 23.52 / 26.23 | 59.5 / 60.0 |
| Same phone | 11 | 57.78 / 59.49 | 18.78 / 18.42 | 20.70 / 20.63 | 60.0 / 60.0 |

Initial 12-second diagnostics with the fixed camera recorded 4.83 and 4.48 FPS. Disabling rig processing and hiding the players raised those readings to 23.18 and 15.56. That diagnostic motivated distance rendering. The final benchmark uses a different camera and interval so it cannot establish an exact speedup. Desktop spikes still exceed the 33.3 ms target. Release templates for Windows 4.7.2 were unavailable locally. Real lower-end Android, night/weather coverage and sustained thermal performance remain open. Raw local logs are under builds/qa-313.

## Early prototype measurements

Radeon R7, Windows ANGLE D3D11, Godot 4.7.2 editor runtime, 11v11 snow. On the initial paused scene High reached 31.6 FPS. During the final live test at 1280×720 High averaged 5.49 FPS with 286 draws at sample end and Lite averaged 5.39 with 232. Four-second windows ran sequentially with different action and camera framing. The window changed size later. No reliable frame-rate gain was demonstrated. First launch also took several minutes before samples appeared. Do not infer phone performance from desktop results.

Run test/graphics_check.gd with isolated sk29- APPDATA. Headless checks exercise settings and mode switching. A windowed run measures paused rendering by default. Set SK_LIVE=1 for live play. Benchmark windows use a common 60 FPS cap after checking each normal cap.

## Remaining validation targets

1. Record reproducible release-build traces on this PC, Poco X5 Pro and a lower-end Android. Separate cold loading, warm loading and live play. Lock resolution, seed, camera and weather. Compare 5, 7 and 11 per side for 60 seconds each, repeat three times. Collect median, p95 and p99 frame time, simulation ticks per frame, GPU time and memory.
2. Time bot decisions, separation, physics contacts, rig updates and replay capture independently. Compare empty pitch, frozen squads and active play. Check for physics catch-up loops and asset loading stalls before tuning budgets.
3. Optimize the largest measured cost first. Candidates include shared team snapshots, staggered expensive decisions and simplified distant meshes. Keep contact timing, ball trajectories, user inputs and keeper reach unchanged. Repeat first-touch, restart and mirrored match tests.
4. Validate sustained 30 FPS on the weak-device tier and stable 60 where supported. Target p95 at or below 33.3 ms and 16.7 ms respectively. Verify 15 minutes of thermal stability, night and weather readability, menu return, preview and replay. Test an actual lower-end Android separately before treating the weak-device target as met.
