# Wedding Cake Run

A portrait mobile cake-stacking game built in **Godot 4.8** with **GDScript**. A rectangular cake tier swings above your cake; tap to drop it, trim any overhang to make the next tier narrower, and bank your coins by delivering a finished cake before a complete miss wipes your unbanked earnings.

Everything is drawn with plain coloured rectangles and driven by simple arithmetic — **no physics engine, no sprites, no external assets**.

- **Repository:** https://github.com/chimptalks/wedding-cake-run
- **Locked rules and decisions:** [`AGENTS.md`](AGENTS.md)
- **Play now (Web):** https://chimptalks.github.io/wedding-cake-run/ — tap/click to play in a browser (published from `docs/index.html` via GitHub Pages).

---

## Contents
1. [How to play](#how-to-play)
2. [Game rules](#game-rules)
3. [Exact maths and constants](#exact-maths-and-constants)
4. [States and game loop](#states-and-game-loop)
5. [Input handling](#input-handling)
6. [Visuals and layout](#visuals-and-layout)
7. [Economy and strategy](#economy-and-strategy)
8. [Bot simulation](#bot-simulation)
9. [Code architecture](#code-architecture)
10. [Tuning guide](#tuning-guide)
11. [Running, verifying, and exporting](#running-verifying-and-exporting)
12. [Project files](#project-files)

---

## How to play
1. A base tier sits on a plate at the bottom of the screen. A tier of the same width swings left and right above it.
2. **Tap anywhere (or left-click)** to drop the swinging tier straight down.
3. Any part that hangs past the tier below is **trimmed off**; only the overlapping slice becomes the new top tier, so the cake gets narrower with every imperfect drop.
4. Each placed tier earns unbanked coins; the higher you stack, the more each tier pays.
5. After **3 placed tiers**, a gold **DELIVER +N** button appears. Tap it to bank your unbanked coins and start a fresh cake with the banked total preserved. You can keep stacking past 3 tiers for a much bigger payout.
6. A **complete miss** (no meaningful overlap) ends the run: all unbanked coins are lost, banked coins stay safe, and **one tap restarts** the cake.

No text input, settings, shop, upgrades, or other features — just drop, trim, deliver, restart.

---

## Game rules
| Rule | Detail |
|---|---|
| Base | One stationary centred base tier, width `320`, height `64`. |
| Swing | Moving tier has the width of the current top tier and oscillates horizontally with a sine wave. |
| Drop | Tap/click releases it; it falls vertically at constant speed until it reaches the top of the stack. |
| Partial hit | Overhang is cut away; the new tier is exactly the overlap rectangle and becomes the next support. |
| Complete miss | Overlap `< 4 px` ends the run, loses unbanked coins, keeps banked coins; any tap restarts. |
| Tier reward | `3 + placed_tiers` unbanked coins per placed tier (3, 4, 5, 6, ... rising with height). |
| Deliver | Unlocked after 3 placed tiers; banks all unbanked coins, increments `deliveries`, resets to a fresh base cake while keeping `banked_coins`. |
| Difficulty | Swing speeds up with height: linear to tier 5, then `+12%` per tier, capped at `7.0 rad/s`. |

---

## Exact maths and constants

All coordinates are in the **720 × 1280 design space**. World Y increases downward; the base tier's top edge is world `y = 0`.

### Swing
```
swing_x   = 360 + 230 * sin(swing_phase)
swing_phase starts at -PI/2 (far left) on each new tier
swing_speed = min( (2.1 + 0.1 * min(placed_tiers, 5)) * 1.12 ^ max(0, placed_tiers - 5), 7.0 )  rad/s
```
The swing phase resets to `-PI/2` after every landed tier, so every drop begins from the left extreme. Because the same timing error translates into a larger horizontal error at higher swing speeds, taller tiers get genuinely harder even with the speed cap.

### Drop and camera
```
target_y       = stack_top_world_y() - 64
swing_y starts = target_y - 150
swing_y       += 1500 * delta          (linear, no gravity or collision bodies)
camera_y       = lerp(camera_y, 470 - stack_top_world_y(), min(1, 6 * delta))
stack_top_world_y() = -64 * (stack.size() - 1)
```
The camera smoothly follows so the current stack top stays near screen `y = 470`; the swinging tier hovers `150 px` above its landing position (near screen `y ≈ 256`). A fall takes `150 / 1500 = 0.1 s`.

### Overlap, trimming, and coins
```
left    = max(moving_left, support_left)
right   = min(moving_right, support_right)
overlap = right - left

if overlap < 4:
    lost_coins = unbanked_coins
    unbanked_coins = 0
    state = GAME_OVER
else:
    unbanked_coins += 3 + placed_tiers
    placed_tiers   += 1
    new_tier = { x: (left + right) / 2, y: swing_y, w: overlap }
```
Tiers are stored as dictionaries `{x: centre_x, y: top_y, w: width}` in `stack`, with `stack[0]` as the base. A perfect drop keeps the full width and centre; an off-centre drop permanently narrows the cake.

### Constants (`main.gd`)
| Constant | Value | Meaning |
|---|---|---|
| `DESIGN_WIDTH` | `720.0` | Design-space width (height `1280.0` in `project.godot`). |
| `TIER_H` | `64.0` | Height of every tier. |
| `BASE_W` | `320.0` | Width of the base tier. |
| `SWING_AMPLITUDE` | `230.0` | Horizontal swing amplitude in px. |
| `DROP_SPEED` | `1500.0` | Constant fall speed in px/s. |
| `SWING_GAP` | `150.0` | Vertical distance above landing position. |
| `STACK_TOP_SCREEN_Y` | `470.0` | Screen Y the camera holds the stack top at. |
| `MIN_OVERLAP` | `4.0` | Overlap below this counts as a complete miss. |
| `DELIVER_AFTER_TIERS` | `3` | Tiers required before Deliver is unlocked. |
| `BUTTON_RECT` | `Rect2(180, 1020, 360, 88)` | Deliver button hit area. |
| `SWING_SPEED_BASE` | `2.1` | Starting swing angular speed (rad/s). |
| `SWING_SPEED_STEP` | `0.1` | Linear increase per tier up to tier 5. |
| `SWING_RAMP_TIERS` | `5` | End of the linear ramp. |
| `SWING_LATE_MULTIPLIER` | `1.12` | `+12%` per tier after tier 5. |
| `SWING_SPEED_MAX` | `7.0` | Hard cap (rad/s); first applies at tier 14. |

---

## States and game loop
`enum State { PLAYING, DROPPING, GAME_OVER }`

- **`PLAYING`** — `swing_phase` advances by `swing_speed() * delta`, `swing_x` is recomputed, and the camera eases toward its target. Tapping drops the tier or triggers Deliver.
- **`DROPPING`** — `swing_y` advances at `DROP_SPEED`; when it reaches `drop_target_y`, `_land()` runs. All taps are ignored (the Deliver button stays drawn but is inert).
- **`GAME_OVER`** — the missed tier is drawn in red under a dark overlay with `COMPLETE MISS`, `LOST N COINS`, and `TAP TO RESTART`. One tap calls `reset_cake()`.

`_process()` finishes by calling `queue_redraw()`; `_draw()` renders the whole frame from state.

---

## Input handling
`_unhandled_input()` accepts press events from:
- `InputEventScreenTouch` (touch screens), and
- left `InputEventMouseButton` **excluding** `InputEvent.DEVICE_ID_EMULATION` (ignores the mouse event Godot copies from a touch so a single tap never fires twice on mobile).

Priority order:
1. `GAME_OVER` → restart.
2. `DROPPING` → ignore.
3. `PLAYING` + tap inside `BUTTON_RECT` + Deliver unlocked → `_deliver()`.
4. Otherwise `PLAYING` → `state = DROPPING`.

`event.position` is used directly in the 720 × 1280 viewport space; `canvas_items` stretch maps the window to that design space.

---

## Visuals and layout
- Background: dark plum `#2b1b3d`; plate: `#d9c7b8` with width `BASE_W + 70` and height `18`, placed `8 px` below the base.
- Tier colours cycle through cream `#fff3e0`, pink `#f7c8d0`, lavender `#d8c7f0`, mint `#c7ebd6`, butter `#f9e3b3` (indexed by stack position; the swinging tier uses `placed_tiers`).
- Missed tier: coral red `#e8707a`; overlay: black at 65% alpha.
- Deliver button: gold `#f2b84b` with dark plum `#2b1b3d` text `DELIVER +<unbanked>`.
- HUD: `BANKED: N` (left, y=48), `UNBANKED: N` (right, y=48), `HEIGHT: N` (left, y=96), drawn with `ThemeDB.fallback_font`.
- Hint `TAP TO DROP` at y=1180 when no Deliver button is shown; game-over lines at y=560/630/710.
- No sprites, textures, shaders, particles, outlines, or physics visuals.

---

## Economy and strategy
- Placing tier *k* (1-indexed) pays `2 + k` coins: 3, 4, 5, 6, ... so a 3-tier cake banks `3+4+5 = 12`, a 7-tier cake `42`, and a 15-tier cake `135`.
- Total payout for *N* tiers is quadratic (`N(N+5)/2`), while the chance of a complete miss compounds as the cake narrows and the swing accelerates. That creates the core risk/reward decision: **deliver early and safe, or push higher for a much larger bank**.
- A miss costs all unbanked coins on the current cake; previously banked coins are never at risk.

---

## Bot simulation
`tests/bot_test.gd` is a headless `SceneTree` script that instantiates the real `main.tscn` and drives it via `_unhandled_input()`, `_process()`, and `main.swing_speed()` — it does not reimplement the game logic.

- **10,000 runs** per (skill, Deliver target); targets `3, 5, 7, 9, 11, 13, 15, 20`.
- **Skill = Gaussian tap timing error** (fixed RNG seed `20261226`): beginner σ = `0.18 s`, average σ = `0.09 s`, expert σ = `0.035 s`.
- The bot aims each tap at the next sine crossing matching the current stack centre, plus its timing error. A run ends at Deliver (success) or complete miss (failure).
- Metrics: success rate, average tiers at run end, average banked coins per run, and coins per minute (total banked coins ÷ total simulated minutes, allowing `0.05 s` for the Deliver tap).

### Current results (+12% after tier 5, cap 7.0 rad/s)
| Skill | Best target (coins/run) | Coins/run | Best target (coins/min) | Coins/min |
|---|---:|---:|---:|---:|
| Beginner | 3 | 10.89 | 3 | 263.43 |
| Average | 5 | 24.40 | 5 | 368.93 |
| Expert | 11 | 86.52 | 11 | 704.48 |

Expert success falls from 100% at 9 tiers to 75.9% at 13, 28.7% at 15, and 0.3% at 20. Under the earlier `+8%` rule, 15 tiers succeeded 54.6% of the time and 20 tiers 0.9%. **No single Deliver target wins for every skill level** — the optimal strategy depends on timing accuracy.

Run with:
```bash
godot --headless --path . --script tests/bot_test.gd
```

---

## Code architecture
| File | Role |
|---|---|
| `main.tscn` | Single `Node2D` root named `Main`, script `res://main.gd`. |
| `main.gd` | All game state, maths, input, and canvas drawing (`_ready`, `_process`, `_land`, `_deliver`, `_unhandled_input`, `_draw`, helpers). |
| `project.godot` | Portrait 720 × 1280, `canvas_items` stretch, handheld orientation = portrait, main scene `main.tscn`. |
| `AGENTS.md` | Locked rules, design decisions, verification, and bot methodology. |
| `tests/bot_test.gd` | Headless 10,000-run skill/strategy simulation. |
| `export_presets.cfg` | Godot Web export preset targeting `docs/index.html`. |
| `docs/` | Generated HTML5/Web build served by GitHub Pages. |
| `icon.svg`, `.editorconfig`, `.gitattributes`, `.gitignore` | Project boilerplate; `.godot/` is ignored. |

There are no other scenes, nodes, autoloads, or assets.

---

## Tuning guide
All swing-speed difficulty numbers sit in the `TUNING` block at the **top of `main.gd`**:
- `SWING_SPEED_BASE` / `SWING_SPEED_STEP` / `SWING_RAMP_TIERS` control the early linear ramp.
- `SWING_LATE_MULTIPLIER` controls the per-tier percentage increase after tier 5 (`1.12` = `+12%`).
- `SWING_SPEED_MAX` is the hard speed cap that keeps high tiers playable (`7.0 rad/s`, reached at tier 14 with current values).

Other physical/economy numbers (`SWING_AMPLITUDE`, `BASE_W`, `MIN_OVERLAP`, `DELIVER_AFTER_TIERS`, coin formula `3 + placed_tiers`, `BUTTON_RECT`) are constants just below the tuning block or literal in `_land()`. `AGENTS.md` must be updated whenever a rule or tuning decision changes; `tests/bot_test.gd` reads `main.swing_speed()` and the exported constants, so it automatically follows changes to swing speed.

---

## Running, verifying, and exporting
```bash
# Play locally (desktop)
godot --path .

# Headless error check
godot --headless --path . --quit-after 120

# Bot simulation
godot --headless --path . --script tests/bot_test.gd

# Export Web/HTML5 build into docs/ (requires Godot 4.8 export templates)
godot --headless --path . --export-release "Web" docs/index.html
```
Godot 4.8 export templates are installed at `~/.local/share/godot/export_templates/4.8.stable/`. The Web build is deployed to GitHub Pages from `/docs` on `master`.

---

## Project files & history
- Git repository initialized in this folder; commit `972bb29` — `"working stacking version"`, pushed to `https://github.com/chimptalks/wedding-cake-run`.
