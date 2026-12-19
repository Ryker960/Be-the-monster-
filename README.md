# BE THE MONSTER

A Godot 4 mobile-renderer starter project for a Quest-focused multiplayer horror game.

## Included in this first build
- A simple 3D test arena with placeholder survivor targets.
- Monster and survivor mode buttons.
- Desktop test controls: WASD, mouse look, E to grab/release, F for a non-graphic takedown placeholder.
- Initial ENet host/join code (local test only; internet matchmaking, relay/NAT traversal, and player replication are not implemented yet).
- OpenXR node setup when an initialized OpenXR interface is available.

## Import into Godot
1. Download this repository as a ZIP from GitHub.
2. Extract it.
3. In Godot 4, choose **Import** and select the extracted folder's `project.godot`.
4. Open the project and press **Run**.

## Add the monster model
Create a `models` folder in the project and copy your `monster__rot.glb` into it. The game looks for `res://models/monster__rot.glb` when starting Monster mode. Keep the original rig and animation names intact.

## Quest / OpenXR
This repository is a starter, not yet a complete Quest-ready VR export. Install/enable Godot's OpenXR support, configure the Android export template and Quest export settings, and test on-device. VR controller profiles, left/right hand grabbing, comfort settings, and full VR locomotion still need implementation and device testing.

## Multiplayer status
The Host/Join buttons currently provide an ENet connection foundation. Join currently targets `127.0.0.1` for local testing. A real online game still needs a configurable server address, replicated player scenes/state, lobby/role assignment, disconnect handling, and a reachable dedicated server or relay.

## Current prototype limitations
- Survivor figures are test dummies, not networked human player avatars.
- Grab/takedown interactions are local prototype behavior only.
- The attack is represented by a non-graphic takedown placeholder; no anatomical dismemberment system is included.
- The included model is not stored in this repository yet; add it using the instructions above.
