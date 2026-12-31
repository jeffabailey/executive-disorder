class_name PixelUi
extends RefCounted
## The shared arcade look of the menus and the match display.

const PixelFont = preload("res://content/fonts/PressStart2P-Regular.ttf")
const TEXT_SIZE := 18
const PLAYER_COLORS: Array[Color] = [Color("3fa9ff"), Color("ff4a3d")]
const GOLD := Color("ffd83a")
const OUTLINE_BLUE := Color("0a1a8c")
const PANEL := Color(0.02, 0.03, 0.1, 0.9)
const FOOTER_TOP := 684.0
const HEADING_SHADER := "shader_type canvas_item;
varying float height;
uniform float glyph_height;
void vertex() { height = VERTEX.y / glyph_height; }
void fragment() { COLOR.rgb = mix(vec3(1.0, 0.9, 0.1), vec3(1.0, 0.13, 0.05), clamp(height, 0.0, 1.0)); }"

## Pixel text with a dark outline; it shrinks when it is wider than its space.
static func text(canvas: CanvasItem, words: String, baseline: Vector2, width: float, align: HorizontalAlignment, size: int, color: Color) -> void:
	var needed := PixelFont.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var fitted := size if needed <= width else int(size * width / needed)
	canvas.draw_string_outline(PixelFont, baseline, words, align, width, fitted, 8, Color(0, 0, 0, color.a))
	canvas.draw_string(PixelFont, baseline, words, align, width, fitted, color)

## The white and blue border that the logo has, for the largest text.
static func logo_outline(canvas: CanvasItem, words: String, baseline: float, size: int) -> void:
	canvas.draw_string_outline(PixelFont, Vector2(0, baseline), words, HORIZONTAL_ALIGNMENT_CENTER, 1280, size, 18, Color.WHITE)
	canvas.draw_string_outline(PixelFont, Vector2(0, baseline), words, HORIZONTAL_ALIGNMENT_CENTER, 1280, size, 12, OUTLINE_BLUE)

## The gold and red gradient of the logo. Draw logo_outline behind it.
static func heading(words: String, size: int, top: float) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", PixelFont)
	label.add_theme_font_size_override("font_size", size)
	label.position = Vector2(0, top)
	label.size = Vector2(1280, size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gradient := ShaderMaterial.new()
	gradient.shader = Shader.new()
	gradient.shader.code = HEADING_SHADER
	gradient.set_shader_parameter("glyph_height", float(size))
	label.material = gradient
	return label

static func box(canvas: CanvasItem, rect: Rect2, border: Color) -> void:
	canvas.draw_rect(rect.grow(8), Color(0, 0, 0, 0.9))
	canvas.draw_rect(rect.grow(5), border)
	canvas.draw_rect(rect, Color(PANEL, 1.0))

static func footer(canvas: CanvasItem, words: String) -> void:
	canvas.draw_rect(Rect2(0, FOOTER_TOP, 1280, 720 - FOOTER_TOP), PANEL)
	text(canvas, words, Vector2(0, FOOTER_TOP + 28), 1280, HORIZONTAL_ALIGNMENT_CENTER, TEXT_SIZE, Color.WHITE)
