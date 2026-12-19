# Mouth-Only SFX Checklist — Joust Remake

> **Implementation status:** `SoundManager` and the Options → **Sound Effects Style**
> selector (Normal SFX / Mouth SFX) are implemented. Drop recordings into
> `assets/sounds/mouth/` named `mouth_<id>_<slug>_vNN.wav` — for example
> `mouth_pl12_flap_midair_v01.wav`. See `assets/sounds/mouth/README.md`.
> Missing mouth files automatically fall back to the normal sound.
>
> Complete inventory of every sound effect needed for an **"all SFX made by mouth"** mode.
> Researched against the current Godot project (`scripts/`, `scenes/`, `assets/sounds/`).
>
> Legend for **Status**:
> - **W** = currently wired and plays (replace existing placeholder with mouth version)
> - **M** = declared in `SoundManager.sfx_paths` but the file does not exist
> - **U** = `AudioStreamPlayer` node exists in a scene but nothing calls `.play()`
> - **N** = gameplay event exists but there is no audio hook at all
> - **P** = polish / ambient / optional; not tied to an existing event
>
> Priority: **P0** = core, heard in every session · **P1** = clearly expected feedback · **P2** = polish/ambient · **P3** = optional/future
>
> Recording specs and session workflow are at the end of this document.

---

## 0. Opening Cinematic & Menus

Current cinematic audio: one 7.4 s `spray-can-shaking-and-spraying-66933.ogg` (`CIN-01` + `CIN-02` replacement). The intro delay is 5.0 s and the `intro` animation is 10.5 s long.

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | CIN-01 | Spray-can shake / rattle | Opening starts; first 5 s `[W]` | Bed 5 s | 1 take · 5 s | "shk-shk-shk" cheek/tongue clicks + breathy shake, slight rattle | P1 |
| ☐ | CIN-02 | Spray-can continuous hiss | Letters spray in during `intro` animation `[W]` | Loop/bed | 1–2 takes · 10–16 s | Steady "sssshhhhh" with slight pressure changes; can be cut to 10.5 s | P1 |
| ☐ | CIN-03 | Spray burst accents | Punctuate J-O-U-S-T letters `[P]` | One-shot | 5 takes · 80–150 ms | Short "pssht" plosive + lip fizz | P2 |
| ☐ | CIN-04 | Letter reveal pop / whoosh | Each letter scales in `[P]` | One-shot | 3 takes · 100–250 ms | Mouth pop "boop/whoop" or lip bubble | P2 |
| ☐ | CIN-05 | Title reveal sting | `TitleFinal` appears at end `[P]` | One-shot | 1–2 takes · 300–800 ms | Rising hummed "da-da-daa" + small whoosh | P1 |
| ☐ | CIN-06 | Skip cinematic blip | Esc / `ui_cancel` `[N]` | One-shot | 1 take · 100–200 ms | Quick "bip" or lip whoosh | P3 |
| ☐ | CIN-07 | Cinematic → menu whoosh | Scene change to main menu `[N]` | One-shot | 1 take · 300–600 ms | Soft airy "fwoosh" | P3 |
| ☐ | UI-01 | Menu button hover / focus | All menu buttons `[N]` | One-shot | 2–3 takes · 40–90 ms | Tiny tongue click "tk" or soft "bip" | P1 |
| ☐ | UI-02 | Menu button click / confirm | Start, Options, Quit, Back, Restart, Main Menu, Submit `[N]` | One-shot | 2–3 takes · 100–200 ms | Lip pop "pop/bop" or short "blip" | P1 |
| ☐ | UI-03 | Menu back / cancel | Back button, closing options `[N]` | One-shot | 1–2 takes · 100–150 ms | Descending "bwip" | P2 |
| ☐ | UI-04 | Options menu open | Options pressed `[N]` | One-shot | 1 take · 150–250 ms | Upward "fwip" | P2 |
| ☐ | UI-05 | Options menu close | Options closed `[N]` | One-shot | 1 take · 150–250 ms | Downward "fwop" | P2 |
| ☐ | UI-06 | Slider notch / tick | Volume sliders dragged `[N]` | One-shot | 1–2 takes · 30–60 ms | Tongue click "tk" (throttle in code; drag fires many events) | P2 |
| ☐ | UI-07 | Volume preview blip | After slider change; one per bus `[N]` | One-shot | 3 takes (Master / Music / SFX) · 120–200 ms | Clear hummed "beee" or "bip" at three pitches | P2 |
| ☐ | UI-08 | Pause open sting | `pause_game()` `[N]` | One-shot | 1 take · 200–400 ms | Descending hum "bwoo" or record-stop | P1 |
| ☐ | UI-09 | Pause close / resume | `resume_game()` `[N]` | One-shot | 1 take · 200–300 ms | Ascending "bwee" | P1 |
| ☐ | UI-10 | Quit to main menu transition | Pause menu Quit `[N]` | One-shot | 1 take · 300–500 ms | Airy descending whoosh | P2 |
| ☐ | UI-11 | Game over sting | `game_manager.game_over()` → `play_sfx("game_over")` `[M]` | One-shot | 1–2 takes · 1.5–3 s | Descending "dun-dun-dunnn" or "bwaaah"; replaces missing `game_over.wav` | P0 |
| ☐ | UI-12 | Game over screen fade-in | Fade tween in `game_over.gd` `[P]` | One-shot | 1 take · 0.5–1 s | Low soft whoosh | P3 |
| ☐ | UI-13 | Name entry keystroke | Typing high-score name `[N]` | One-shot | 3 takes · 30–60 ms | Mouth click "tk/top"; randomize | P3 |
| ☐ | UI-14 | Submit name confirm | SubmitNameButton `[N]` | One-shot | 1 take · 200–400 ms | Hummed "ding" / two-note "di-ding" | P2 |
| ☐ | UI-15 | Play Again / Restart transition | Restart button `[N]` | One-shot | 1 take · 300–600 ms | Whoosh + rising hum | P2 |
| ☐ | UI-16 | Main Menu transition from game over | Main Menu button `[N]` | One-shot | 1 take · 300–500 ms | Same family as UI-10 | P2 |
| ☐ | UI-17 | Player joined notification | Controller START mid-game `[N]` | One-shot | 1 take · 300–600 ms | Two-note "ta-da" or friendly "hey!" | P1 |
| ☐ | UI-18 | High score qualified / new high score | If score qualifies in game over `[P]` | One-shot | 1 take · 500–1000 ms | Sparkle hum arpeggio | P3 |

---

## 1. Player (Knight) Sounds

Player has 4 speed levels (0–3), states `IDLE / WALKING / FLYING / BRAKING / DEFEATED`, spawn animation `P%d_spawn`, and defeat flight on a knightless bird. `WalkingAudioPlayer` and `FlyingAudioPlayer` are referenced by `player.gd` but **do not exist in `player.tscn`**.

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | PL-01 | Player spawn / materialize | Initial spawn and respawn (`P%d_spawn`) `[N]` | One-shot | 2 takes · 0.5–1 s | Rising hum/whistle "wrrrp-shh" | P0 |
| ☐ | PL-02 | Invincibility grace shimmer | Post-spawn grace timer `[P]` | Loop ~1–2 s | 1 take · 1–2 s | High soft hum "hmmmm" | P3 |
| ☐ | PL-03 | Footstep loop — speed level 1 | Walking, speed 1; replaces missing `WalkingAudioPlayer` `[N]` | Loop | 4 single steps + 1 loop · 100–180 ms/step | Soft armored "tk-dum" / "tep"; loop 2–4 steps | P0 |
| ☐ | PL-04 | Footstep loop — speed level 2 | Walking, speed 2 (pitch currently ×1.4 in code) `[N]` | Loop | 4 steps + loop · 100–160 ms | Same family, brighter/faster | P0 |
| ☐ | PL-05 | Footstep loop — speed level 3 | Walking, speed 3 (pitch ×1.8) `[N]` | Loop | 4 steps + loop · 90–150 ms | Heaviest/fastest "t-tk-dum" | P0 |
| ☐ | PL-06 | Walk start / accelerate accent | Speed level increases while walking `[P]` | One-shot | 2 takes · 100–200 ms | Extra "tep" or gear-ish "tch" | P3 |
| ☐ | PL-07 | Brake / skid start | Entering `BRAKING` `[N]` | One-shot | 2 takes · 200–400 ms | Rolled-R "skrrrt" + hiss | P1 |
| ☐ | PL-08 | Brake / skid loop | While in `BRAKING` `[N]` | Loop | 1 take · 0.4–0.8 s | Sustained "shhhkrrt" | P1 |
| ☐ | PL-09 | Brake finish / stop | Leaving `BRAKING` `[N]` | One-shot | 1 take · 100–200 ms | Final "tk" | P2 |
| ☐ | PL-10 | Turn / pivot step | Direction reversal `[P]` | One-shot | 2 takes · 100–150 ms | Boot scuff "sh-tk" | P3 |
| ☐ | PL-11 | Takeoff flap | Ground → `FLYING`; plays `FlapSound` (0.31 s placeholder) `[W]` | One-shot | 3–4 takes · 150–300 ms | "fwup" (lip burst + exhale) | P0 |
| ☐ | PL-12 | Mid-air flap | Flap pressed in flight; `[W]` existing `flapsound.wav` | One-shot | 4–5 takes · 120–250 ms | "pf / fwap / bup" variation set | P0 |
| ☐ | PL-13 | Held-flap / second flap variation | Held flap plays `P%d_Flap2` animation `[N]` | One-shot | 2 takes · 150–300 ms | Double "fw-fwup" | P2 |
| ☐ | PL-14 | Flying loop (wing flutter / wind) | Any `FLYING` state; missing `FlyingAudioPlayer` `[N]` | Loop | 1–2 takes · 0.6–1.2 s | Low lip trill "frrrrr" + soft wind; must loop seamlessly | P0 |
| ☐ | PL-15 | Flying speed air whoosh | Speed levels 1–3 `[P]` | One-shot/layer | 3 takes · 200–400 ms | Short "fwshh" building in brightness | P3 |
| ☐ | PL-16 | Landing thud | `FLYING` → grounded `WALKING` `[N]` | One-shot | 2–3 takes · 150–300 ms | Chest "dum" + "t" | P1 |
| ☐ | PL-17 | Wall bump / bonk | Walking into vertical wall (`collision_sound.wav` placeholder) `[W]` | One-shot | 2–3 takes · 150–300 ms | "bonk" + short armor rattle | P1 |
| ☐ | PL-18 | Ceiling bonk | Flying into ceiling `[P]` | One-shot | 1–2 takes · 150–300 ms | Higher-pitched PL-17 | P3 |
| ☐ | PL-19 | Screen-wrap whoosh | Wrapping left/right edges `[P]` | One-shot | 1–2 takes · 200–400 ms | Quick "whip/whoop" | P2 |
| ☐ | PL-20 | Player ↔ player side collision | Bounce off another player `[W]` (uses collision_sound) | One-shot | 2–3 takes · 200–350 ms | Armor "klank" + body thud | P1 |
| ☐ | PL-21 | Player ↔ enemy side bounce | Side collision bounce `[W]` | One-shot | reuse CB-03 | — | P1 |
| ☐ | PL-22 | Joust win bounce / impact | Player above enemy; `velocity.y` bounce `[W]` | One-shot | reuse CB-01 | — | P0 |
| ☐ | PL-23 | Player death cry / knockout | `die()` → `set_state(DEFEATED)`; `death_sound.wav` placeholder `[W]` | One-shot | 1–2 takes · 0.5–1 s | Descending "aaaooow" + armor clatter | P0 |
| ☐ | PL-24 | Knightless bird fly-away | `DEFEATED` bird flies off-screen (up to 4 s) `[N]` | One-shot or loop | 1–2 takes · 1–2 s | Nasal "kraa-kraa" squawk + fading wing flaps | P1 |
| ☐ | PL-25 | Final death / last life lost | No lives left → permanent death `[P]` | One-shot | 1 take · 1–2 s | Longer falling "ohhhh" or extra sad squawk | P2 |
| ☐ | PL-26 | Respawn materialize | Respawn spawn animation `[N]` | One-shot | REUSE PL-01 (optional 2nd variant) | — | P1 |
| ☐ | PL-27 | Idle breathing / armor settle | `IDLE` state `[P]` | Loop or one-shot | 1 take · 1–2 s | Quiet breath + tiny armor creak | P3 |

---

## 2. Enemy Sounds

Three enemy archetypes: **basic/bounder** (`enemy_base` / `enemy_bounder`, 100 pts, slow), **hunter** (200 pts, chases player), **shadow lord** (200/150 pts, fastest, deeper). All have `fly`, `walk`, `spawn`, `hatching` animations. Hatch timer: **3.0 s basic**, **5.0 s bounder/hunter/shadowlord**.
All enemy scenes contain `FlapSound`, `CollisionSound`, `DeathSound` nodes, but **no script ever calls `.play()` on them** (`enemy_base.tscn` has placeholder streams; bounder/hunter/shadowlord copies have empty streams).

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | EN-01 | Enemy spawn-in materialize | `spawn` animation at spawn `[N]` | One-shot | 2–3 takes · 0.4–0.8 s | "pfft / woop" poof, darker than player spawn | P1 |
| ☐ | EN-02 | Basic/bounder flap | Flying random flap `FlapSound` `[U]` | One-shot | 4 takes · 150–250 ms | Light "fwip / pft" | P0 |
| ☐ | EN-03 | Hunter flap | Flying chase flap `FlapSound` `[U]` | One-shot | 4 takes · 150–250 ms | Sharper aggressive "fwap" | P0 |
| ☐ | EN-04 | Shadow lord flap | Flying chase flap `FlapSound` `[U]` | One-shot | 4 takes · 200–350 ms | Deeper "fwomp" / throaty | P0 |
| ☐ | EN-05 | Basic flying loop | While flying `[P]` | Loop | 1 take · 0.5–1 s | Quiet flutter "frrr" | P2 |
| ☐ | EN-06 | Hunter flying loop | While flying `[P]` | Loop | 1 take · 0.5–1 s | Tense flutter + hiss | P2 |
| ☐ | EN-07 | Shadow lord flying loop | While flying `[P]` | Loop | 1 take · 0.6–1.2 s | Low growl hum + slow flutter | P2 |
| ☐ | EN-08 | Basic/bounder footsteps | Walking animation `[N]` | Loop + singles | 4 steps + loop · 100–200 ms | "tip-tap" | P2 |
| ☐ | EN-09 | Hunter footsteps | Walking animation `[N]` | Loop + singles | 4 steps + loop · 90–160 ms | Quick sharp "tik-tik" | P2 |
| ☐ | EN-10 | Shadow lord footsteps | Walking animation `[N]` | Loop + singles | 4 steps + loop · 120–220 ms | Heavy "tump-tump" | P2 |
| ☐ | EN-11 | Enemy walk takeoff flap | `WALKING` → `FLYING` `[N]` | One-shot | 2–3 takes · 150–300 ms | Per type optional; reuse EN-02/03/04 pitch | P2 |
| ☐ | EN-12 | Enemy turn / squawk | Direction flip / wall turn `[P]` | One-shot | 2 takes · 100–250 ms | Short "kree?" | P3 |
| ☐ | EN-13 | Basic defeat cry | `defeat()` → EGG; `DeathSound` `[U]` | One-shot | 2 takes · 300–600 ms | Startled rising "kree!" then poof | P0 |
| ☐ | EN-14 | Hunter defeat cry | `defeat()` → EGG; `DeathSound` `[U]` | One-shot | 2 takes · 300–600 ms | Cut-off aggressive screech | P0 |
| ☐ | EN-15 | Shadow lord defeat cry | `defeat()` → EGG; `DeathSound` `[U]` | One-shot | 2 takes · 300–700 ms | Low guttural "gwaar" | P0 |
| ☐ | EN-16 | Enemy → egg transform poof | Instant state change to EGG `[N]` | One-shot | 2 takes · 200–400 ms | "poof" + lip pop | P0 |
| ☐ | EN-17 | Enemy ↔ enemy collision bounce | Flying bounce / walking turn-around `CollisionSound` `[U]` | One-shot | 2–3 takes · 150–300 ms | "bonk / bap" | P1 |
| ☐ | EN-18 | Enemy hit reaction (survives) | Combat bounce without defeat `[P]` | One-shot | 2 takes · 100–200 ms | Small grunt "oof" | P3 |
| ☐ | EN-19 | Enemy despawn / fall off-screen | `death_y_threshold` cleanup `[P]` | One-shot | 1 take · 300–600 ms | Fading "whoo" | P3 |
| ☐ | EN-20 | Egg hatching-state rustle / distress | `HATCHING` state (3 s / 5 s timer) `[N]` | Loop/sequence | 2 takes · 3 s and 5 s | Muffled "krr-krr" + tiny cheeps | P1 |
| ☐ | EN-21 | Post-hatch "waving" distress call | `hatching` animation ends → `waving` (basic only) `[N]` | One-shot | 1–2 takes · 0.5–1 s | "cheep-cheep!" waving panic | P1 |
| ☐ | EN-22 | Enemy rescued / returns to flight | `rescue_from_hatching()` `[N]` | One-shot | 1 take · 300–600 ms | Relieved chirp + flap | P1 |
| ☐ | EN-23 | Hunter aggro screech | Optional chase/ambient cue `[P]` | One-shot | 1–2 takes · 200–500 ms | Sharp "skreee" | P3 |
| ☐ | EN-24 | Shadow lord growl / taunt | Optional ambient cue `[P]` | One-shot | 1–2 takes · 300–800 ms | Low throat growl | P3 |
| ☐ | EN-25 | Enemy landing thud | Flying → walking on floor `[N]` | One-shot | 1–2 takes · 120–250 ms | Light "tup" | P2 |
| ☐ | EN-26 | Enemy wall bump | Walking into wall `[P]` | One-shot | reuse EN-17 | — | P3 |

---

## 3. Eggs, Hatching & Rescue Bird

Egg physics: bounces up to 5 times with damping; settles then starts `HATCHING` (3 s basic / 5 s others) → hatch animation → spawns rescue bird → bird touches egg and enemy returns to `FLYING`.
Collecting an egg (`collect_egg`) looks for a `CollectionSound` node, but **no enemy scene contains one**, so collection is silent.

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | EG-01 | Egg spawn drop / pop | Egg wave spawns 15–25 eggs `[N]` | One-shot | 2–3 takes · 150–300 ms | Wet "plop/pok"; code should throttle/reuse | P1 |
| ☐ | EG-02 | Egg bounce — soft (bounces 1–2) | `process_egg` low bounce `[N]` | One-shot | 3 takes · 100–180 ms | Hollow "tok" | P1 |
| ☐ | EG-03 | Egg bounce — medium (bounces 3–4) | `egg_bounce_count` mid `[N]` | One-shot | 3 takes · 120–220 ms | "tock" + faint crack | P1 |
| ☐ | EG-04 | Egg bounce — hard (bounce #5 / high speed) | Hard impact `[N]` | One-shot | 3 takes · 150–250 ms | "krak-tok" | P1 |
| ☐ | EG-05 | Egg settle tap | Bounce stops, velocity zeroed `[N]` | One-shot | 1–2 takes · 80–150 ms | Soft "tk" | P2 |
| ☐ | EG-06 | Egg hatch timer crackle / rustle | `hatching` timer runs (3 s / 5 s) `[N]` | Loop/sequence | 2 takes (3 s, 5 s) | "krrrk ... tik ... krrk" | P1 |
| ☐ | EG-07 | Egg hatch burst / shell crack | `hatch_timer` timeout, `hatching` anim `[N]` | One-shot | 1–2 takes · 300–600 ms | "krrak!" + rising cheep | P0 |
| ☐ | EG-08 | Egg collect grab / pop | `collect_egg()`; `CollectionSound` `[N]` | One-shot | 2–3 takes · 150–300 ms | "nyum/pop" + small sparkle; missing `egg_collect.wav` | P0 |
| ☐ | EG-09 | Air-catch bonus sparkle | `egg_has_touched_ground == false` `[N]` | One-shot | 1–2 takes · 300–600 ms | Rising hummed "ding-ding" | P1 |
| ☐ | EG-10 | Egg collect while hatching | `HATCHING` collectable `[N]` | One-shot | REUSE EG-08 | — | P1 |
| ☐ | EG-11 | Rescue bird fly-by | Spawns at screen edge, flies to egg `[N]` | One-shot/loop | 1–2 takes · 1–2 s | "kwaa-kwaa" + glide whoosh | P1 |
| ☐ | EG-12 | Rescue bird rescue success | Bird reaches egg; enemy resumes flight `[N]` | One-shot | 1 take · 300–600 ms | Poof + happy chirp | P1 |
| ☐ | EG-13 | Rescue bird spawn whoosh | Egg hatch in progress `[P]` | One-shot | 1 take · 200–300 ms | Edge whoosh (optional if EG-11 covers) | P3 |
| ☐ | EG-14 | Egg / lava sizzle | Egg falls into lava (if reachable) `[P]` | One-shot | 1 take · 400–700 ms | "pssshh" + small pop | P3 |

---

## 4. Combat & Collisions

Joust resolution in `player.gd` / `enemy_base.gd`:
- Player above enemy with downward relative velocity → enemy `defeat()` (egg) + player bounce (`collision_sound.wav`).
- Enemy above player with downward relative velocity → player `die()`.
- Otherwise → side bounce (player & enemy pushed apart) + `collision_sound.wav`.
- PvP: stomp kills the other player; side collision bounces both.

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | CB-01 | Joust clash — player wins | Player falls onto enemy → `defeat()` `[W]` (collision_sound) | One-shot | 2–3 takes · 250–500 ms | "thwack/kapow" + short grunt | P0 |
| ☐ | CB-02 | Joust clash — enemy wins | Enemy stomps player → `die()` `[N]` | One-shot | 2 takes · 250–500 ms | "bam" + death yelp (PL-23 overlays) | P0 |
| ☐ | CB-03 | Side bounce — player ↔ enemy | Neither above → both bounce `[W]` | One-shot | 2–3 takes · 200–350 ms | "bonk/boing" + armor | P0 |
| ☐ | CB-04 | Side bounce — player ↔ player | `handle_collisions` player-vs-player `[W]` | One-shot | 2–3 takes · 200–350 ms | "klank" armor collision | P1 |
| ☐ | CB-05 | PvP stomp kill | Player stomps another player `[N]` | One-shot | 1–2 takes · 300–600 ms | "stomp" + PL-23 death cry | P1 |
| ☐ | CB-06 | Enemy ↔ enemy bounce | Enemy combat areas collide `[U]` | One-shot | 2–3 takes · 150–300 ms | "bap" | P1 |
| ☐ | CB-07 | Successful stomp bounce | Player bounces off vulnerable area `[N]` | One-shot | REUSE CB-01 | — | P1 |
| ☐ | CB-08 | Enemy bounce off player stomp area | Player stomp area overlaps enemy `[N]` | One-shot | REUSE CB-01 | — | P1 |

---

## 5. Scoring, Waves, HUD & Feedback

`ScoreManager` has no audio hooks. `WaveManager` emits `wave_started` / `wave_completed`; HUD listens to `wave_started` only visually. `points` dict defines `enemy_basic`, `enemy_hunter`, `shadow_lord`, `egg_collect`, `wave_complete` (the latter is not currently awarded in code, but the SoundManager key exists).

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | FB-01 | Score tick / point blip | Any `score_changed` `[P]` | One-shot | 1–2 takes · 40–80 ms | "bip / tik"; throttle to avoid spam | P2 |
| ☐ | FB-02 | Bonus text pop / Air Catch | `bonus_awarded` signal, "BONUS +100!" `[N]` | One-shot | 1–2 takes · 300–600 ms | "ding!" + rising hum (can reuse EG-09) | P1 |
| ☐ | FB-03 | Extra life award (every 2000 pts) | `lives_changed` when a life is gained `[N]` | One-shot | 1 take · 600–1200 ms | Rising "ta-da-da-ding" / mouth 1-up arpeggio | P1 |
| ☐ | FB-04 | Life lost blip | `lives_changed` when a life is lost `[P]` | One-shot | 1 take · 150–300 ms | Descending "bwoop" | P2 |
| ☐ | FB-05 | Wave start banner sting | `wave_started` banner `[N]` | One-shot | 1–2 takes · 400–800 ms | Two-note "da-daa" or mouth horn | P1 |
| ☐ | FB-06 | Wave complete jingle | `wave_completed` `[N]`; `wave_complete.wav` missing `[M]` | One-shot | 1 take · 700–1500 ms | Fanfare "da-da-da-daaa" | P1 |
| ☐ | FB-07 | Egg bonus wave start sting | Every 5th wave egg wave `[N]` | One-shot | 1 take · 700–1500 ms | Quirky rising jingle / "eggy" hum | P2 |
| ☐ | FB-08 | Next-wave countdown ticks | 3 s delay in `wave_finished()` `[P]` | One-shot ticks | 3 takes · 50–100 ms | Tick-tick-tock | P3 |
| ☐ | FB-09 | Banner slide/fade whoosh | Wave label tween `[P]` | One-shot | 2 takes · 300–600 ms | Soft "fwip" in, "fwop" out | P3 |
| ☐ | FB-10 | High score notification | Qualifies / new high score `[P]` | One-shot | 1 take · 500–1000 ms | Sparkle arpeggio (reuse UI-18) | P3 |
| ☐ | FB-11 | Mid-game player join | Controller START adds player `[N]` | One-shot | REUSE UI-17 | — | P1 |
| ☐ | FB-12 | Game over trigger | All players out of lives `[M]` | One-shot | REUSE UI-11 | — | P0 |
| ☐ | FB-13 | Lives HUD icon pop | Life indicator updates `[P]` | One-shot | 1 take · 80–150 ms | Tiny "pop" | P3 |
| ☐ | FB-14 | Score count-up ticks | Optional HUD roll `[P]` | One-shot | 1 take · 30–50 ms | Soft "tk" | P3 |

---

## 6. Hazards & Environment

Lava hazard (`lava.gd`) kills players (`die()`) and converts enemies to eggs (`defeat(1, false)`), currently with no sound. Burnable bridge (`burnable_bridge.gd`): burns once at wave 3 over `burn_duration = 4.0 s` with two flame fronts from screen edges to centre; restores at bonus waves. `platform1` hides from wave 3, `platform2` from wave 4, all restore on every 5th wave. There is no audio code for any of these.

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | HZ-01 | Lava ambient bubbling | Level background bed `[N]` | Seamless loop 4–8 s | 1–2 takes · 6–10 s | Low "blub-blub" bubbles + faint hiss | P2 |
| ☐ | HZ-02 | Player lava sizzle / plunge | Player enters lava + `die()` `[N]` | One-shot | 2 takes · 0.6–1.2 s | "bwomp" + loud "psssshhh" | P1 |
| ☐ | HZ-03 | Enemy lava plunge / poof | Enemy enters lava → `defeat()` `[N]` | One-shot | 2 takes · 0.4–0.8 s | Low "blup" + short sizzle | P1 |
| ☐ | HZ-04 | Lava bubble accents | Random ambient pops `[P]` | One-shot | 4 takes · 150–400 ms | "bloop / plop" | P3 |
| ☐ | HZ-05 | Bridge ignition | `start_burn()` at wave 3 `[N]` | One-shot | 1–2 takes · 0.3–0.6 s | "fwoosh" + rising hum | P1 |
| ☐ | HZ-06 | Bridge fire burn loop | `burn_duration` 4 s, two flame fronts `[N]` | 4 s one-shot or loop | 1–2 takes · 4 s | Lip-trill "frrrrrr" + crackles | P1 |
| ☐ | HZ-07 | Bridge plank snap / crack | Collision segments collapse progressively `[N]` | One-shot | 3–4 takes · 120–300 ms | Tongue click + "krak" | P1 |
| ☐ | HZ-08 | Bridge final collapse / burnt | `_finish_burn()`, `burnt` signal `[N]` | One-shot | 1 take · 0.5–0.9 s | "krraaash" + low thud | P1 |
| ☐ | HZ-09 | Bridge restore / rebuild | `restore()` on bonus wave `[N]` | One-shot | 1 take · 0.5–0.9 s | Reverse whoosh "fwip" + shimmer | P2 |
| ☐ | ENV-10 | Platform vanish | `platform1` wave ≥3, `platform2` wave ≥4 `[N]` | One-shot | 1–2 takes · 200–400 ms | "poof / whoop" downward | P1 |
| ☐ | ENV-11 | Platform reappear | Bonus wave reset `[N]` | One-shot | 1–2 takes · 200–400 ms | "pop / whoop" upward | P1 |
| ☐ | ENV-12 | Arena wind / ambience bed | Level background `[P]` | Seamless loop 6–12 s | 1 take · 6–12 s | Very soft breathy hum/wind | P3 |
| ☐ | ENV-13 | Enemy screen-wrap whoosh | Enemy wraps edge `[P]` | One-shot | 1 take · 200–400 ms | REUSE PL-19 | P3 |
| ☐ | ENV-14 | Fall-off-screen fading cry | Enemy falls below viewport `[P]` | One-shot | 1 take · 300–600 ms | Reuse EN-19 | P3 |

---

## 7. Music & Long Beds — only if the mode also makes music with the mouth

If the mouth mode is **SFX-only**, these can keep the existing music. If it is **all audio**, these are needed too.

| Done | ID | Sound to record | Trigger / Status | Loop? | Takes · length | Mouth recipe / notes | Pri |
|---|---|---|---|---|---|---|---|
| ☐ | MUS-01 | Main menu theme | `main_menu.gd` → `play_music("menu")` `[W]` placeholder 17 s | Seamless loop | 17 s+ loop | Beatbox groove + hummed melody; replaces `mainmenumusic_placeholder.ogg` | P2 |
| ☐ | MUS-02 | Gameplay theme | `GameManager` calls `play_music("gameplay")`, path commented out `[M]` | Seamless loop | 30–60 s loop | Rhythmic beatbox + hummed bassline; avoid fatigue | P2 |
| ☐ | MUS-03 | Egg / bonus wave theme layer | Every 5th wave `[P]` | Loop | 15–30 s | Lighter, bouncy variation | P3 |
| ☐ | MUS-04 | Game over theme | `game_over.gd` plays `play_music("game_over")`, path commented out `[M]` | One-shot or loop | 3–5 s jingle or 15–30 s loop | Somber descending hum | P2 |
| ☐ | MUS-05 | Wave complete fanfare | REUSE FB-06 `[P]` | One-shot | — | — | P3 |
| ☐ | MUS-06 | Extra-life jingle | REUSE FB-03 `[P]` | One-shot | — | — | P3 |
| ☐ | MUS-07 | Opening cinematic bed | Cinematic 5 s delay + 10.5 s animation `[P]` | One-shot | 15 s | Rhythmic beatbox under spray-can ambience | P3 |
| ☐ | MUS-08 | Pause ambience / music duck | Pause state `[P]` | Loop | 5–10 s | Soft hum bed | P3 |

---

## 8. Current Project Audio Audit (What Exists vs. What Is Broken)

### 8.1 `SoundManager.sfx_paths` keys vs. actual files

| Key | Declared path | File exists? | Notes |
|---|---|---|---|
| `flap` | `res://assets/sounds/sfx/flap.wav` | ❌ Missing | Actual player flap is wired directly in `player.tscn` as `flapsound.wav` |
| `collision` | `res://assets/sounds/sfx/collision.wav` | ❌ Missing | Actual `collision_sound.wav` used directly in scenes |
| `defeat` | `res://assets/sounds/sfx/defeat.wav` | ❌ Missing | No trigger call |
| `egg_collect` | `res://assets/sounds/sfx/egg_collect.wav` | ❌ Missing | No trigger call; `collect_egg` checks nonexistent `CollectionSound` node |
| `player_death` | `res://assets/sounds/sfx/player_death.wav` | ❌ Missing | Actual `death_sound.wav` used directly in `player.tscn` |
| `wave_complete` | `res://assets/sounds/sfx/wave_complete.wav` | ❌ Missing | No trigger call |
| `game_over` | `res://assets/sounds/sfx/game_over.wav` | ❌ Missing | **Called** by `game_manager.game_over()` → `load()` fails and pushes error |

### 8.2 Music keys

| Key | Declared? | Reality |
|---|---|---|
| `menu` | ✅ | `mainmenumusic_placeholder.ogg` plays on main menu |
| `gameplay` | ❌ commented out | `game_manager.gd` calls `play_music("gameplay")` → `"Music not found"` error |
| `game_over` | ❌ commented out | `game_over.gd` calls `play_music("game_over")` → `"Music not found"` error |

### 8.3 Existing placeholder sound files (all to be replaced by mouth takes)

| File | Length | Used by |
|---|---|---|
| `assets/sounds/sfx/flapsound.wav` | 0.31 s | Player `FlapSound` |
| `assets/sounds/sfx/collision_sound.wav` | 0.49 s | Player `CollisionSound`, enemy `CollisionSound` (enemy unused) |
| `assets/sounds/sfx/death_sound.wav` | 0.51 s | Player `DeathSound` |
| `assets/sounds/sfx/enemy_flap.wav` | 0.55 s | `enemy_base.tscn` `FlapSound` — never triggered |
| `assets/sounds/sfx/enemy_death.wav` | 0.97 s | `enemy_base.tscn` `DeathSound` — never triggered |
| `assets/sounds/sfx/spray-can-shaking-and-spraying-66933.ogg` | 7.41 s | Opening cinematic `SpraySound` |
| `assets/sounds/music/mainmenumusic_placeholder.ogg` | 16.99 s | Menu music |

### 8.4 Silent events / holes found in code

- `player.tscn` has no `WalkingAudioPlayer` or `FlyingAudioPlayer`, although `player.gd` does `@onready var walking_audio = $WalkingAudioPlayer` and `$FlyingAudioPlayer`. No walk/fly audio can play.
- Enemy `FlapSound`, `CollisionSound`, `DeathSound` nodes exist in all enemy scenes but **nothing ever calls `.play()`**.
- Enemy `collect_egg()` checks `has_node("CollectionSound")` but no enemy scene has that node → egg collection always silent.
- Egg bounce, egg settle, hatching timer, hatch burst, rescue bird, and enemy "waving" animation have no sound code.
- Lava has no sound code (neither ambient nor death/plunge).
- Burnable bridge has no sound code (ignition, fire loop, plank cracks, collapse, restore).
- Platform disable/re-enable has no sound code.
- `WaveManager` `wave_started` / `wave_completed` have no sound code; HUD only shows a text label.
- `ScoreManager` has no sound code: no score tick, bonus pop, extra life, life lost, or high score sounds.
- Pause/resume, menu hover/click, options, sliders, name entry, and dynamic player join have no sound code.
- Player spawn/materialize and defeated knightless-bird flight have no sound code.
- `Master` audio bus has a permanent `BandPassFilter` enabled in `default_bus_layout.tres`; remember to test mouth recordings with/without this filter so they are not dulled.

---

## 9. Wiring Plan (Where Each Checklist Group Hooks)

| Gameplay event | Code location | Checklist IDs | Current state |
|---|---|---|---|
| Cinematic start / skip / finish | `scripts/ui/true_opening.gd` | CIN-01…CIN-07 | Only `SpraySound.play()` |
| Menu buttons / options / sliders | `scripts/ui/main_menu.gd`, `options_menu.gd`, `pause_menu.gd`, `game_over.gd` | UI-01…UI-18 | Silent |
| Pause / resume | `scripts/managers/game_manager.gd` `pause_game()` / `resume_game()` | UI-08, UI-09 | Silent |
| Player spawn / respawn | `scripts/entities/player.gd` `_begin_spawn_animation()` | PL-01, PL-26, PL-02 | Silent |
| Walk / brake | `player.gd` `update_audio()`, `handle_braking_state()` | PL-03…PL-10 | Broken/missing nodes |
| Flap (ground/mid-air/held) | `player.gd` `transition_to_flying()`, `handle_flying_state()` | PL-11…PL-13 | Wired to placeholder |
| Flying loop / landing | `player.gd` `update_audio()`, `check_automatic_transitions()` | PL-14, PL-16, PL-15 | Silent/missing |
| Wall / player collisions | `player.gd` `handle_collisions()`, `_on_combat_area_area_entered()` | PL-17, PL-20, PL-21, CB-03, CB-04 | Wired to placeholder |
| Player death / defeated flight | `player.gd` `die()`, `set_state(DEFEATED)` | PL-23…PL-25 | Death placeholder wired; bird silent |
| Enemy spawn / flap / walk / defeat | `scripts/entities/enemy_base.gd` and subclasses | EN-01…EN-26 | Nodes exist, never triggered |
| Enemy joust / collisions | `enemy_base.gd`, `player.gd` | CB-01…CB-08 | Partially placeholder |
| Egg bounce / settle / hatch | `enemy_base.gd` `process_egg()`, `_on_hatch_timer_timeout()` | EG-01…EG-07, EN-20 | Silent |
| Egg collect / air catch | `enemy_base.gd` `collect_egg()` | EG-08…EG-10, FB-02 | Silent |
| Rescue bird | `enemy_base.gd` `spawn_rescue_bird()`, `rescue_bird.gd` | EG-11…EG-13, EN-21, EN-22 | Silent |
| Lava | `scripts/entities/lava.gd` | HZ-01…HZ-04 | Silent |
| Burnable bridge | `scripts/entities/burnable_bridge.gd`, `wave_manager.gd` | HZ-05…HZ-09 | Silent |
| Platform changes | `wave_manager.gd` `_update_platform_states()` | ENV-10, ENV-11 | Silent |
| Waves | `wave_manager.gd` signals, `hud.gd` | FB-05…FB-09, MUS-03 | Banner only |
| Score / lives / bonus | `score_manager.gd` signals, `hud.gd` | FB-01…FB-04, FB-10…FB-14 | Silent |
| Game over | `game_manager.gd` `game_over()` | UI-11, FB-12 | Missing SFX key |
| Dynamic join | `game_manager.gd` `_process()` | UI-17, FB-11 | Silent |

---

## 10. Master Recording Rules (Do This Once, Before Recording)

### Formats & files
- **Masters:** 48 kHz, 24-bit WAV, dry (no reverb/normalization baked in), no clipping; aim for peaks around **-6 dBFS**.
- **Mono** for everything positional / 2D in-world: player, enemy, eggs, collisions, lava, bridge, rescue bird.
- **Stereo** only for UI, music, and wide ambient beds (if desired).
- **Trim:** transient at sample start; add 2–5 ms fade-in and 10–30 ms fade-out to one-shots. Do not trim loops — they need seamless tails.
- **Loops:** verify the loop point sample is click-free; crossfade tail/head if needed. In Godot set loop mode on the WAV import.
- **Naming:** `mouth_<id>_<slug>_v01.wav` (e.g. `mouth_pl12_flap_midair_v01.wav`, `mouth_hz06_bridge_fire_loop_v01.wav`). Keep the deterministic ID in every filename so it maps straight back to this checklist.
- **Folder suggestion:** `assets/sounds/mouth/sfx/`, `assets/sounds/mouth/loops/`, `assets/sounds/mouth/ui/`, `assets/sounds/mouth/music/`, with raw takes in a separate working folder outside the repo.

### Takes & consistency
- Record **3–5 variations** of repeated one-shots (flaps, footsteps, collisions, UI clicks); monotony kills the charm faster than bad quality.
- Keep a consistent mouth-to-mic distance (mark it on a ruler/stand) across the whole session; consistency matters more than a perfect mic.
- Use a **slate/clap + spoken ID** at the start of each take group; keep raw takes so you can re-process later.
- Match loudness *within a category* during editing; leave final loudness balancing to Godot bus volumes.
- For player 1–4 sounds: either record one voice and pitch-shift per player, or use different voices if multiple people are available.
- For enemy archetypes: differentiate timbre (bright/squeaky basic, sharp/aggressive hunter, low/growly shadow lord) — mouth recipes above assume this.

### Mouth safety
- Warm up; stay hydrated; don't strain for screams or growls. Use cheek pops, lip trills, tongue clicks, whistles, hums, and soft breath instead of loud shouting.
- Split sessions (e.g., Day 1: player + UI; Day 2: enemies + eggs; Day 3: hazards + music) so the voice is fresh for each category.

### Final QA checklist
- [ ] Every checklist ID has at least one take (or an intentional reuse mapping).
- [ ] Every one-shot has a clean transient at t=0 and no dead silence tail.
- [ ] Every loop plays 30+ seconds in-engine without an audible click or rhythm drift.
- [ ] Highest-volume sounds (death, joust clash, game over) do not clip when mixed with music.
- [ ] All mouth strings are distinguishable from each other in a blind listen: player flap vs enemy flap vs egg bounce vs UI click.
- [ ] No placeholder audio file remains referenced by scenes or `SoundManager`.
- [ ] Godot bus test: verify sounds through `Master` with the existing `BandPassFilter` enabled.
- [ ] In-game pass: play a full loop (cinematic → menu → waves → egg wave → bridge burn → game over) and confirm every event fires the intended mouth sound.
