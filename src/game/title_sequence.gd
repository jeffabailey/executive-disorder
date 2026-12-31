class_name TitleSequence
extends Node2D
## The arcade-style opening: a street face-off, a camera climb up a tower, and
## the title. It repeats until the player starts.

signal started

enum Phase { FACE_OFF, CLASH, CLIMB, TITLE }

const Fighter = preload("res://src/actors/fighter.gd")
const Tower = preload("res://content/title/tower.png")
const Logo = preload("res://content/title/logo.png")
const Subtitle = preload("res://content/title/subtitle.png")
const PressStart = preload("res://content/title/press_start.png")
const CrowdFrames: Array[Texture2D] = [
	preload("res://content/title/press_1.png"),
	preload("res://content/title/press_2.png"),
	preload("res://content/title/press_3.png"),
	preload("res://content/title/press_4.png"),
]
const PHASE_SECONDS: Array[float] = [3.4, 0.5, 3.2, 14.0]
const VIEW := Vector2(1280, 720)
const LUNGE_SECONDS := 0.18
const LOGO_SLAM_SECONDS := 0.35
const FIGHTERS_ENTER_SECONDS := 0.3
## Extra sky above the tower art, so the logo can cover the whole spire.
const SKY_EXTENSION := 40.0
const STREET_FEET := 2505.0 + SKY_EXTENSION
const CROWD_TOP := 2208.0 + SKY_EXTENSION
const CROWD_TINT := Color(0.56, 0.58, 0.72)
const FIGHTER_SCALE := 1.75
const START_X: Array[float] = [320.0, 960.0]
const CLASH_X: Array[float] = [456.0, 824.0]
## On the title the fighters are larger, and the screen edge crops their legs.
const TITLE_FIGHTER_SCALE := 2.0
const TITLE_FEET := 800.0
const TITLE_X: Array[float] = [145.0, 1140.0]
const TITLE_OFFSCREEN_X: Array[float] = [-250.0, 1530.0]
const LOGO_CENTER := Vector2(640, 219)
const SUBTITLE_CENTER := Vector2(640, 468)
const SUBTITLE_SCALE := 1.2
## The art is pale blue; values above 1 turn it into the gold of the logo.
const SUBTITLE_TINT := Color(2.3, 1.05, 0.25)
const PRESS_START_CENTER := Vector2(640, 655)
const PRESS_START_SCALE := 1.3
const LABEL_OUTLINE := 4.0

var phase := Phase.FACE_OFF
var phase_time := 0.0
var _duelists: Array[ExecutiveFighter] = []

func setup(first: FighterDefinition, second: FighterDefinition, art: ArtLoader) -> void:
	for index in range(2):
		var duelist := Fighter.new() as ExecutiveFighter
		duelist.art = art
		add_child(duelist)
		duelist.setup(first if index == 0 else second, index + 1, Vector2.ZERO, 1.0 if index == 0 else -1.0)
		duelist.intro_time = 0.0
		_duelists.append(duelist)
	restart()

func restart() -> void:
	_enter(Phase.FACE_OFF)

func skip_to_title() -> void:
	_enter(Phase.TITLE)

## The first press skips the opening, and a press on the title starts the game.
func confirm() -> void:
	if phase == Phase.TITLE:
		started.emit()
	else:
		skip_to_title()

func step(delta: float) -> void:
	phase_time += delta
	if phase_time >= PHASE_SECONDS[phase]:
		_enter((phase + 1) % PHASE_SECONDS.size() as Phase)
	_pose_duelists(delta)
	queue_redraw()

## The camera's top edge in scene pixels: street level first, the sky last.
func camera_top() -> float:
	var street := Tower.get_height() + SKY_EXTENSION - VIEW.y
	match phase:
		Phase.CLIMB:
			return street * (1.0 - smoothstep(0.0, 1.0, phase_time / PHASE_SECONDS[Phase.CLIMB]))
		Phase.TITLE:
			return 0.0
	return street

func _enter(next: Phase) -> void:
	phase = next
	phase_time = 0.0
	_pose_duelists(0.0)
	queue_redraw()

func _pose_duelists(delta: float) -> void:
	var lunge := 0.0
	if phase == Phase.FACE_OFF:
		lunge = clampf(1.0 - (PHASE_SECONDS[phase] - phase_time) / LUNGE_SECONDS, 0.0, 1.0)
	elif phase == Phase.CLASH:
		lunge = 1.0
	for index in range(_duelists.size()):
		var duelist := _duelists[index]
		# Both kicks freeze on impact, so neither side lands the hit.
		duelist.step(0.0 if phase == Phase.CLASH else delta, 0.0, false, false, lunge > 0.0, false, null)
		if phase == Phase.TITLE:
			var entered := smoothstep(0.0, 1.0, (phase_time - LOGO_SLAM_SECONDS) / FIGHTERS_ENTER_SECONDS)
			duelist.scale = Vector2.ONE * TITLE_FIGHTER_SCALE
			duelist.position = Vector2(lerpf(TITLE_OFFSCREEN_X[index], TITLE_X[index], entered), TITLE_FEET)
		else:
			duelist.scale = Vector2.ONE * FIGHTER_SCALE
			duelist.position = Vector2(lerpf(START_X[index], CLASH_X[index], lunge), STREET_FEET - camera_top())

func _draw() -> void:
	var top := camera_top()
	# The top rows of the art are plain sky; mirrored, they join without a seam.
	draw_texture_rect_region(Tower, Rect2(0, -top, VIEW.x, -SKY_EXTENSION), Rect2(0, 0, VIEW.x, SKY_EXTENSION))
	draw_texture(Tower, Vector2(0, SKY_EXTENSION - top))
	if phase == Phase.TITLE:
		_draw_title()
		return
	var cheering := phase != Phase.FACE_OFF
	var beat := int(phase_time * (7.0 if cheering else 2.0)) % 2
	draw_texture(CrowdFrames[beat + (2 if cheering else 0)], Vector2(0, CROWD_TOP - top), CROWD_TINT)
	if phase == Phase.CLASH:
		_draw_clash(STREET_FEET - top - 150.0)

func _draw_clash(y: float) -> void:
	var age := phase_time / PHASE_SECONDS[Phase.CLASH]
	var center := Vector2(640, y)
	var points := PackedVector2Array()
	for index in range(24):
		var reach := (240.0 if index % 2 == 0 else 95.0) * (0.55 + age)
		points.append(center + Vector2.from_angle(TAU * index / 24.0) * reach)
	draw_colored_polygon(points, Color(1, 0.86, 0.3, 1.0 - age))
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(1, 1, 1, maxf(0.0, 0.95 - age * 1.4)))

func _draw_title() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.02, 0.03, 0.1, 0.45))
	var landed := clampf(phase_time / LOGO_SLAM_SECONDS, 0.0, 1.0)
	var size := Logo.get_size() * lerpf(3.2, 1.0, landed * landed)
	draw_texture_rect(Logo, Rect2(LOGO_CENTER - size * 0.5, size), false)
	if landed < 1.0:
		return
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(1, 1, 1, maxf(0.0, 0.8 - (phase_time - LOGO_SLAM_SECONDS) * 4.0)))
	_draw_label(Subtitle, SUBTITLE_CENTER, SUBTITLE_SCALE, SUBTITLE_TINT)
	if fmod(phase_time, 1.0) < 0.62:
		_draw_label(PressStart, PRESS_START_CENTER, PRESS_START_SCALE, Color.WHITE)

## Draws label art with a dark outline, so it reads over the tower.
func _draw_label(art: Texture2D, center: Vector2, art_scale: float, tint: Color) -> void:
	var size := art.get_size() * art_scale
	var rect := Rect2(center - size * 0.5, size)
	for step_index in range(8):
		var offset := Vector2.from_angle(TAU * step_index / 8.0) * LABEL_OUTLINE
		draw_texture_rect(art, Rect2(rect.position + offset, size), false, Color.BLACK)
	draw_texture_rect(art, rect, false, tint)
