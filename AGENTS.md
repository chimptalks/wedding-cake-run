# AGENTS.md — Wedding Cake Run

Locked rules and design decisions for this project. Keep changes consistent with these; update this file whenever a rule or decision changes.

## Engine & project setup
- Verified Godot version: **4.8.stable.official.6b1d9928d** (GDScript, Forward Plus).
- Portrait mobile game: design space is **720 x 1280** (`project.godot`), `canvas_items` stretch, handheld orientation = portrait.
- Single scene `main.tscn` (Node2D root with `main.gd`). All drawing and input live in `main.gd` via `_draw()` and `_unhandled_input()`. No other scenes, nodes, assets, or features.

## Game rules
- A cake starts with one stationary base tier centred horizontally.
- A rectangular tier of the same width as the current top tier swings left/right above the stack using `x = center_x + amplitude * sin(phase)`. Swing speed (`swing_speed()` in `main.gd`) ramps linearly up to 5 placed tiers (`2.1 + 0.1 * tiers` rad/s), then increases by **12% per additional tier** (`* 1.12 ^ (placed_tiers - 5)`), capped at `SWING_SPEED_MAX = 7.0` rad/s so high tiers stay playable. All swing-speed tuning numbers live in the `TUNING` block at the top of `main.gd`.
- A tap or click drops the swinging tier. It falls straight down at a constant speed (simple arithmetic only — **no physics engine, no RigidBody/CollisionObject**).
- On landing, compute overlap with the tier directly beneath it:
  - `left = max(moving_left, support_left)`
  - `right = min(moving_right, support_right)`
  - `overlap = right - left`
- **Complete miss** (`overlap < MIN_OVERLAP`, 4 px): the run ends, all **unbanked coins are lost**, and banked coins are kept. Any tap/click restarts the run immediately (one-tap restart).
- **Partial hit**: the overhang is trimmed away; the landed tier becomes exactly the overlap rectangle (width = `overlap`, centre = `(left + right) / 2`) and becomes the new top tier. The next swinging tier uses this narrower width.
- **Coins**: every successfully placed tier earns `3 + placed_tiers` unbanked coins (first placed tier = 3, second = 4, third = 5, ...), so per-tier rewards rise with cake height. A complete miss sets unbanked coins to 0.
- **Deliver**: once at least **3 tiers** have been placed on the current cake, a plain coloured `DELIVER +N` button appears. It stays visible while the next tier is falling, but taps on it are ignored until that tier lands. Tapping it banks all unbanked coins (`banked += unbanked`), increments the delivery count, and starts a fresh cake (base width restored, unbanked reset) while keeping the banked total. Because rewards rise with height, taller cakes bank noticeably more.
- Input: `InputEventScreenTouch` (pressed) and real left `InputEventMouseButton` (pressed) events are both accepted. Emulated mouse events copied from touch (`InputEvent.DEVICE_ID_EMULATION`) are ignored so one tap never fires twice on mobile. Taps are ignored while a tier is dropping. Only the Deliver button (when visible and no tier is dropping) intercepts a tap during play; all other taps drop the swinging tier.

## Visual decisions
- Plain coloured rectangles only; no sprites, textures, shaders, particles, or physics visuals.
- Dark plum background, alternating pastel tier colours, warm gold Deliver button, red-tinted missed tier.
- HUD text (`BANKED`, `UNBANKED`, `HEIGHT`) drawn with `ThemeDB.fallback_font`.
- Camera follows the stack with simple linear interpolation so the current stack top stays near a fixed screen Y while the cake rises.

## Verification
- Check for errors headlessly with: `godot --headless --path . --quit`
- Fix any script parse errors, runtime errors, or warnings before finishing.

## Bot simulation (analysis, not gameplay)
- `tests/bot_test.gd` is a headless `SceneTree` script that drives the real `main.tscn` instance without changing game code.
- Run with: `godot --headless --path . --script tests/bot_test.gd`
- 10,000 runs per (skill, deliver target); targets = 3, 5, 7, 9, 11, 13, 15, 20 tiers.
- Skill = Gaussian tap timing error with sigma in seconds: beginner 0.18, average 0.09, expert 0.035 (fixed RNG seed 20261226). The bot reads `main.swing_speed()` so its timing matches the live game.
- Bot aims each tap at the current stack centre (next sine crossing) plus the timing error; a run ends at Deliver (success) or complete miss (failure).
- Metrics: success rate, average tiers reached at run end, average banked coins per run, and coins per minute (total banked coins / total simulated minutes, with 0.05 s allowed for the Deliver tap).

## Documentation & deployment
- `README.md` is the full player/technical manual: rules, exact maths, constants, state machine, input, visuals, economy/strategy, bot results, tuning guide, and build commands. Keep it in sync with this file and `main.gd`.
- `export_presets.cfg` defines the Godot Web export preset writing to `docs/index.html`; `docs/` holds the generated HTML5 build for GitHub Pages (`/docs` on `master`).
- Repository: https://github.com/chimptalks/wedding-cake-run
- Playable Web build: https://chimptalks.github.io/wedding-cake-run/
