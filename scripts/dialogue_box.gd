extends CanvasLayer

## DialogueBox - Caixa de dialogo autentica do FoMT.
##
## Mostra o nome do falante no nameplate e o texto com efeito de maquina de
## escrever, paginando a cada 3 linhas. A avanca / B fecha.

signal finished()

const TYPE_SPEED: float = 42.0   # caracteres por segundo
const LINES_PER_PAGE: int = 3

@onready var name_plate: NinePatchRect = $NamePlate
@onready var name_label: Label = $NamePlate/NameLabel
@onready var box: TextureRect = $Box
@onready var text_label: Label = $Box/MessageLabel
@onready var arrow: TextureRect = $Box/Arrow

var is_open: bool = false
var hold_open: bool = false
var mute_sfx: bool = false
var compact_mode: bool = false
var box_alpha: float = 1.0
var _was_time_frozen: bool = false
var portrait_rect: TextureRect = null
var _portrait_cache: Dictionary = {}
var _pages: Array = []
var _page: int = 0
var _full_text: String = ""
var _shown: float = 0.0
var _typing: bool = false
var _blink: float = 0.0

# Ignora o proprio input que abriu a caixa (o A que falou com o NPC continua
# propagando na mesma frame e pularia a primeira pagina).
var _armed: bool = false

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	portrait_rect = TextureRect.new()
	portrait_rect.name = "Portrait"
	portrait_rect.position = Vector2(8, 16)
	portrait_rect.size = Vector2(64, 80)
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP
	portrait_rect.visible = false
	add_child(portrait_rect)
	move_child(portrait_rect, 0)

func _process(delta: float) -> void:
	if not is_open:
		return

	if not _armed:
		_armed = true
		return

	if _typing:
		_shown += delta * TYPE_SPEED
		if _shown >= float(_full_text.length()):
			_shown = float(_full_text.length())
			_typing = false
			arrow.visible = true
		text_label.visible_characters = int(_shown)
	else:
		_blink += delta
		arrow.modulate.a = 0.25 + 0.75 * absf(sin(_blink * 4.0))

# --- API ---------------------------------------------------------------------

func _resolve_character_id(speaker: String, character_id: String) -> String:
	var cid := character_id.strip_edges().to_lower()
	if cid != "":
		return cid
	var sp := speaker.strip_edges()
	if sp == "":
		return ""
	var sp_low := sp.to_lower()
	var sched = get_node_or_null("/root/NPCScheduler")
	if sched:
		sched.ensure_loaded()
		if sched.characters.has(sp_low):
			return sp_low
		for key in sched.characters.keys():
			var cname := String(sched.characters[key].get("name", "")).strip_edges().to_lower()
			if cname == sp_low:
				return String(key)
	return sp_low.replace(" ", "_")

func _load_portrait(speaker: String, character_id: String = "", emotion: String = "neutral") -> Texture2D:
	var cid := _resolve_character_id(speaker, character_id)
	if cid == "":
		return null
	var emo := emotion.strip_edges().to_lower()
	if emo == "":
		emo = "neutral"
	var cache_key := "%s:%s" % [cid, emo]
	if _portrait_cache.has(cache_key):
		return _portrait_cache[cache_key]
	var tex: Texture2D = null
	for candidate in [emo, "neutral", "happy"]:
		var path := "res://assets/sprites/characters/%s/portraits/%s.png" % [cid, candidate]
		if ResourceLoader.exists(path):
			tex = load(path)
			break
	_portrait_cache[cache_key] = tex
	return tex

func open(speaker: String, text: String, character_id: String = "", emotion: String = "neutral") -> void:
	if text.strip_edges() == "":
		return

	_pages = _paginate(_resolve_tokens(text))
	_page = 0
	name_label.text = speaker
	# Respeita configurações do Diary: Name (Yes/No) e Face (Yes/No)
	name_plate.visible = GameManager.show_name and speaker.strip_edges() != ""
	if portrait_rect:
		var ptex := _load_portrait(speaker, character_id, emotion) if GameManager.show_portrait else null
		portrait_rect.texture = ptex
		if GameManager.show_portrait and ptex != null:
			var pimg := ptex.get_image()
			var used_end_y := pimg.get_used_rect().end.y if pimg != null else 80
			portrait_rect.position = Vector2(8, 88 - used_end_y)
			portrait_rect.visible = true
		else:
			portrait_rect.visible = false
	visible = true
	is_open = true
	hold_open = false
	_armed = false
	_was_time_frozen = GameManager.time_frozen
	GameManager.time_frozen = true
	box.self_modulate.a = box_alpha
	name_plate.self_modulate.a = box_alpha
	if compact_mode:
		box.position.y = 102.0
		name_plate.position.y = 84.0
		arrow.position.y = 40.0
	else:
		box.position.y = 86.0
		name_plate.position.y = 68.0
		arrow.position.y = 52.0
	if not mute_sfx:
		AudioManager.play_sfx("window_open")
	_show_page()

func advance() -> void:
	if _typing:
		# Primeiro A completa a pagina inteira
		_shown = float(_full_text.length())
		text_label.visible_characters = -1
		_typing = false
		arrow.visible = true
		return

	if _page + 1 < _pages.size():
		_page += 1
		if not mute_sfx:
			AudioManager.play_sfx("cursor")
		_show_page()
	else:
		if hold_open:
			is_open = false
			arrow.visible = false
			finished.emit()
			return
		close()

func close() -> void:
	if not is_open and not visible:
		return
	is_open = false
	hold_open = false
	visible = false
	GameManager.time_frozen = _was_time_frozen
	if not mute_sfx:
		AudioManager.play_sfx("window_close")
	finished.emit()

# --- Interno -----------------------------------------------------------------

func _show_page() -> void:
	_full_text = String(_pages[_page])
	text_label.text = _full_text
	text_label.visible_characters = 0
	_shown = 0.0
	_typing = true
	_blink = 0.0
	arrow.visible = false
	arrow.modulate.a = 1.0

func _paginate(text: String) -> Array:
	var pages: Array = []
	var current: Array = []
	for line in text.split("\n"):
		current.append(line)
		if current.size() >= LINES_PER_PAGE:
			pages.append("\n".join(current))
			current = []
	if not current.is_empty():
		pages.append("\n".join(current))
	if pages.is_empty():
		pages.append(text)
	return pages

## Troca as variaveis do jogo usadas nos textos extraidos.
func _resolve_tokens(text: String) -> String:
	var out := text
	out = out.replace("{player_name}", GameManager.player_name)
	out = out.replace("{wife_nickname}", GameManager.player_name)
	return out

# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not _armed:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			advance()
			return
		if event.keycode in [KEY_X, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			close()
			return
		return

	if event.is_action_pressed("btn_a"):
		get_viewport().set_input_as_handled()
		advance()
	elif event.is_action_pressed("btn_b"):
		get_viewport().set_input_as_handled()
		close()
