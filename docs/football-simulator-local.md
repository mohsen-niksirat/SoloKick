# Football Simulator v1.1a local integration

The local archive contains 60 FBX files, 36 WAV files and 390 C# files. Selected audio, two static environment meshes and six retargeted actions are used. No Unity scripts or DLLs are executed. Keep the archive, imported assets and builds containing them outside public source control. The owner's confirmation covers local use. The package documentation on page 12 separately describes use of the stadium environment models.

## Rebuild locally

1. From the SoloKick project root run `py tools/import_football_audio.py "<path-to-unitypackage>"` with NumPy installed. It reads named WAV files only. It writes 23 mono clips under `assets/local_training/sounds/`.
2. Use the package's `Arts/TrainingField/Model/Other/AssetPack1.fbx` as input to `godot --headless --script res://tools/import_training_props.gd -- "<absolute-path-to-fbx>"`. The converter keeps only the Seat and Cone geometry, recenters the meshes and applies vertex colors.
3. Run `godot --headless --editor --import` and use a fresh temporary APPDATA containing `sk29-` for `godot --headless --script res://test/frame_contact_check.gd`.
4. For a clean public build, build from a checkout without the ignored local_training folder. The standard audio synthesizer and training markers work independently.

## In-game checks

- Close control training uses two cones per gate. Street Cage and Grand Stadium use two benches outside the sideline.
- Pass, cross, shot, slide, short whistle, long whistle, full time, woodwork, net and goalkeeper have distinct audio banks.
- Frame contacts are swept before goal detection. Back-net contact drives the localized mesh ripple and impact sound.
- The ball records its crossing point during swept movement and waits until the trailing edge clears the line. Run test/goal_line_check.gd with an isolated user path containing sk29-.

## Local animation libraries

Run `godot --headless --script res://tools/retarget_football.gd -- "<folder containing FBX files>"` after importing the two skins. Use Pass, DribbleNew, Running Backward, Scissor Kick, Goalkeeper Diving Save and GK BallSave Low (each with the .fbx extension). The tool removes horizontal root motion, retargets limb directions and bakes the two dive directions separately. It writes studio_motion.res and striker_motion.res in the ignored assets/local_training directory. Keep these libraries and builds containing them local.

Run test/football_motion_check.gd with an isolated user path containing sk29- to check both skeletons. Without the libraries the game uses the existing skin animations.

## Football Game Engine (Indie) local goalkeeper animations

The second Unity archive is a separate input. Keep its source files, converted libraries and local builds out of public source control. Use a temporary directory outside the project for the FBX files.

```powershell
py tools/extract_keeper_motion.py "<path-to-indie-unitypackage>" "$env:TEMP/sk297/gkfbx"
godot --headless --script res://tools/retarget_football.gd -- "$env:TEMP/sk297/gkfbx" keeper
```

The bake uses 13 selected sources for 16 clips on each rig. It selects individual takes, trims inactive frames, creates left and right variants and removes horizontal root motion. Only keepers on Studio and Striker load the optional *_keeper.res libraries. Without those files the existing keeper animation path remains available.

The AI requests a save based on predicted arrival, speed, height and lateral distance. The player controller confirms the contact and starts the distribution motion. The ball mesh follows the hand pose while the simulation continues to use its original possession coordinates. Replay snapshots include this visual offset.

Run test/football_motion_check.gd, test/keeper_tracking_check.gd, test/keeper_check.gd and test/replay_check.gd using an isolated user directory containing sk29-. Use 60 fixed frames per second for the tracking test. Check the output for any skipped local libraries.
