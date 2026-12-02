class_name ROMWaterAnimator
extends Node2D

## ROMWaterAnimator - Reproduz exatamente os frames de agua/cachoeira/mar
## extraidos da tabela 0x080A4C38 e descritores 0x08107114..0x08107204 da ROM.

const MANIFEST_PATH := "res://assets/tilesets/world/water_anims/water_anims.json"
static var _manifest_cache: Dictionary = {}
static var _manifest_loaded: bool = false

var _layers: Array[Dictionary] = []


static func _get_manifest() -> Dictionary:
	if _manifest_loaded:
		return _manifest_cache
	_manifest_loaded = true
	if not FileAccess.file_exists(MANIFEST_PATH):
		return _manifest_cache
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return _manifest_cache
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_manifest_cache = parsed
	return _manifest_cache


func setup(map_id: int) -> void:
	for child in get_children():
		child.queue_free()
	_layers.clear()

	var manifest := _get_manifest()
	var key := str(map_id)
	if not manifest.has(key):
		return

	var entries: Array = manifest[key]
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var frames_paths: Array = entry.get("frames", [])
		var textures: Array[Texture2D] = []
		for p in frames_paths:
			var sp := String(p)
			var tex: Texture2D = null
			if ResourceLoader.exists(sp):
				tex = load(sp)
			if tex == null:
				var abs_p := ProjectSettings.globalize_path(sp)
				if FileAccess.file_exists(abs_p):
					var img := Image.load_from_file(abs_p)
					if img != null and not img.is_empty():
						tex = ImageTexture.create_from_image(img)
			if tex != null:
				textures.append(tex)
		if textures.is_empty():
			continue

		var spr := Sprite2D.new()
		spr.centered = false
		spr.position = Vector2(float(entry.get("x", 0)), float(entry.get("y", 0)))
		spr.texture = textures[0]
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(spr)

		var dur_ticks: float = maxf(1.0, float(entry.get("duration_ticks", 10)))
		_layers.append({
			"sprite": spr,
			"textures": textures,
			"period": dur_ticks / 60.0,
			"timer": 0.0,
			"frame": 0,
		})


func _process(delta: float) -> void:
	for layer in _layers:
		var textures: Array = layer["textures"]
		if textures.size() <= 1:
			continue
		var period: float = float(layer["period"])
		var t: float = float(layer["timer"]) + delta
		if t >= period:
			var steps := int(t / period)
			t = fmod(t, period)
			var next_frame: int = (int(layer["frame"]) + steps) % textures.size()
			layer["frame"] = next_frame
			var spr: Sprite2D = layer["sprite"]
			spr.texture = textures[next_frame]
		layer["timer"] = t
