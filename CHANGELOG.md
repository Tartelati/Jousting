# Changelog

All notable changes implemented on `feature/audio-overhaul-mouth-sfx` are documented below.

## Online 2-Player Multiplayer
- Added `NetworkManager` autoload (`scripts/managers/network_manager.gd`) using `ENetMultiplayerPeer` (UDP, default port `7777`, max 1 client) with non-blocking UPnP port-mapping attempt and saved last IP/port preferences.
- Added **Hybrid Authority** sync:
  - Host (Peer 1 / Player 1) owns `WaveManager`, enemies, `Pterodactyl`, `RescueBird`, eggs, lava, combat outcomes, scores, lives, and Game Over, broadcasting 30 Hz entity snapshots and reliable event/HUD/SFX RPCs.
  - Client (Peer N / Player 2) simulates P2 movement/flapping locally using standard P1 controls and receives authoritative bounce/death/respawn RPCs.
- Added Online Lobby UI (`scenes/ui/online_lobby.tscn`, `scripts/ui/online_lobby.gd`) accessible from Main Menu with automatic Internet IP + LAN IP display, one-click **Copy IP**, **Friendly Fire (PvP): ON / OFF** Host toggle, and synchronized Wave 1 scene-ready handshake.
- Added online session lifecycle: non-blocking local pause overlay (`Resume` / `Leave Match`), dual-score Game Over screen with local high-score submission and Host-driven **Play Again (Both)**, and graceful disconnect teardown with notice banner on Main Menu.
- Added unit tests in `test/unit/test_network_manager.gd` (7 tests).

## Pterodactyl Boss & Atari Wave / Enemy AI Tiers
- Created custom retro pixel-art Pterodactyl sprite sheet (`assets/sprites/pterodactyl_sheet.png`) and boss scene/script (`scenes/entities/pterodactyl.tscn`, `scripts/entities/pterodactyl.gd`) with platform collision, horizontal lunge (`lunge_trigger_x = 195`), and open-mouth weak spot (`1000` pts), plus Wave 8+ and 45s anti-stall spawning.
- Updated `WaveManager` to official Atari/Williams Joust wave rosters (tighter counts: W1: 3, W2: 4, W3: 6, W4: 3+3, W5: 12 eggs, W6: 3+3, W7: 2+4, W8: 6 Hunters + Pterodactyl, W9+: capped at 6–8 with Shadow Lords).
- Differentiated 3 enemy tiers (`Bounder`, `Hunter`, `Shadow Lord`) with distinct speeds, climbing-above-player AI, classic point values (`500` / `750` / `1500`), and egg-hatch promotion (`Bounder → Hunter → Shadow Lord`).
- Fixed `scenes/entities/shadowlord.tscn` script binding (`enemy_hunter.gd` → `shadow_lord.gd`).
- Updated `ScoreManager` to classic scoring: extra life every `20,000` pts, escalating per-wave egg streaks (`250 → 500 → 750 → 1000`), and `+500` mid-air catch bonus.
- Added unit tests in `test/unit/test_pterodactyl.gd`.

## Atari ST Presentation, VFX & Audio
- Reworked `BurnableBridge` + `bridge_burn.gdshader` to a ~10-second Atari ST burn sequence with a 6-frame wavy S-curve pixel-art flame tongue, glowing embers, and progressive plank collapse.
- Added custom 6×8 pixel-art `ArcadeFont` (`scripts/ui/arcade_font.gd`) with Atari ST wave banners (`WAVE 1 / PREPARE TO JOUST / BUZZARD BAIT!`, `SURVIVAL WAVE`, `EGG WAVE`, `PTERODACTYL WAVE`), right-aligned yellow HUD scores, and 16px yellow/green floating score popups.
- Synthesized and wired Atari ST YM2149-inspired normal SFX (`footstep_1..3`, `brake_start`, `brake_loop`, `egg_collect`, `ptero_screech`, `ptero_lunge`, `ptero_defeat`) in `SoundManager`.

## Gameplay & Bug Fixes
- Fixed player death animation so the knightless bird zeroes collision layer/mask and disables combat/stomp/vulnerable/collection areas (cannot kill enemies, collect eggs, or carry enemies while dying).
- Fixed `find_safe_spawn_point()` to strictly ignore disabled/hidden platform spawn points.
- Fixed rescue bird to always spawn from the furthest screen edge relative to the hatching egg.
- Reserved spawn points while an enemy's spawn animation is playing to prevent overlapping spawns.
- Updated lava to detect players, enemies, and eggs (`mask = 13`), instant-kill enemies/destroy eggs, and added enemy lava-avoidance steering.
- Fixed `DebugOverlay` wave skipping (`find_wave_manager()`, `FOCUS_NONE` on buttons, clearing leftover enemies on Next Wave).
- Fixed Hunter left-facing flip bug, Shadow Lord screen wrap, Bounder missing `VulnerableArea`/`StompArea`, duplicate `SpawnManager.queue_spawn_batch()`, `SpawnManager.refresh_spawn_points()`, `ScoreManager` `MAX_HIGH_SCORES = 5` / `DEFAULT_LIVES = 3`, `respawn_delay` honor, and `true_opening.gd` cleanup.
