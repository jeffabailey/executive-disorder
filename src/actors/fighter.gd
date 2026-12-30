class_name ExecutiveFighter
extends Node2D
## A data-driven fighter actor. The input scheme stays in the match controller;
## movement, attacks, health, and visuals are shared by every roster entry.

signal health_changed(fighter: ExecutiveFighter)
signal knocked_out(fighter: ExecutiveFighter)

## Cell order of FighterDefinition.sprite_sheet, left to right, top to bottom.
enum Pose {
	IDLE_1, IDLE_2, WALK_1, WALK_2, WALK_3, JUMP, CROUCH, BLOCK,
	KICK_1, KICK_2, SPECIAL_1, SPECIAL_2, HURT, KNOCKED_OUT, WIN_1, WIN_2,
	PUNCH_1, PUNCH_2, GUT_HIT, FALLING, TIRED_1, TIRED_2, INTRO, DEFEATED,
}

const SHEET_COLUMNS := 4
const CELL_SIZE := Vector2(480, 420)
const CELL_FEET := Vector2(215, 412)
const SPRITE_SCALE := 0.5
const WALK_CYCLE: Array[Pose] = [Pose.WALK_1, Pose.WALK_2, Pose.WALK_3, Pose.WALK_2]
const WIN_POSE_SECONDS := 0.9
const FALL_SECONDS := 0.3
const INTRO_SECONDS := 1.3
const HEAVY_HIT_DAMAGE := 12
const TIRED_HEALTH := 0.3

var definition: FighterDefinition
var player_number := 1
var facing := 1.0
var health := 100
var floor_y := 594.0
var velocity_y := 0.0
var grounded := true
var crouching := false
var blocking := false
var is_walking := false
var attack_time := 0.0
var special_time := 0.0
var attack_cooldown := 0.0
var special_cooldown := 0.0
var hurt_time := 0.0
var flash_time := 0.0
var gait_phase := 0.0
var celebrating := false
var celebration_time := 0.0
var defeated := false
var intro_time := 0.0
var _down_time := 0.0
var _punching := false
var _strikes := 0
var _hurt_pose := Pose.HURT
var _special_sound: AudioStreamPlayer
var _projectiles: Array[Dictionary] = []
var _effects: Array[Dictionary] = []

func _exit_tree() -> void:
	if _special_sound != null:
		_special_sound.stop()
		_special_sound.stream = null

func setup(profile: FighterDefinition, player_id: int, start: Vector2, opponent_facing: float) -> void:
	definition = profile
	player_number = player_id
	position = start
	facing = opponent_facing
	health = profile.max_health
	intro_time = INTRO_SECONDS
	_special_sound = AudioStreamPlayer.new()
	add_child(_special_sound)
	if profile.special_move != null and profile.special_move.sound != null:
		_special_sound.stream = profile.special_move.sound

func step(delta: float, direction: float, jump: bool, duck: bool, attack: bool, special: bool, opponent: ExecutiveFighter) -> void:
	if definition == null:
		return
	attack_time = maxf(0.0, attack_time - delta)
	special_time = maxf(0.0, special_time - delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	special_cooldown = maxf(0.0, special_cooldown - delta)
	hurt_time = maxf(0.0, hurt_time - delta)
	flash_time = maxf(0.0, flash_time - delta)
	intro_time = maxf(0.0, intro_time - delta)
	if direction != 0.0 or jump or duck or attack or special:
		intro_time = 0.0
	crouching = duck and grounded and attack_time <= 0.0 and hurt_time <= 0.0
	blocking = crouching and direction * facing < -0.1
	is_walking = direction != 0.0 and grounded and attack_time <= 0.0 and hurt_time <= 0.0 and not blocking
	if opponent != null and hurt_time <= 0.0:
		facing = 1.0 if opponent.global_position.x >= global_position.x else -1.0
	if hurt_time <= 0.0:
		if direction != 0.0 and grounded:
			gait_phase += delta * 13.0
		if jump and grounded:
			velocity_y = -definition.jump_velocity
			grounded = false
		if direction != 0.0 and attack_time <= 0.0:
			position.x += direction * definition.walk_speed * delta
		if attack and attack_cooldown <= 0.0 and not blocking:
			_start_attack(opponent)
		if special and special_cooldown <= 0.0 and not blocking:
			_fire_special()
	_fall(delta)
	position.x = clampf(position.x, 60.0, 1220.0)
	_update_projectiles(delta, opponent)
	queue_redraw()

## Runs after the round is over: the fighter lands and holds a win or loss pose.
func rest(delta: float) -> void:
	attack_time = 0.0
	special_time = 0.0
	is_walking = false
	crouching = false
	blocking = false
	hurt_time = maxf(0.0, hurt_time - delta)
	flash_time = maxf(0.0, flash_time - delta)
	if celebrating:
		celebration_time += delta
	if health <= 0:
		_down_time += delta
	_fall(delta)
	_update_projectiles(delta, null)
	queue_redraw()

func current_pose() -> Pose:
	if health <= 0:
		return Pose.FALLING if _down_time < FALL_SECONDS else Pose.KNOCKED_OUT
	if hurt_time > 0.0:
		return _hurt_pose
	if defeated and grounded:
		return Pose.DEFEATED
	if celebrating and grounded:
		return Pose.WIN_1 if celebration_time < WIN_POSE_SECONDS else Pose.WIN_2
	if special_time > 0.0:
		return Pose.SPECIAL_1 if special_time > 0.34 else Pose.SPECIAL_2
	if attack_time > 0.0:
		var extended := attack_time > 0.06 and attack_time < 0.28
		if _punching:
			return Pose.PUNCH_2 if extended else Pose.PUNCH_1
		return Pose.KICK_2 if extended else Pose.KICK_1
	if not grounded:
		return Pose.JUMP
	if blocking:
		return Pose.BLOCK
	if crouching:
		return Pose.CROUCH
	if is_walking:
		return WALK_CYCLE[int(gait_phase / 1.6) % WALK_CYCLE.size()]
	if intro_time > 0.0:
		return Pose.INTRO
	var breathing_in := (Time.get_ticks_msec() + player_number * 170) % 760 < 380
	if health <= definition.max_health * TIRED_HEALTH:
		return Pose.TIRED_1 if breathing_in else Pose.TIRED_2
	return Pose.IDLE_1 if breathing_in else Pose.IDLE_2

func _fall(delta: float) -> void:
	if grounded:
		return
	velocity_y += 1380.0 * delta
	position.y += velocity_y * delta
	if position.y >= floor_y:
		position.y = floor_y
		velocity_y = 0.0
		grounded = true

func take_damage(amount: int, knockback: float, is_blocked: bool = false) -> void:
	if health <= 0:
		return
	var applied_damage := maxi(1, ceili(float(amount) * 0.28)) if is_blocked else amount
	health = maxi(0, health - applied_damage)
	hurt_time = 0.07 if is_blocked else 0.24
	flash_time = 0.05 if is_blocked else 0.16
	intro_time = 0.0
	if is_blocked:
		_hurt_pose = Pose.BLOCK
	else:
		_hurt_pose = Pose.HURT if amount >= HEAVY_HIT_DAMAGE else Pose.GUT_HIT
	position.x = clampf(position.x + knockback * (0.18 if is_blocked else 1.0), 60.0, 1220.0)
	health_changed.emit(self)
	if health == 0:
		knocked_out.emit(self)

func _start_attack(opponent: ExecutiveFighter) -> void:
	# Strikes alternate, kick first, so a combination looks varied.
	_punching = _strikes % 2 == 1
	_strikes += 1
	attack_time = 0.32
	attack_cooldown = 0.42
	if opponent != null and absf(opponent.global_position.x - global_position.x) < 116.0 and absf(opponent.global_position.y - global_position.y) < 86.0:
		opponent.take_damage(definition.basic_damage, facing * 25.0, opponent.blocking)

func _fire_special() -> void:
	if definition.special_move == null:
		return
	var move := definition.special_move
	special_cooldown = move.cooldown
	special_time = 0.42
	attack_time = 0.24
	if move.attack_kind == "sweep":
		_effects.append({"x": position.x, "y": floor_y - position.y - 9.0, "direction": facing, "definition": move, "life": 0.42})
		if get_parent() != null:
			for candidate in get_parent().get_children():
				if candidate is ExecutiveFighter and candidate != self and absf(candidate.global_position.x - global_position.x) < 172.0 and absf(candidate.global_position.y - global_position.y) < 105.0:
					candidate.take_damage(move.damage, facing * 92.0, candidate.blocking)
	else:
		_projectiles.append({"x": position.x + facing * 45.0, "y": position.y - 70.0, "direction": facing, "definition": move, "life": 2.0})
	if _special_sound != null:
		if _special_sound.stream == null:
			_special_sound.stream = _make_tone(move.effect_color)
		_special_sound.play()

func _update_projectiles(delta: float, opponent: ExecutiveFighter) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var projectile := _projectiles[i]
		var move: SpecialMoveDefinition = projectile.definition
		projectile.x += projectile.direction * move.speed * delta
		projectile.life -= delta
		if opponent != null and absf(projectile.x - opponent.global_position.x) < 42.0 and absf(projectile.y - opponent.global_position.y) < 90.0:
			opponent.take_damage(move.damage, projectile.direction * 62.0, opponent.blocking)
			_projectiles.remove_at(i)
		elif projectile.life <= 0.0 or projectile.x < -30.0 or projectile.x > 1310.0:
			_projectiles.remove_at(i)
		else:
			_projectiles[i] = projectile
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		effect.life -= delta
		if effect.life <= 0.0:
			_effects.remove_at(i)
		else:
			_effects[i] = effect

func _make_tone(tint: Color) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var samples := 2646
	var pcm := PackedByteArray()
	pcm.resize(samples * 2)
	var base_frequency := 380.0 + tint.r * 210.0 + tint.b * 80.0
	for i in range(samples):
		var t := float(i) / 22050.0
		var envelope := (1.0 - float(i) / samples) * minf(1.0, t * 90.0)
		var wave := sin(TAU * base_frequency * t) * 0.55 + sin(TAU * base_frequency * 1.49 * t) * 0.2
		pcm.encode_s16(i * 2, int(clampf(wave * envelope * 26000.0, -32767.0, 32767.0)))
	stream.data = pcm
	return stream

func _draw() -> void:
	if definition == null:
		return
	if definition.sprite_sheet != null:
		_draw_sprite()
	else:
		_draw_procedural_body()
	_draw_move_effects()

func _draw_sprite() -> void:
	_draw_oval(Rect2(-62, floor_y - position.y - 6.0 if not grounded else -6.0, 124, 13), Color(0, 0, 0, 0.32))
	var pose := current_pose()
	var cell := Rect2(Vector2(pose % SHEET_COLUMNS, pose / SHEET_COLUMNS) * CELL_SIZE, CELL_SIZE)
	var tint := Color(2.4, 2.4, 2.4) if flash_time > 0.0 else Color.WHITE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * SPRITE_SCALE, SPRITE_SCALE))
	draw_texture_rect_region(definition.sprite_sheet, Rect2(-CELL_FEET, CELL_SIZE), cell, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_procedural_body() -> void:
	var squash := 0.78 if crouching else 1.0
	var bounce := sin(Time.get_ticks_msec() * 0.006 + player_number) * 1.6 if grounded and attack_time <= 0.0 else 0.0
	var walk_lean := sin(gait_phase) * 0.035 if grounded and attack_time <= 0.0 else 0.0
	draw_set_transform(Vector2(0, bounce), walk_lean, Vector2(facing * definition.body_width_scale, squash))
	var skin := definition.skin_color
	var suit := definition.suit_color
	var accent := definition.accent_color
	if flash_time > 0.0:
		suit = Color(1, 1, 1)
	# Shoes and legs; the forward leg reaches out during the signature strike.
	var kicking := attack_time > 0.1
	var stride := sin(gait_phase) * 11.0 if is_walking else 0.0
	if kicking:
		draw_line(Vector2(-14, -49), Vector2(-18, -11), suit.darkened(0.12), 17.0)
		draw_polygon(PackedVector2Array([Vector2(8, -42), Vector2(54, -54), Vector2(65, -43), Vector2(15, -29)]), PackedColorArray([suit]))
		_draw_oval(Rect2(53, -57, 30, 18), Color(0.12, 0.1, 0.12))
	elif not grounded:
		draw_line(Vector2(-14, -48), Vector2(-25, -24), suit.darkened(0.12), 17.0)
		draw_line(Vector2(-25, -24), Vector2(-12, -12), suit.darkened(0.12), 15.0)
		draw_line(Vector2(14, -48), Vector2(23, -27), suit.darkened(0.12), 17.0)
		draw_line(Vector2(23, -27), Vector2(12, -14), suit.darkened(0.12), 15.0)
		draw_line(Vector2(-12, -12), Vector2(-1, -10), Color(0.12, 0.1, 0.12), 8.0)
		draw_line(Vector2(12, -14), Vector2(23, -12), Color(0.12, 0.1, 0.12), 8.0)
	elif is_walking:
		var back_swing := -stride
		draw_line(Vector2(-14, -48), Vector2(-14 + stride, -25), suit.darkened(0.12), 17.0)
		draw_line(Vector2(-14 + stride, -25), Vector2(-14 + stride * 1.6, -9), suit.darkened(0.12), 15.0)
		draw_line(Vector2(14, -48), Vector2(14 + back_swing, -25), suit.darkened(0.12), 17.0)
		draw_line(Vector2(14 + back_swing, -25), Vector2(14 + back_swing * 1.6, -9), suit.darkened(0.12), 15.0)
		draw_line(Vector2(-14 + stride * 1.6, -9), Vector2(-1 + stride * 1.6, -8), Color(0.12, 0.1, 0.12), 8.0)
		draw_line(Vector2(14 + back_swing * 1.6, -9), Vector2(27 + back_swing * 1.6, -8), Color(0.12, 0.1, 0.12), 8.0)
	else:
		draw_rect(Rect2(-24, -47, 19, 43), suit.darkened(0.12))
		draw_rect(Rect2(7, -47, 19, 43), suit.darkened(0.12))
		_draw_oval(Rect2(-31, -10, 34, 15), Color(0.12, 0.1, 0.12))
		_draw_oval(Rect2(2, -10, 34, 15), Color(0.12, 0.1, 0.12))
	# Jacket, shirt, lapels, and tie.
	draw_polygon(PackedVector2Array([Vector2(-34, -104), Vector2(-22, -119), Vector2(23, -119), Vector2(36, -103), Vector2(31, -45), Vector2(-30, -45)]), PackedColorArray([suit]))
	draw_polygon(PackedVector2Array([Vector2(-12, -115), Vector2(0, -92), Vector2(12, -115), Vector2(15, -52), Vector2(-13, -52)]), PackedColorArray([Color(0.91, 0.9, 0.82)]))
	draw_polygon(PackedVector2Array([Vector2(-13, -114), Vector2(0, -98), Vector2(-8, -86), Vector2(-22, -109)]), PackedColorArray([suit.lightened(0.12)]))
	draw_polygon(PackedVector2Array([Vector2(13, -114), Vector2(0, -98), Vector2(8, -86), Vector2(23, -109)]), PackedColorArray([suit.lightened(0.12)]))
	draw_polygon(PackedVector2Array([Vector2(-5, -94), Vector2(5, -94), Vector2(9, -59), Vector2(0, -52), Vector2(-9, -59)]), PackedColorArray([definition.tie_color]))
	# Head and expressive features.
	draw_rect(Rect2(-21, -143, 42, 40), skin)
	_draw_oval(Rect2(-24, -154, 48, 21), skin.lightened(0.05))
	_draw_hair()
	draw_circle(Vector2(9, -132), 2.1, Color(0.12, 0.12, 0.13))
	draw_line(Vector2(4, -139), Vector2(14, -140), Color(0.15, 0.12, 0.11), 2.0)
	draw_line(Vector2(6, -117), Vector2(14, -116), Color(0.35, 0.12, 0.12), 1.5)
	_draw_face_accessories(skin)
	_draw_headwear()
	# Arms vary with attack and idle sway.
	var arm_swing := sin(gait_phase) * 7.0 if is_walking else sin(Time.get_ticks_msec() * 0.008 + player_number) * 3.0
	if blocking:
		draw_line(Vector2(-26, -100), Vector2(-10, -76), suit, 13.0)
		draw_line(Vector2(26, -100), Vector2(8, -77), suit, 13.0)
		draw_circle(Vector2(-10, -75), 7, skin)
		draw_circle(Vector2(8, -76), 7, skin)
	elif special_time > 0.0 and definition.special_move != null and definition.special_move.attack_kind == "projectile":
		draw_line(Vector2(-26, -101), Vector2(-39, -78), suit, 13.0)
		draw_line(Vector2(26, -101), Vector2(54, -91), suit, 13.0)
		draw_circle(Vector2(55, -91), 7, skin)
	elif special_time > 0.0 and definition.special_move != null:
		draw_line(Vector2(-26, -101), Vector2(-42, -81), suit, 13.0)
		draw_line(Vector2(26, -101), Vector2(45, -73), suit, 13.0)
		draw_circle(Vector2(45, -73), 7, skin)
	elif kicking:
		draw_line(Vector2(-26, -100), Vector2(-43, -75), suit, 13.0)
		draw_line(Vector2(26, -100), Vector2(49, -112), suit, 13.0)
	else:
		draw_line(Vector2(-26, -101), Vector2(-38, -69 + arm_swing), suit, 13.0)
		draw_line(Vector2(26, -101), Vector2(40, -73 - arm_swing), suit, 13.0)
		draw_circle(Vector2(-38, -68 + arm_swing), 7, skin)
		draw_circle(Vector2(40, -72 - arm_swing), 7, skin)
	# Lapel pin and spotlight beneath the feet.
	draw_circle(Vector2(-18, -96), 3.2, accent)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_oval(Rect2(-43, -4, 86, 10), Color(accent, 0.18))

func _draw_move_effects() -> void:
	for projectile in _projectiles:
		var move: SpecialMoveDefinition = projectile.definition
		var p := Vector2(projectile.x - position.x, projectile.y - position.y)
		var pulse := 0.82 + 0.18 * sin(Time.get_ticks_msec() * 0.018)
		draw_circle(p, 17.0 * pulse, Color(move.effect_color, 0.24))
		draw_circle(p, 10.0 * pulse, move.effect_color)
		draw_line(p + Vector2(-20, 0), p + Vector2(20, 0), Color.WHITE, 2.0)
	for effect in _effects:
		var move: SpecialMoveDefinition = effect.definition
		var age: float = 1.0 - float(effect.life) / 0.42
		var center := Vector2(effect.x - position.x + effect.direction * age * 70.0, effect.y - position.y)
		var radius_x: float = 24.0 + age * 118.0
		var alpha: float = (1.0 - age) * 0.8
		draw_arc(center, radius_x, PI, TAU, 30, Color(move.effect_color, alpha), 4.0 + 3.0 * (1.0 - age))
		draw_arc(center, radius_x * 0.72, PI, TAU, 30, Color.WHITE, 2.0)

func _draw_hair() -> void:
	var hair := definition.hair_color
	match definition.hair_style:
		"close_crop":
			draw_rect(Rect2(-23, -151, 46, 12), hair)
			_draw_oval(Rect2(-21, -157, 42, 17), hair)
		"swept":
			draw_polygon(PackedVector2Array([Vector2(-22, -147), Vector2(-25, -165), Vector2(-8, -172), Vector2(5, -163), Vector2(24, -168), Vector2(18, -148)]), PackedColorArray([hair]))
		"curly":
			for i in range(7):
				draw_circle(Vector2(-20.0 + float(i) * 6.7, -151.0 - float(i % 2) * 5.0), 7.0, hair)
		"long":
			_draw_oval(Rect2(-23, -158, 46, 19), hair)
			draw_rect(Rect2(-25, -146, 9, 37), hair)
			draw_rect(Rect2(16, -146, 9, 37), hair)
		"mohawk":
			draw_polygon(PackedVector2Array([Vector2(-8, -147), Vector2(-5, -173), Vector2(8, -173), Vector2(12, -147)]), PackedColorArray([hair]))
		"bald":
			pass
	if definition.headwear_style == "helmet":
		draw_arc(Vector2(0, -145), 26, PI, TAU, 24, hair.lightened(0.16), 3.0)

func _draw_face_accessories(skin: Color) -> void:
	if definition.eyewear != "none":
		var lens := Color(0.12, 0.17, 0.22, 0.9) if definition.eyewear == "sunglasses" else Color(0.74, 0.88, 0.93, 0.22)
		var frame := Color(0.13, 0.13, 0.16)
		draw_rect(Rect2(-17, -135, 15, 9), lens)
		draw_rect(Rect2(4, -135, 15, 9), lens)
		draw_rect(Rect2(-18, -136, 17, 2), frame)
		draw_rect(Rect2(3, -136, 17, 2), frame)
		draw_line(Vector2(-2, -132), Vector2(4, -132), frame, 2.0)
	if definition.facial_hair == "mustache":
		_draw_oval(Rect2(1, -123, 9, 4), definition.hair_color)
		draw_circle(Vector2(4, -121), 2.6, definition.hair_color)
		draw_circle(Vector2(10, -121), 2.6, definition.hair_color)
	elif definition.facial_hair == "short_beard":
		draw_polygon(PackedVector2Array([Vector2(-17, -117), Vector2(-13, -108), Vector2(0, -104), Vector2(15, -109), Vector2(18, -117), Vector2(13, -111), Vector2(-12, -111)]), PackedColorArray([definition.hair_color]))
	elif definition.facial_hair == "full_beard":
		draw_polygon(PackedVector2Array([Vector2(-21, -121), Vector2(-19, -106), Vector2(-8, -101), Vector2(0, -96), Vector2(10, -101), Vector2(20, -108), Vector2(21, -121)]), PackedColorArray([definition.hair_color]))
	if definition.facial_hair != "none":
		draw_line(Vector2(6, -117), Vector2(14, -116), skin.darkened(0.28), 1.5)

func _draw_headwear() -> void:
	var color := definition.headwear_color
	match definition.headwear_style:
		"cap":
			_draw_oval(Rect2(-24, -166, 48, 16), color)
			draw_rect(Rect2(-11, -168, 35, 7), color.lightened(0.08))
		"turban":
			_draw_oval(Rect2(-27, -170, 54, 24), color)
			draw_arc(Vector2(0, -155), 23, PI, TAU, 24, color.lightened(0.2), 3.0)
		"crown":
			draw_polygon(PackedVector2Array([Vector2(-23, -153), Vector2(-21, -173), Vector2(-9, -163), Vector2(0, -177), Vector2(9, -163), Vector2(21, -173), Vector2(23, -153)]), PackedColorArray([color]))
			draw_rect(Rect2(-23, -155, 46, 6), color.darkened(0.12))

func _draw_oval(rect: Rect2, color: Color) -> void:
	draw_ellipse(rect.get_center(), rect.size.x * 0.5, rect.size.y * 0.5, color)

