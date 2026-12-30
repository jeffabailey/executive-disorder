class_name StageBackdrop
extends Node2D
## Procedural, animated stage art. New stages use the same renderer and supply
## palette/style data through StageDefinition resources.

const FOCUS_SMOOTHING := 4.0

@export var definition: StageDefinition
var elapsed := 0.0
## Where the fight is, from -1.0 (left edge) to 1.0 (right edge).
var focus_target := 0.0
var focus := 0.0

func _process(delta: float) -> void:
	elapsed += delta
	focus = lerpf(focus, focus_target, 1.0 - exp(-FOCUS_SMOOTHING * delta))
	queue_redraw()

func _draw() -> void:
	if definition == null:
		return
	var w := 1280.0
	var h := 720.0
	for band in range(36):
		var blend := float(band) / 35.0
		var color := definition.sky_top.lerp(definition.sky_bottom, blend)
		draw_rect(Rect2(0, band * 12.0, w, 13), color)
	_draw_sun(w)
	_draw_clouds(w)
	if definition.background_layers.is_empty():
		_draw_skyline(w)
	else:
		_draw_custom_layers(w)
	if not definition.draw_procedural_foreground:
		return
	_draw_crowd(w)
	draw_rect(Rect2(0, 584, w, 136), definition.ground_color)
	draw_rect(Rect2(0, 584, w, 5), definition.accent_color.darkened(0.15))
	_draw_stage_lights(w)

func _draw_sun(w: float) -> void:
	var center := Vector2(1005, 216) if definition.skyline_style == "capitol" else Vector2(1010, 166)
	var radius := 76.0 if definition.skyline_style == "capitol" else 47.0
	draw_circle(center, radius + 12, Color(definition.accent_color, 0.08))
	draw_circle(center, radius, definition.accent_color)
	for ray in range(10):
		var angle := elapsed * 0.05 + float(ray) * TAU / 10.0
		var a := center + Vector2(cos(angle), sin(angle)) * (radius + 16)
		var b := center + Vector2(cos(angle), sin(angle)) * (radius + 26)
		draw_line(a, b, Color(definition.accent_color, 0.44), 2.0)

func _draw_clouds(w: float) -> void:
	for i in range(5):
		var x := fposmod(float(i) * 310.0 + elapsed * (8.0 + float(i % 3) * 4.0), w + 220.0) - 110.0
		var y := 100.0 + float((i * 47) % 95)
		var tint := Color(0.85, 0.79, 0.82, 0.10)
		_draw_oval(Rect2(x, y, 122, 19), tint)
		_draw_oval(Rect2(x + 25, y - 10, 62, 28), tint)

func _draw_skyline(w: float) -> void:
	if definition.skyline_style == "capitol":
		_draw_capitol()
	else:
		_draw_chicago(w)

func _draw_custom_layers(viewport_width: float) -> void:
	for layer in definition.background_layers:
		if layer == null or layer.texture == null:
			continue
		var texture_size := layer.texture.get_size() * layer.scale
		if texture_size.x <= 0.0 or texture_size.y <= 0.0:
			continue
		var scroll_x := elapsed * layer.scroll_speed.x
		var parallax_x := roundf(-focus * layer.parallax_shift)
		var scroll_y := elapsed * layer.scroll_speed.y
		if layer.repeat_horizontally:
			var start_x := layer.position.x - fposmod(scroll_x, texture_size.x)
			var x := start_x + parallax_x
			if x > 0.0:
				x -= texture_size.x
			while x < viewport_width:
				draw_texture_rect(layer.texture, Rect2(Vector2(x, layer.position.y + scroll_y), texture_size), false, layer.tint)
				x += texture_size.x
		else:
			draw_texture_rect(layer.texture, Rect2(layer.position + Vector2(scroll_x + parallax_x, scroll_y), texture_size), false, layer.tint)

func _draw_capitol() -> void:
	var color := definition.far_color
	# Monument, roof line, and the Capitol dome form a readable distant landmark.
	draw_rect(Rect2(129, 343, 48, 241), color.darkened(0.06))
	draw_polygon(PackedVector2Array([Vector2(116, 344), Vector2(153, 305), Vector2(190, 344)]), PackedColorArray([color]))
	draw_rect(Rect2(195, 437, 890, 147), color)
	draw_rect(Rect2(216, 415, 848, 22), color.lightened(0.08))
	draw_polygon(PackedVector2Array([Vector2(469, 422), Vector2(640, 354), Vector2(811, 422)]), PackedColorArray([color.lightened(0.07)]))
	draw_rect(Rect2(481, 420, 318, 164), color.lightened(0.03))
	draw_arc(Vector2(640, 365), 82, PI, TAU, 42, color.lightened(0.09), 15.0)
	draw_rect(Rect2(558, 364, 164, 57), color.lightened(0.09))
	draw_circle(Vector2(640, 342), 13, color.lightened(0.11))
	for x in range(240, 1050, 55):
		draw_rect(Rect2(x, 449, 10, 119), color.darkened(0.1))
		draw_rect(Rect2(x - 6, 441, 22, 10), color.lightened(0.13))
	for i in range(19):
		var x := float(i) * 72.0 - 10.0
		var y := 509.0 + float((i * 37) % 54)
		_draw_silhouette(Vector2(x, y), 0.72 + float(i % 3) * 0.08)
	_draw_flags()

func _draw_chicago(w: float) -> void:
	var color := definition.far_color
	draw_rect(Rect2(0, 474, w, 110), Color(0.06, 0.27, 0.36, 0.43))
	for i in range(17):
		var x := float(i) * 81.0 - 16.0
		var height := 96.0 + float((i * 67) % 150)
		var width := 47.0 + float((i * 17) % 32)
		draw_rect(Rect2(x, 584.0 - height, width, height), color.lightened(float(i % 4) * 0.025))
		if i % 3 == 0:
			draw_polygon(PackedVector2Array([Vector2(x + width * 0.2, 584.0 - height), Vector2(x + width * 0.5, 548.0 - height), Vector2(x + width * 0.8, 584.0 - height)]), PackedColorArray([color.lightened(0.05)]))
		for wx in range(int(x + 8), int(x + width - 4), 13):
			for wy in range(int(584.0 - height + 14), 573, 23):
				var twinkle := 0.5 + 0.5 * sin(elapsed * 1.5 + float(wx + wy))
				draw_rect(Rect2(wx, wy, 4, 7), Color(0.95, 0.75, 0.4, 0.35 + twinkle * 0.5))
	# The elevated train sweeps through the skyline on a looping track.
	var train_x := fposmod(elapsed * 62.0, w + 260.0) - 260.0
	draw_line(Vector2(0, 461), Vector2(w, 461), Color(0.1, 0.16, 0.22), 8.0)
	draw_line(Vector2(0, 471), Vector2(w, 471), Color(0.5, 0.68, 0.68, 0.7), 2.0)
	draw_rect(Rect2(train_x, 430, 230, 26), Color(0.74, 0.79, 0.79))
	draw_rect(Rect2(train_x + 10, 435, 210, 5), definition.accent_color)
	for wx in range(0, 230, 33):
		draw_rect(Rect2(train_x + wx + 9, 439, 21, 11), Color(0.12, 0.25, 0.33))
	_draw_flags()

func _draw_silhouette(pos: Vector2, scale: float) -> void:
	var c := Color(0.035, 0.055, 0.105, 0.88)
	draw_circle(pos + Vector2(0, -15 * scale), 8 * scale, c)
	draw_rect(Rect2(pos.x - 7 * scale, pos.y - 8 * scale, 14 * scale, 24 * scale), c)
	var wave := sin(elapsed * 4.0 + pos.x) * 7.0
	draw_line(pos + Vector2(-6 * scale, -1), pos + Vector2(-15 * scale, -20 * scale + wave), c, 4.0 * scale)
	draw_line(pos + Vector2(6 * scale, -1), pos + Vector2(16 * scale, -18 * scale - wave), c, 4.0 * scale)

func _draw_crowd(w: float) -> void:
	for i in range(37):
		var x := float(i) * 35.0 + 6.0
		var sway := sin(elapsed * 2.1 + float(i) * 0.73) * 2.6
		var y := 576.0 + sway
		draw_circle(Vector2(x, y), 7.0, Color(0.035, 0.055, 0.105, 0.96))
		draw_rect(Rect2(x - 8, y + 6, 16, 20), Color(0.035, 0.055, 0.105, 0.96))
		if i % 7 == 2:
			var arm := sin(elapsed * 4.0 + i) * 8.0
			draw_line(Vector2(x, y + 10), Vector2(x + 11, y - 15 + arm), definition.accent_color.darkened(0.2), 2.0)

func _draw_flags() -> void:
	for i in range(5):
		var x := 52.0 + float(i) * 295.0
		var y := 310.0 + float(i % 2) * 42.0
		var flutter := sin(elapsed * 3.0 + i) * 8.0
		draw_line(Vector2(x, y - 20), Vector2(x, y + 96), Color(0.62, 0.68, 0.75), 3.0)
		var flag := Color(0.76, 0.16, 0.17) if i % 2 == 0 else Color(0.14, 0.36, 0.68)
		draw_polygon(PackedVector2Array([Vector2(x, y - 16), Vector2(x + 54, y - 8 + flutter), Vector2(x + 48, y + 21), Vector2(x, y + 10)]), PackedColorArray([flag]))
		draw_rect(Rect2(x + 7, y - 11, 10, 3), Color(0.94, 0.91, 0.82, 0.75))

func _draw_stage_lights(w: float) -> void:
	for i in range(2):
		var x := 100.0 if i == 0 else w - 100.0
		var pulse := 0.12 + (sin(elapsed * 2.2 + i * PI) + 1.0) * 0.045
		var beam := Color(definition.accent_color, pulse)
		var lean := sin(elapsed * 0.45 + i) * 90.0
		draw_polygon(PackedVector2Array([Vector2(x, 226), Vector2(x + lean - 45, 584), Vector2(x + lean + 45, 584)]), PackedColorArray([beam]))

func _draw_oval(rect: Rect2, color: Color) -> void:
	draw_ellipse(rect.get_center(), rect.size.x * 0.5, rect.size.y * 0.5, color)

