# BE THE MONSTER

Godot 4 starter project for a Quest-focused multiplayer horror game.

## Current prototype systems
- Main menu with local test role buttons.
- Host lobby using ENet and a local-host join button.
- Server-side player list and role assignment when the host starts a match.
- One-map match setup: Backrooms (the map asset still needs to be uploaded into the project).
- Five-minute round timer and basic round-result state.
- Basic survivor caught/escaped state functions in the match manager.
- Temporary test arena and placeholder survivor dummies.
- Existing desktop movement test controls are retained; movement is not considered finished.
- Early OpenXR node setup only; Quest controller setup and export are not verified.

## Import
1. Download this repository as a ZIP and extract it.
2. In Godot 4, choose Import and select the extracted `project.godot`.
3. Open the project and press Run.

## Required assets
The Backrooms GLB is not in this repository yet. Upload `original_backrooms.glb` into a `maps` folder, then the project can be updated to load it as the actual level.
The monster GLB is also not in the repository yet. Upload `monster__rot.glb` into `models/monster__rot.glb`.

## Important limitations
This is still an untested prototype, not a finished multiplayer game.
- ENet hosting is only a connection foundation. The current Join button connects to `127.0.0.1`, which only works for a host on the same device. Public internet matchmaking, NAT traversal/relay, and dedicated hosting are not included.
- Player names and role assignment are synchronized, but player avatar spawning and player movement replication are not implemented.
- The survivor figures are local test dummies, not connected human player avatars.
- Grab and takedown interactions are local test behavior and are not yet synchronized to other players.
- Escape/caught functions exist in the match manager but are not yet connected to in-world survivor objectives or a complete round UI.
- Map voting is intentionally omitted while Backrooms is the only map.
- The GLB map and monster model must be uploaded and then wired into the scene.
- OpenXR controller profiles, full Quest setup, Android export, and on-device testing remain to be done.
- No Godot runtime/editor test has been performed on this code yet.
