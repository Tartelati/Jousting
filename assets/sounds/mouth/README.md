# Mouth SFX drop folder

Drop your mouth-recorded sounds in this folder (or any subfolder). The
`SoundManager` scans it at startup, when the Options menu opens, and whenever
you switch the SFX Style option, so **no code changes are needed**.

## Filename convention

```
mouth_<checklist-id>_<description>_<variant>.wav
```

The `<checklist-id>` is the ID from `MOUTH-SFX-CHECKLIST.md` (lowercase), for
example:

| File | Replaces / drives |
|---|---|
| `mouth_pl12_flap_midair_v01.wav` | Player mid-air flap variation 1 |
| `mouth_pl12_flap_midair_v02.wav` | Player mid-air flap variation 2 |
| `mouth_en02_basic_flap_v01.wav` | Basic/bounder enemy flap |
| `mouth_ui02_button_click_v01.wav` | Menu button click |
| `mouth_hz01_lava_ambient_v01.wav` | Lava ambient loop |
| `mouth_cin02_spray_hiss_v01.wav` | Opening cinematic spray hiss |

- `mouth_` prefix is optional: `pl12_flap_midair_v01.wav` also works.
- Supported formats: `.wav`, `.ogg`, `.mp3`.
- Variants sharing the same ID (e.g. `_v01`, `_v02`, `_v03`) are picked at
  random, avoiding immediate repeats. If only one file exists for an ID, it is
  used every time.
- Loops (walk/fly/brake loops, lava ambient, bridge fire, egg hatching) should
  be recorded seamlessly; the manager enables forward looping automatically.
- Missing mouth files **fall back to the normal sound automatically**, so the
  Mouth option works even while your recordings are incomplete.

## Selecting the pack

In the Options menu (Main Menu → Options, or Pause → Options):

**Sound Effects Style**:
- **Normal SFX** — uses `assets/sounds/sfx/` placeholders as before.
- **Mouth SFX** — uses matching files from this folder, with Normal fallback.

The choice is saved in `user://audio_settings.cfg` and restored on next launch.

## Wired checklist IDs (current build)

These are the IDs the current code calls. Any other checklist ID can be added
later by calling `SoundManager.play_sfx("id_slug")` — it will resolve
`mouth_<id>_*.wav` automatically.

- Cinematic: `cin01`, `cin02`, `cin06`, `cin07`
- UI: `ui01`–`ui11`, `ui13`–`ui18` (hover/click via `wire_button`)
- Player: `pl01`, `pl03`, `pl04`, `pl05`, `pl07`, `pl08`, `pl11`, `pl12`, `pl14`, `pl16`, `pl17`, `pl19`, `pl23`, `pl24`, `pl25`
- Enemies: `en01`–`en11`, `en13`–`en17`, `en19`, `en21`, `en22`, `en25`
- Eggs / rescue: `eg01`–`eg09`, `eg11`, `eg12`
- Combat: `cb01`–`cb05`
- Score / waves: `fb01`–`fb08`
- Hazards / environment: `hz01`–`hz03`, `hz05`–`hz09`, `env10`, `env11`

### IDs currently satisfied by reuse (no separate file needed)

- `pl20` (player ↔ player side bounce) → record as `cb04`
- `pl21` (player ↔ enemy side bounce) → record as `cb03`
- `pl22` (joust win bounce) → record as `cb01`
- `pl26` (respawn materialize) → record as `pl01`
- `en20` (hatching rustle) → record as `eg06`
- `eg10` (egg collected while hatching) → record as `eg08`
- `cb06` (enemy ↔ enemy bounce) → record as `en17`
- `cb07` / `cb08` (stomp bounce) → record as `cb01`
- `fb11` (mid-game join) → record as `ui17`
- `fb12` (game over trigger) → record as `ui11`
- `env13` (enemy screen wrap) → reuse `pl19` if desired (not separately hooked)
- `mus05` / `mus06` → reuse `fb06` / `fb03`

### Checklist IDs not yet wired into the code (record later / optional)

- Cinematic: `cin03`, `cin04`, `cin05`
- UI: `ui12`
- Player: `pl02`, `pl06`, `pl09`, `pl10`, `pl13`, `pl15`, `pl18`, `pl27`
- Enemies: `en12`, `en18`, `en23`, `en24`, `en26` (and `en20` → use `eg06`)
- Eggs: `eg13`, `eg14`
- Score / HUD: `fb09`, `fb10`, `fb13`, `fb14`
- Hazards / environment: `hz04`, `env12`, `env13`, `env14`
- Music: `mus01`–`mus08` (the SFX Style option only switches sound effects)

See `MOUTH-SFX-CHECKLIST.md` for the full recording list, priorities, mouth
recipes and durations.
