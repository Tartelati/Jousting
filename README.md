# Jousting

A Godot 4 remake of the classic Atari ST / Williams **Joust** arcade game.

## Features

- **Classic Joust Gameplay & Physics:** Flap-based flight, momentum, braking, screen wrapping, lance-height jousting, and knightless bird defeat fly-away.
- **Official Atari Wave Progression & 3-Tier Enemy AI:**
  - **Bounder** (500 pts), **Hunter** (750 pts, climbs above player), and **Shadow Lord** (1500 pts, fast aggressive hunter).
  - Egg-hatch promotion (`Bounder → Hunter → Shadow Lord`), escalating per-wave egg streaks (`250 → 500 → 750 → 1000`), and `+500` green mid-air catch bonus.
  - Extra life every `20,000` points (capped at 5).
  - **Survival Waves** (`+3000` no-death bonus), **Egg Waves** (every 5th wave), and **Pterodactyl Boss Waves** (Wave 8+ and 45s anti-stall).
- **Pterodactyl Boss:** Custom retro pixel-art boss with platform collision, horizontal lunge, and classic open-mouth weak spot (`1000` pts).
- **Atari ST Presentation & VFX:**
  - Crisp 6×8 pixel-art `ArcadeFont` HUD, yellow/green floating score popups, and wave intro banners (`WAVE 1 / PREPARE TO JOUST / BUZZARD BAIT!`).
  - Wave 3 **Burnable Bridge** set-piece with a 10-second animated wavy S-curve pixel flame tongue, glowing embers, and progressive plank collapse over instant-kill lava.
- **Audio System:** Centralized `SoundManager` supporting selectable **Normal** (retro YM2149-inspired footsteps, braking, egg, and Pterodactyl SFX) and **Mouth SFX** packs, plus menu/gameplay/game-over music.
- **Local & Online 2-Player Multiplayer:**
  - **Offline:** Single-player or local 2-player dynamic controller join.
  - **Online 2-Player (`ENetMultiplayerPeer`):** Dedicated Host/Join lobby from the Main Menu with automatic Internet & LAN IP display, one-click **Copy IP**, non-blocking UPnP port mapping, **Friendly Fire (PvP): ON / OFF** toggle, hybrid authority (Host-authoritative world + zero-latency Client P2 movement), non-blocking local pause overlay, and Host-driven rematch.

## Getting Started

1. Clone the repository: `git clone https://github.com/Tartelati/Jousting.git`
2. Open the project in Godot 4.7+ (or 4.4+).
3. Run the main scene (`F5`) to start the game.

### Playing Online (2 Players)

1. From the Main Menu, click **Online Multiplayer**.
2. **Host (Player 1):** Keep port `7777` (or pick any UDP port `1024–65535`) and click **Host Game**. Share your **LAN IP** (same Wi-Fi) or **Internet IP** (over the internet, using the **Copy IP** button).
3. **Friend (Player 2):** Enter the Host's IP and port `7777`, then click **Join Game**.
4. **Host:** Toggle **Friendly Fire** if desired and click **Start Match (Wave 1)**.

## Testing

Unit tests run with the [GUT](https://github.com/bitwes/Gut) framework (v9.4.0). Currently **14 test scripts / 90 tests / 381 assertions**.

Run the suite headlessly:

```bash
godot --headless --path . -s res://addons/gut/gut_cmdln.gd
```

- Tests live in `test/unit/`, configuration in `.gutconfig.json`.
- CI runs the suite on every push/PR (see `.github/workflows/tests.yml`).
- First run (local or CI) needs an asset import: `godot --headless --import --path .`

## Contributing

Contributions are welcome! Feel free to open issues or submit pull requests to improve the game.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
