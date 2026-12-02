extends Node2D

# ==============================================================================
# BuildingWindowLight — Harvest Moon: Friends of Mineral Town (Authentic Port)
# ==============================================================================
# Controls exterior building window lighting at dusk and night.
# Uses CanvasItemMaterial.LIGHT_MODE_UNSHADED so the golden warm window glow
# cuts through the dark blue outdoor CanvasModulate, creating authentic
# cozy illuminated windows at night.
# ==============================================================================

@export var max_window_alpha: float = 1.0
@export var max_glow_alpha: float = 0.55

var window_sprite: Sprite2D = null
var glow_sprite: Sprite2D = null
var current_intensity: float = 0.0

func _ready():
	add_to_group("WindowLights")
	
	window_sprite = get_node_or_null("WindowSprite") as Sprite2D
	glow_sprite = get_node_or_null("GlowSprite") as Sprite2D
	
	# Configure unshaded materials so windows glow at night
	if window_sprite:
		var wmat = CanvasItemMaterial.new()
		wmat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		window_sprite.material = wmat
	
	if glow_sprite:
		var gmat = CanvasItemMaterial.new()
		gmat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		gmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow_sprite.material = gmat
	
	var dnm = get_node_or_null("/root/DayNightManager")
	if dnm and dnm.has_signal("window_light_changed"):
		dnm.window_light_changed.connect(set_intensity)
	
	_update_intensity()

func set_intensity(intensity: float):
	current_intensity = clampf(intensity, 0.0, 1.0)
	
	if window_sprite:
		window_sprite.visible = (current_intensity > 0.005)
		window_sprite.modulate.a = current_intensity * max_window_alpha
	
	if glow_sprite:
		glow_sprite.visible = (current_intensity > 0.005)
		glow_sprite.modulate.a = current_intensity * max_glow_alpha

func _update_intensity():
	var dnm = get_node_or_null("/root/DayNightManager")
	if dnm and dnm.has_method("get_window_light_intensity"):
		set_intensity(dnm.get_window_light_intensity())
	else:
		var gm = get_node_or_null("/root/GameManager")
		if gm:
			var h = gm.hour
			set_intensity(1.0 if (h >= 18 or h < 6) else 0.0)
		else:
			set_intensity(0.0)
