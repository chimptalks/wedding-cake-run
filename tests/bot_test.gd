extends SceneTree
## Headless bot simulation for Wedding Cake Run.
## Usage: godot --headless --path . --script tests/bot_test.gd
## Drives the real main.tscn instance; never modifies game rules.

const RUNS_PER_CASE := 10000
const SEED := 20261226
const SKILLS := [
	{"name": "beginner", "sigma": 0.18},
	{"name": "average", "sigma": 0.09},
	{"name": "expert", "sigma": 0.035},
]
const DELIVER_TARGETS := [3, 5, 7, 9, 11, 13, 15, 20]
const DELIVER_TAP_TIME := 0.05

var main: Node
var center_x := 0.0
var amplitude := 0.0
var gap := 0.0
var drop_speed := 0.0
var button_rect := Rect2()
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main._ready()

	var consts := (load("res://main.gd") as Script).get_script_constant_map()
	center_x = float(consts["DESIGN_WIDTH"]) * 0.5
	amplitude = float(consts["SWING_AMPLITUDE"])
	gap = float(consts["SWING_GAP"])
	drop_speed = float(consts["DROP_SPEED"])
	button_rect = consts["BUTTON_RECT"]
	rng.seed = SEED

	print("Wedding Cake Run — %d runs per (skill, target)" % RUNS_PER_CASE)
	print("Timing error: Gaussian, sigma in seconds (beginner 0.18, average 0.09, expert 0.035)")
	print("Run = one cake attempt ending at Deliver (success) or complete miss (failure)")
	print("Coins/min = total banked coins in case / total simulated minutes in case")
	print("")

	for skill in SKILLS:
		print("=== %s (sigma %.3f s) ===" % [skill["name"], skill["sigma"]])
		print("target | success | avg tiers | coins/run | coins/min")
		for target in DELIVER_TARGETS:
			var result := simulate_case(float(skill["sigma"]), int(target))
			print("%6d | %6.1f%% | %9.2f | %9.2f | %9.2f" % [
				target,
				100.0 * float(result.successes) / float(RUNS_PER_CASE),
				result.tier_sum / float(RUNS_PER_CASE),
				result.coin_sum / float(RUNS_PER_CASE),
				result.coin_sum / (result.time_sum / 60.0),
			])
		print("")

	quit(0)


func phase_for_x(target_x: float, current_phase: float) -> float:
	var ratio := clampf((target_x - center_x) / amplitude, -1.0, 1.0)
	var base := asin(ratio)
	var best := INF
	for candidate in [base, PI - base]:
		var p: float = candidate
		while p <= current_phase:
			p += TAU
		if p < best:
			best = p
	return best


func make_tap(pos: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = pos
	return event


func simulate_case(sigma: float, target: int) -> Dictionary:
	var successes := 0
	var tier_sum := 0.0
	var coin_sum := 0.0
	var time_sum := 0.0
	var drop_tap := make_tap(Vector2(center_x, 200.0))
	var deliver_tap := make_tap(button_rect.position + button_rect.size * 0.5)
	var fall_time := gap / drop_speed

	for _run in RUNS_PER_CASE:
		var banked_before: int = main.banked_coins
		var elapsed := 0.0
		var finished := false
		var drops := 0

		while not finished and drops < 200:
			drops += 1
			var support_x: float = float(main.stack.back()["x"])
			var speed: float = main.swing_speed()
			var prev_phase: float = main.swing_phase
			var ideal_phase: float = phase_for_x(support_x, prev_phase)
			var timing_error: float = sigma * rng.randfn(0.0, 1.0)
			var tap_phase: float = maxf(prev_phase + 0.0001, ideal_phase + speed * timing_error)

			main.swing_phase = tap_phase
			main.swing_x = center_x + amplitude * sin(tap_phase)
			elapsed += (tap_phase - prev_phase) / speed

			main._unhandled_input(drop_tap)
			main._process(fall_time)
			elapsed += fall_time

			if main.state == 2:  # GAME_OVER
				tier_sum += float(main.placed_tiers)
				time_sum += elapsed
				main._unhandled_input(drop_tap)  # one-tap restart
				finished = true
			elif main.placed_tiers >= target:
				var placed: int = main.placed_tiers
				main._unhandled_input(deliver_tap)
				elapsed += DELIVER_TAP_TIME
				successes += 1
				tier_sum += float(placed)
				coin_sum += float(main.banked_coins - banked_before)
				time_sum += elapsed
				finished = true

		if not finished:
			# Safety net: should never happen.
			printerr("Run did not finish")
			quit(1)
			return {}

	return {
		"successes": successes,
		"tier_sum": tier_sum,
		"coin_sum": coin_sum,
		"time_sum": time_sum,
	}
