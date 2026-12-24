# SoloKick performance plan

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
