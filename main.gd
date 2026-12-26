extends Node2D
## Wedding Cake Run — portrait, math-only cake stacking game.
## See AGENTS.md for locked rules and design decisions.

## ---- TUNING: swing speed (change these numbers to adjust difficulty) ----
const SWING_SPEED_BASE := 2.1          # rad/s during the initial linear ramp
const SWING_SPEED_STEP := 0.1          # rad/s added per tier during the ramp
const SWING_RAMP_TIERS := 5            # tiers before the percentage ramp starts
const SWING_LATE_MULTIPLIER := 1.12    # +12% speed per tier after tier 5
const SWING_SPEED_MAX := 7.0           # rad/s cap so high tiers stay playable
## -----------------------------------------------------------------------

const BG_COLOR := Color("#2b1b3d")
const PLATE_COLOR := Color("#d9c7b8")
const TEXT_COLOR := Color("#fff3e0")
const ACCENT_COLOR := Color("#f7c8d0")
const MISS_COLOR := Color("#e8707a")
const OVERLAY_COLOR := Color(0.0, 0.0, 0.0, 0.65)
const BUTTON_COLOR := Color("#f2b84b")
const BUTTON_TEXT_COLOR := Color("#2b1b3d")
const TIER_COLORS: Array[Color] = [
	Color("#fff3e0"),
	Color("#f7c8d0"),
	Color("#d8c7f0"),
	Color("#c7ebd6"),
	Color("#f9e3b3"),
]

const DESIGN_WIDTH := 720.0
const TIER_H := 64.0
const BASE_W := 320.0
const SWING_AMPLITUDE := 230.0
const DROP_SPEED := 1500.0
const SWING_GAP := 150.0
const STACK_TOP_SCREEN_Y := 470.0
const MIN_OVERLAP := 4.0
const DELIVER_AFTER_TIERS := 3
const BUTTON_RECT := Rect2(180.0, 1020.0, 360.0, 88.0)

enum State { PLAYING, DROPPING, GAME_OVER }

var state: State = State.PLAYING
var stack: Array[Dictionary] = []
var swing_x := 0.0
var swing_y := 0.0
var swing_w := 0.0
var swing_phase := 0.0
var drop_target_y := 0.0
var camera_y := 0.0
var banked_coins := 0
var unbanked_coins := 0
var lost_coins := 0
var placed_tiers := 0
var deliveries := 0
var last_miss: Dictionary = {}


func _ready() -> void:
	reset_cake()


func stack_top_world_y() -> float:
	# Base tier's top edge is world y = 0; each placed tier above moves further negative.
	return -TIER_H * float(stack.size() - 1)


func target_camera_y() -> float:
	return STACK_TOP_SCREEN_Y - stack_top_world_y()


func reset_cake() -> void:
	stack.clear()
	stack.append({"x": DESIGN_WIDTH * 0.5, "y": 0.0, "w": BASE_W})
	placed_tiers = 0
	unbanked_coins = 0
	lost_coins = 0
	last_miss = {}
	camera_y = target_camera_y()
	_spawn_swing()
	state = State.PLAYING


func _spawn_swing() -> void:
	var top: Dictionary = stack.back()
	swing_w = float(top["w"])
	swing_phase = -PI * 0.5
	drop_target_y = stack_top_world_y() - TIER_H
	swing_y = drop_target_y - SWING_GAP
	swing_x = DESIGN_WIDTH * 0.5 + SWING_AMPLITUDE * sin(swing_phase)


func deliver_unlocked() -> bool:
	# The button stays visible while the next tier is falling, but taps are ignored.
	return state != State.GAME_OVER and placed_tiers >= DELIVER_AFTER_TIERS


func swing_speed() -> float:
	# Linear ramp up to SWING_RAMP_TIERS, then +12% per tier, capped for playability.
	var ramp_tiers := minf(float(placed_tiers), float(SWING_RAMP_TIERS))
	var speed := SWING_SPEED_BASE + SWING_SPEED_STEP * ramp_tiers
	var late_tiers := maxf(0.0, float(placed_tiers) - float(SWING_RAMP_TIERS))
	return minf(speed * pow(SWING_LATE_MULTIPLIER, late_tiers), SWING_SPEED_MAX)


func can_deliver() -> bool:
	return deliver_unlocked() and state == State.PLAYING


func _process(delta: float) -> void:
	camera_y = lerpf(camera_y, target_camera_y(), minf(1.0, delta * 6.0))

	match state:
		State.PLAYING:
			swing_phase += swing_speed() * delta
			swing_x = DESIGN_WIDTH * 0.5 + SWING_AMPLITUDE * sin(swing_phase)
		State.DROPPING:
			swing_y += DROP_SPEED * delta
			if swing_y >= drop_target_y:
				swing_y = drop_target_y
				_land()
		State.GAME_OVER:
			pass

	queue_redraw()


func _land() -> void:
	var support: Dictionary = stack.back()
	var support_left := float(support["x"]) - float(support["w"]) * 0.5
	var support_right := float(support["x"]) + float(support["w"]) * 0.5
	var moving_left := swing_x - swing_w * 0.5
	var moving_right := swing_x + swing_w * 0.5

	var left := maxf(moving_left, support_left)
	var right := minf(moving_right, support_right)
	var overlap := right - left

	if overlap < MIN_OVERLAP:
		last_miss = {"x": swing_x, "y": swing_y, "w": swing_w}
		lost_coins = unbanked_coins
		unbanked_coins = 0
		state = State.GAME_OVER
		return

	unbanked_coins += 3 + placed_tiers
	placed_tiers += 1
	stack.append({"x": (left + right) * 0.5, "y": swing_y, "w": overlap})
	_spawn_swing()
	state = State.PLAYING


func _deliver() -> void:
	if not can_deliver():
		return
	banked_coins += unbanked_coins
	deliveries += 1
	reset_cake()


func _unhandled_input(event: InputEvent) -> void:
	var pressed := false
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pressed = true
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		# Ignore the mouse event the engine copies from a touch on mobile.
		pressed = true
		pos = event.position
	if not pressed:
		return

	if state == State.GAME_OVER:
		reset_cake()
		return
	if state == State.DROPPING:
		return
	if can_deliver() and BUTTON_RECT.has_point(pos):
		_deliver()
		return
	if state == State.PLAYING:
		state = State.DROPPING


func _draw() -> void:
	var view_size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, view_size), BG_COLOR)

	var font := ThemeDB.fallback_font
	var base: Dictionary = stack[0]
	var plate_w := BASE_W + 70.0
	draw_rect(
		Rect2(float(base["x"]) - plate_w * 0.5, float(base["y"]) + camera_y + TIER_H + 8.0, plate_w, 18.0),
		PLATE_COLOR
	)

	for i in stack.size():
		var tier: Dictionary = stack[i]
		var tier_color: Color = TIER_COLORS[i % TIER_COLORS.size()]
		draw_rect(
			Rect2(float(tier["x"]) - float(tier["w"]) * 0.5, float(tier["y"]) + camera_y, float(tier["w"]), TIER_H),
			tier_color
		)

	if state == State.GAME_OVER:
		draw_rect(
			Rect2(last_miss["x"] - float(last_miss["w"]) * 0.5, float(last_miss["y"]) + camera_y, float(last_miss["w"]), TIER_H),
			MISS_COLOR
		)
	else:
		var swing_color: Color = TIER_COLORS[placed_tiers % TIER_COLORS.size()]
		draw_rect(
			Rect2(swing_x - swing_w * 0.5, swing_y + camera_y, swing_w, TIER_H),
			swing_color
		)

	draw_string(font, Vector2(36.0, 48.0), "BANKED: %d" % banked_coins, HORIZONTAL_ALIGNMENT_LEFT, 340.0, 30.0, TEXT_COLOR)
	draw_string(font, Vector2(36.0, 48.0), "UNBANKED: %d" % unbanked_coins, HORIZONTAL_ALIGNMENT_RIGHT, 648.0, 30.0, ACCENT_COLOR)
	draw_string(font, Vector2(36.0, 96.0), "HEIGHT: %d" % placed_tiers, HORIZONTAL_ALIGNMENT_LEFT, 340.0, 24.0, TEXT_COLOR)

	if deliver_unlocked():
		draw_rect(BUTTON_RECT, BUTTON_COLOR)
		draw_string(
			font,
			Vector2(BUTTON_RECT.position.x, BUTTON_RECT.position.y + 54.0),
			"DELIVER  +%d" % unbanked_coins,
			HORIZONTAL_ALIGNMENT_CENTER,
			BUTTON_RECT.size.x,
			36.0,
			BUTTON_TEXT_COLOR
		)
	elif state == State.PLAYING:
		draw_string(font, Vector2(0.0, 1180.0), "TAP TO DROP", HORIZONTAL_ALIGNMENT_CENTER, view_size.x, 30.0, TEXT_COLOR)

	if state == State.GAME_OVER:
		draw_rect(Rect2(Vector2.ZERO, view_size), OVERLAY_COLOR)
		draw_string(font, Vector2(0.0, 560.0), "COMPLETE MISS", HORIZONTAL_ALIGNMENT_CENTER, view_size.x, 52.0, MISS_COLOR)
		draw_string(font, Vector2(0.0, 630.0), "LOST %d COINS" % lost_coins, HORIZONTAL_ALIGNMENT_CENTER, view_size.x, 34.0, TEXT_COLOR)
		draw_string(font, Vector2(0.0, 710.0), "TAP TO RESTART", HORIZONTAL_ALIGNMENT_CENTER, view_size.x, 30.0, ACCENT_COLOR)
