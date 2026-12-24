# SoloKick · Offline roadmap

## 3.0.13 · Offline performance and device profiles

[Hardware profiles, baseline and validation plan](PERFORMANCE-PLAN.md).

## 3.0.12 · Kickoff and midfield support

Seven-a-side starts with a short receiver and a second outlet on the opposite flank. The support midfielder checks passing lanes and moves out of cover. In eleven-a-side this adjustment applies only when the human carries the ball. Both autonomous eleven-a-side variants increased the shot gap in paired tests.

[Match comparisons and limits](3.0.12-validation.md). Next compare multiple seeds and human possessions before changing autonomous eleven-a-side buildup.

## 3.0.11 · Simultaneous challenges and pivot passes

Offline team matches collect commands before movement. All participants evaluate separation against the same positions, move, then attempt contact in increasing horizontal distance from the ball. A failed boot check leaves the ball available. Exact opposing distance ties alternate priority by physics tick. Online backfills and isolated practice retain the direct command path.

The central defensive midfielder's passing lane now includes a travel-time check against the opponent's projected position and available running reach. This affects team pass selection. Human-directed kicks still use the existing pass assist.

[Order tests and paired games](3.0.11-validation.md).

## 3.0.10 · First touch by position

Open the result map and choose First touch by position. The two team columns compare the corresponding roles. First counts successful boot contacts on the first eligible ground-ball check divided by targeted passes entering that check. Won counts eventual possession by the requested receiver during the active pass window divided by targeted passes. Cut counts opponent claims in the window. Expired passes and loose balls can go unclaimed. A keeper catch or aerial delivery can count toward Won without entering the ground-ball check. The labels describe observed contact, not player ability in isolation.

[Animated trial design and findings](3.0.10-validation.md).

## 3.0.9 · Chance creation in 7v7 and 11v11

Both sides now build around separate near-post, opposite-side and cutback targets on wide attacks. The holding midfielder protects the space in front of the center backs during advanced attacks. The ball carrier considers open central options before recycling. Goalkeeper skill and manual shot direction are unchanged.

Run test/chance_creation_check.gd to verify mirrored positioning in both halves, blockers and central passing lanes. [Android and paired game results](3.0.9-validation.md).

## 3.0.8 · Shot map and goalkeeper review

Open the match map from the final result and select Shots under pressure. Gold marks pressure at contact and a red ring marks a later defensive block. The two can overlap. The existing team and player views remain available. [Paired match results](3.0.8-validation.md).

## 3.0.7 · Crowded possession

An incoming pass request no longer also triggers a first-time pass. Under a double press the carrier takes shorter touches. Two midfielders can offer separate outlets in seven-a-side games. Test with test/first_touch_check.gd.

## 3.0.6 · Shielding and support

Offline teammates prioritize a clear requested return and can step across a blocked lane. The receiving window depends on the format. A rear challenge has to clear the planted body.

## 3.0.5 · Starts and reception

Protect center restarts, buffer a pass through the countdown and assist short approaches to loose ground balls while respecting movement away from the ball.

## 3.0.4 · Shooting under pressure

Offline five-a-side bots now allow for the nearest effective outfield challenge when executing a shot. Corner selection and lane checks happen first. A marker in front affects the strike more than a trailing player. Accuracy also depends on shooting skill and distance. The same attempt keeps its aim through the windup. Finishes within four metres of goal depth, manual aim, practice, shootouts, online sessions and larger formats keep their previous behavior.

[Controlled and paired match results](3.0.4-validation.md). Next, separate pressure at contact from defensive interception and compare the mix of shot distances and keeper save rates across more paired seeds before tuning difficulty. Android thermal and human reward-rate checks remain separate.

## 3.0.3 · Club preview

The skeleton modifier derives facing from the current player transform so the turntable works without live player physics. Run test/preview_arms_check.gd to compare elbows and wrists across 24 rotations on both rigs.

## 3.0.2 · Pace and restarts

Offline speed defaults to 95 percent, adjustable from 80 to 110 percent in settings and pause. The selected half duration is preserved. The final whistle freezes play. Both teams stage restarts, with open touchlines for 11v11. Run test/restart_play_check.gd for regression coverage.

## 3.0.1 · Shot outcomes and five-a-side review

Match Maps and new Match History entries show each team's shots on target, defensive blocks and keeper saves. Old history entries keep the four original rows. Only shots and headers can start an attempt. A keeper catch or parry counts as a save when the remaining flight is projected inside the goal. The estimate uses 60 Hz gravity, drag, bounce, roll and spin for up to four seconds and checks ball clearance at the goal plane. A non-keeper opponent taking a moving attempt towards goal counts as a defensive block. Frame rebounds end the tracked attempt. Shootouts are excluded.

[Read the 5v5 trial results](3.0.1-validation.md). Next, compare shooting accuracy under pressure against the current baseline with the same paired starts. Keep the Android sustained session and human reward-rate checks for device testing.

## 3.0.0 · Offline league and match balance

Season > Match History retains the most recent 20 new league results, including score, penalty outcome, format, difficulty, venue, half duration, attempts, passes, possession and estimated xG. Older saves start with an empty history while keeping career and rival records. Next Match loads a fresh squad, resets the bench and fatigue and alternates opening possession across matchdays. Penalty wins now count as wins for the table, career and win rewards. Shootout kicks stay out of goals for and against.

The base match payout is proportional to half duration up to two minutes. Above that, the multiplier is the square root of the duration ratio capped at 3. The goal, stadium and player-of-the-match credit bonuses scale down in short games and retain standard rates in long games. Quest milestones, streaks, league prizes and career goal totals are unchanged. Match setup shows the win base before bonuses. For example, a one-minute half pays 75 base credits for a win, two minutes pays 150 and eight minutes pays 300.

Both teams project outfield defenders into the shooting lane. A screened attacker outside four metres can recycle to a nearby option or carry the ball. Under pressure, 5v5 bots shoot from a shorter range. The late tactical change starts halfway through the second half, at most three minutes from the end.

[Full offline match trials and comparison](3.0.0-validation.md). For isolated checks, use a temporary APPDATA containing sk29- and run test/offline_rewards_check.gd, test/history_check.gd and test/decision_check.gd with Godot 4.7.2. Use a separate directory containing season-qa- for test/season_check.gd and repeat with CHECK_READ=1 in the same profile to confirm persistence.

Next offline checks should separate blocked and saved shots, investigate high-scoring 5v5 outliers, and repeat the Android sustained run. Verify quest and league rewards per hour in short human matches before further economy changes.

## 2.9.9 · Touch layout and landscape rotation

Settings > Edit HUD previews the match controls. Drag the four action buttons and stick, select fixed or floating, adjust opacity, and save or cancel. Centers are saved as viewport fractions. Size and sensitivity remain in Settings. Android follows both landscape directions.

On the 22101320G the 2.9.9 debug build (25) kept the previous profile. The user confirmed rotation and Android reported reverse landscape. Dragging, opacity and cancelling were checked on device. An actual replay behind the goal showed the ball and keeper without an obstructing net. Local checks passed for HUD save and reuse, simultaneous stick and shot, four locales, six input checks, 28 replay checks and 170 general checks. Some headless runs reported outstanding ObjectDB instances on exit.

Paired starts used trials 71 and 72 with each opening side, at 600 and 2700 ticks per trial. Shot totals blue/red for 5v5, 7v7 and 11v11 were 6/0, 0/0, 0/0 at the short limit and 10/5, 4/2, 5/4 at the longer limit. These are 24 partial trials with repeated openings. Use full matches for balance conclusions.

Reward review found base credits of 150/80/40 for win/draw/loss plus 30 per human goal. With equal results, 30-second halves yield four times the base credits per regulation minute of two-minute halves. Longer games allow more goal bonuses. Keep existing payouts pending a broader sample of human scoring. Next offline work should measure rewards per minute, test full matches and check saved layouts across screen sizes.

## 2.9.8 · Interactive goal replay and match duration

Offline regulation goals have a six-second rolling buffer at 20 Hz. Playback interpolates recorded transforms and restores animation time and boot targets. Drag to pause and seek, step by sample or second, switch rates, loop, select either team's player, orbit or zoom. Continue and Android Back resume the post-goal sequence. Saved goals keep the existing overhead archive format. Golden-goal match end, shootouts, training and online sessions bypass the viewer.

Match setup adjusts both regulation halves in 5-second and minute increments from 30 seconds to 45 minutes for this session. The default is two minutes. Turning with possession shortens the lead and applies a controlled inside touch only when reachable.

Windows Godot 4.7.2 checks passed for replay and duration (25, headless and rendered), controls (6), decisions (83) and general regression (167). The replay test uses a synthetic 11v11 clip. Use a temporary APPDATA directory containing sk29- for test/replay_check.gd. Device performance and sustained replay recording remain to be measured. Next priorities include customizable HUD layout, reviewing long-match reward balance and more repeated paired fixtures.

## 2.9.7 · Team shape, goalkeeper positioning and match maps

Seven-a-side midfielders support the pivot and attack the opposite channel. Eleven-a-side midfielders occupy half spaces. Both formats adjust pressing and runs for fatigue and slide defenders behind pressure. Keepers anticipate wider shots and close unmarked central attackers. Offline results include movement maps, shots, possession losses and estimated xG.

[14 complete matches and test conditions](2.9.7-validation.md). Next balance pass should repeat 5v5 with additional seeds and investigate 7v7 blue and 11v11 red chance quality. Then focus on touch and dribble animation in 2.9.8.

## 2.9.6 · Studio photos, match pace and full-time report

The full-time report counts shots and ground passes at contact, excludes shootout attempts and resets on rematch. Offline photo alignment uses two eye positions. The two-view service estimates seven Studio controls. Both paths passed save, reload and removal with rendered player fixtures. Physical Android performance and real portrait quality remain unverified.

Godot 4.7.2 offline bot trials used seed 290, equal attributes and alternating kickoff. Each row shows blue–red scores, aggregate shots and blue share of controlled ticks. All six reached match end.

| Format | Blue starts | Red starts | Shots | Blue control |
|---|---|---|---|---|
| 5v5 | 6–5 | 7–5 | 49–49 | 48.1% |
| 7v7 | 0–4 | 1–1 (pens 2–1) | 2–14 | 51.1% |
| 11v11 | 2–0 | 2–0 | 21–13 | 56.9% |

The first 5v5 trial started before the report change. These pairs are smoke tests. Next, compare turnovers and shot locations by half across starting ends and seeds, prioritizing 7v7 chance creation and 11v11 possession. Keep the 30-pair target below open.

## 2.9.5 · Player Studio

Open LOOK and choose CREATE LOOK / STUDIO 001 for the active roster slot. Hair, Face, Body, Gear and Kit share the live locker preview. The cap temporarily hides hair. Choosing a haircut removes the cap. Reset look keeps the kit and profile. Face scanning still uses the separate scan-compatible rig.

The corrected 89-bone customizable model uses the Pro animation map. Its clothing triangles are grouped by connected garment in the bind pose into P_Jersey, P_Shorts and P_Socks. Keep these materials and the named blend shapes on re-export. Preserve the import settings for attachments without UVs.

Use a disposable APPDATA path containing sk29- for test/studio_check.gd. The test writes a player, reloads it, starts a match and checks appearance and kit parts. Set SK_STUDIO_CAPTURE to a writable filename prefix for screenshots with a graphical renderer.

## 2.9.2 · Finishing and wide attacks

Larger teams carry closer before shooting when unmarked, look for central cutbacks and send a runner to the far post. See [14 full matches](2.9.2-validation.md). Red won five of six 11v11 matches despite five one-goal margins. Next, compare mirrored starting ends and record shot locations and turnovers by half before tuning further.

## 2.9.1 · Bot decisions and match balance

Bots evaluate projected interceptions, shooting lanes and space to carry the ball. Standard bot dimensions keep physical reach consistent. Shootouts now support AI on both sides across all field sizes. See [full match results and remaining balance questions](2.9.1-validation.md).

## 2.9.0 · Shielding and shoulder contact

Carry with a nearby opponent to shift the ball to the protected foot.
Tap Skill to cut away from pressure or accelerate in open space. Contact
slows inward movement and preserves tangential movement. A defender cannot
reach through the carrier's body. The second half starts with the other team.

### Regulation trials

Two 5v5 AI games per build, alternating opening team. Each played two
120-second halves with matching PlayerStats and neutral starting tactics.
Scores, shots, passes and controlled physics ticks are blue / red.

| Build | Opens | Goals | Shots | Passes | Control ticks |
|---|---|---|---|---|---|
| 2.8.0 | Blue | 6 / 3 | 24 / 15 | 142 / 99 | 2682 / 2338 |
| 2.8.0 | Red | 8 / 5 | 31 / 15 | 141 / 98 | 2844 / 2270 |
| 2.9.0 | Blue | 8 / 4 | 32 / 18 | 130 / 89 | 2996 / 2024 |
| 2.9.0 | Red | 5 / 3 | 30 / 15 | 126 / 78 | 3089 / 1816 |

The aggregate goal margin stayed at six. Blue controlled about 55% of
owned-ball ticks before and 62% after. Two matches per build do not
establish parity. Next isolate rig reach and slot order across more seeds
and team sizes. The baseline predates the half-time kickoff assertion.

For a fresh trial use a disposable Windows APPDATA under a directory named
sk29- followed by an identifier. Run Godot with
`--headless --fixed-fps 12 --path . --script res://test/regulation_check.gd`.
The test stops at regulation time. SK_SIZE selects the team size.
Use `test/boot_check.gd` at 60 Hz for the mirrored shield and cut checks.

## 2.8.0 · Training and season history

Open Training on Match Day for free play, a timed five-gate carry or five
finishing attempts. Pause and restart to try again. The club keeps the
fastest time and highest score locally.

Season shows the next opponent, the current table and up to ten completed
season summaries. Five recurring opponents use balanced, high-press or
deep-block tactics. Head-to-head records accumulate across seasons.
Boss duels no longer advance the league. An existing midseason save keeps
its points and starts collecting opponent history from the next result.

Tap Save Goal during an instant replay, then open Season → Saved Goals.
The latest ten bookmarks include a seekable overhead view of the ball
and both teams. Earlier metadata-only saves have no recorded movement.

### Two-process offline check

Use a clean disposable profile. The first process scripts five final scores
through the match timer, stages the drill outcomes and saves a sample replay.
The second reads those records and checks the screens and replay slider.
This tests the end-of-match and persistence paths without playing five
full-length matches.

```powershell
$env:APPDATA = Join-Path $env:TEMP ("season-qa-" + [guid]::NewGuid())
New-Item -ItemType Directory $env:APPDATA
New-Item -Force -ItemType Directory "$env:TEMP/SoloKick250"
$env:CHECK_READ = "0"
godot --headless --fixed-fps 60 --path . --script res://test/season_check.gd
$env:CHECK_READ = "1"
godot --resolution 960x540 --path . --script res://test/season_check.gd
```

## 2.7.0 · Team management

Open Tactics on Match Day, tap the pitch, or use the match setup panel.
Select an outfield position to cycle between Balanced, Hold position,
Join attack and Stay wide. Save Plan applies the instructions to the blue
bots in regular offline matches. Plans are shared across club profiles
and saved separately for 5v5, 7v7 and 11v11. Back discards unsaved edits.

From Pause, open Tactics / Subs. Pick a position, cycle the bench, then
choose Sub Now. Substitutions take effect immediately and last one match.
There are three changes. A starter can be replaced once. The controlled
player, goalkeeper, carrier and intended receiver cannot be replaced.
Other club profiles of the same role and three utility reserves are available.
The incoming player inherits the position and its instructions.

Corners offer a short option or a receiver at the near or far post.
Free kicks offer a short option or a target inside the box. The designated
receiver holds for up to three seconds. Aim manually to override the pass.

For the automated check, use a fresh temporary Windows APPDATA directory
whose name starts with `sheet-`. Run `godot --resolution 960x540 --path .
--script res://test/team_sheet_check.gd`. The test writes and reloads a
disposable profile. Screenshots go to the SoloKick250 folder under TEMP.

## 2.6.4 · Goalkeepers

Keepers face play during lateral steps and guard the near post against wide
carriers. The shot estimate uses velocity and gravity at the keeper plane.
A descending cross can trigger a high claim. Parried shots travel toward
the flank and away from goal. The keeper recovers with reduced reach for
0.26 seconds and can still stop a rebound. Before distributing, check
the receiver's space and the passing lane, then wait briefly if blocked.

Run `godot --headless --fixed-fps 60 --path . --script res://test/keeper_check.gd`.
The 38 scripted checks cover both directions at each goal, both rigs, a
second save, directed distribution past a marked outlet and high crosses.
The scenario calls the keeper decision directly for the first shot. The
general suite checks reaction delay separately. These are functional
checks, not match save-rate estimates. Save contact still uses the keeper's
reach volume. Animated hands follow the contact point independently.

## 2.6.3 · Close control and mobile input

- Turn on the ball with a planted step. Bots have time to carry in space.
- Aim with the stick and release Shoot to use the last direction. The blue
  guide previews a ground pass. Holding Shoot displays direction and power.
  The pass follows a predicted line and opponents can intercept it.
- Android Back closes the active overlay, pauses or resumes play, and
  prompts before exiting from home.
- Run `test/boot_check.gd` for both rigs, reversals, arm swing, backward
  shots, own goals and interceptions. Run `test/controls_check.gd` for
  the menu, pause stack and aim guide.
- Follow up with preferred-foot selection, shielding under pressure and
  a longer 30/60 FPS device comparison. Review resources retained at
  test shutdown on the desktop OpenGL renderer.

## 2.6.2 · Combination play

Short midfield and forward passes start a 1.85 s run beyond the receiver.
A third runner can attack the other channel. Losing the ball clears the runs.
The receiver scores open returns and third-player options after checking
the pass corridor. Pressure on a flank can trigger a switch to an unmarked
teammate. A wide carrier near goal can cut back to a central finisher.
Near the defending goal, a free midfielder or defender tracks the closest
off-ball threat. A 1.5 m preference for the current marker limits handoffs.

Run `godot --headless --path . --script res://test/solokick_check.gd`.
The ten new checks use staged positions and inspect targets and anchors.
They do not measure completed combinations in live play.
In 10 paired 5v5 trials of up to 720 ticks, blue/red shots were 12/14,
goals 1/1, final-third entries 20/34 and turnovers 120/120.
Repeat over full matches before tuning for side bias.

## 2.6.1 · Attacks and stadiums

[Results from 30 paired starts per format and preview checks](2.6.1-validation.md).
Full-match side swaps and the 7v7 final-third imbalance remain open.

## 2.6.0 · Match day

Playable scope

- Choose team size and approach on the home pitch. The highlighted position follows
  the selected profile. My Club opens the existing editor, roster and shop.
- 5v5 uses 1-2-1, 7v7 uses 3-2-1, 11v11 uses 4-3-3. Positions are relative to
  the attacking end. At half-time the wide lanes swap sides.
- Deep Block concedes the first line of pressure. Balanced provides a short outlet.
  High Press moves lines up and sends the near fullback forward. In the final minute
  of the second half the opposition adjusts risk according to the score.
- One presser, goal-side cover, a supporting midfielder and a runner have distinct
  tasks. The intended receiver has priority during the pass flight. Lane checks
  include the predicted positions of opponents.
- Ground control, steals, passes and shots use a boot volume. A two-bone modifier
  targets the ankle on supported rigs. The legacy fallback uses two local volumes.
  Keeper handling and headers have separate rules. Ground friction remains active
  between touches. The directional volume approximates the boot, not mesh triangles.
- Walk and run use separate changeover thresholds. Playback speed and yaw blend
  over time. A short wind-up buffers actions until contact or expiry.

### Design references

- [FIFA Training Centre, Defending as a unit](https://www.fifatrainingcentre.com/en/practice/elite-sessions/out-of-possession/defending-as-a-unit.php)
  informed the handoff between the first presser and covering player.
- [EA SPORTS FC gameplay notes](https://www.ea.com/en/games/ea-sports-fc/fc-25/news/pitch-notes-fc-25-gameplay-deep-dive)
  informed the separation of individual roles and team instructions.
- [Godot SkeletonModifier3D](https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html)
  describes applying a procedural correction after animation playback.

### Reproduce

Use isolated Godot user data for tests. Run from the project root.

```powershell
godot --headless --path . --script res://test/solokick_check.gd
godot --headless --fixed-fps 60 --path . --script res://test/boot_check.gd
godot --headless --fixed-fps 60 --path . --script res://test/offline_scrimmage.gd
godot --headless --path . --script res://test/match_day_check.gd
```

The scrimmage test defaults to 4,200 physics ticks per trial. Set SK_TICKS to
shorten a local sweep. Two seeds per size are smoke tests. Pass counts include attempted passes. Shot counts include headers and volleys.
Both are recorded at impact. Use full match event logging before balancing.

## Next offline releases

| Stage | Work | Acceptance check |
| --- | --- | --- |
| 2.6.1 | Record actual kicks, turnovers, shot quality, line height and heatmaps. Run paired fixtures with swapped squads, kickoff and ends. | At least 30 pairs per format. Investigate side bias with confidence intervals and replay the worst outliers. |
| 2.6.2 | Add wall passes, third-player movement, weak-side switches and a marking handoff at the box. | Script a 2v1, a 3v2 and a cutback. Check coverage, forward runs and passing lanes after turnovers. |
| 2.6.3 | Add preferred foot, inside and outside touches, planted support foot, shielding and turn animations. | Record each rig from both sides at 30 and 60 FPS. Check visible gaps, sliding and input latency. |
| 2.6.4 | Add goalkeeper set steps, near-post blocks, recovery after parries and directed distribution. | Replay matched shots from both sides, high crosses and rebounds. Measure second saves and own goals. |
| 2.7 | Extend the pitch editor to per-role instructions, bench changes and set-piece plays. Restyle the club and match setup panels. | Preserve existing saves. Verify small landscape screens, safe areas and back navigation. |
| 2.8 | Add offline training drills with feedback, persistent rivals, local season summaries and replay bookmarks. | Complete a season with the network disabled and verify save recovery after restart. |

Before shipping, repeat the sustained Android run on the final build with
11v11 and battery temperature, frame-time percentiles and memory measurements.
Online expansion is deferred.

### Validation on 2026-12-15

Godot 4.7.2 passed 153 general and tactical checks. The two rig tests passed
near-foot trapping, rejection of a distant shot, first impact, curved carry,
stop and running shot. Both recorded 14 contacts during 90 straight running
ticks. The rendered menu test passed navigation, format and plan selection.

Final CPU scrimmages used SK_TICKS=3600 and --fixed-fps 15 with 60 physics
steps per simulated second. The interval includes stoppages. Counts are blue/red.

| Format | Seed | Score | Pass attempts | Shots |
| --- | --- | --- | --- | --- |
| 5v5 | 11 | 0-0 | 28/22 | 2/1 |
| 5v5 | 47 | 0-0 | 29/33 | 2/0 |
| 7v7 | 11 | 0-1 | 26/22 | 0/1 |
| 7v7 | 47 | 1-0 | 33/27 | 2/0 |
| 11v11 | 11 | 0-0 | 24/33 | 0/1 |
| 11v11 | 47 | 0-0 | 36/42 | 0/1 |

11v11 progression in the final third remains a priority. Neither short trial
produced a blue shot. Compare full matches before changing global goalkeeper
difficulty. Android arm64 debug build 9 passed v2 and v3 signature verification.
On-device gameplay and thermal tests for this version remain pending.
