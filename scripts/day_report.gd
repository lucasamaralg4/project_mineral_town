extends CanvasLayer

## DayReport - Relatório de fim de dia exibido ao acordar.
##
## Mostra o que foi enviado no shipping bin (que paga no dia seguinte, como no
## GBA), o ouro atual e o estado da plantação. Fecha com A/B/Enter.

signal closed()

@onready var dim: ColorRect = $Dim
@onready var panel: TextureRect = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var body_label: Label = $Panel/BodyLabel
@onready var hint_label: Label = $Panel/HintLabel

var _open: bool = false

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

func is_open() -> bool:
	return _open

func show_report(report: Dictionary) -> void:
	var season_en: String = String(report.get("season", "SP"))
	var weekday: String = String(report.get("weekday", "Mon"))
	var day: int = int(report.get("day", 1))
	var earnings: int = int(report.get("earnings", 0))
	var gold: int = int(report.get("gold_after", GameManager.gold))
	var ripe: int = int(report.get("ripe", 0))
	var growing: int = int(report.get("growing", 0))

	title_label.text = "Day %d - %s" % [day, weekday]

	var lines: Array[String] = []
	if earnings > 0:
		lines.append("Shipped: +%d G" % earnings)
	else:
		lines.append("Nothing was shipped.")
	lines.append("Gold: %d G" % gold)
	lines.append("")
	lines.append("Ripe: %d   Growing: %d" % [ripe, growing])

	body_label.text = "\n".join(lines)
	hint_label.text = "A: start the day"

	_open = true
	visible = true
	GameManager.time_frozen = true
	AudioManager.play_sfx("window_open")
	print("[DayReport] %s | %s %s | +%d G -> %d G | maduras %d | crescendo %d" % [
		title_label.text, season_en, weekday, earnings, gold, ripe, growing
	])

func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	GameManager.time_frozen = false
	AudioManager.play_sfx("window_close")
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return

	var dismiss := false

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_Z, KEY_ENTER, KEY_SPACE, KEY_X, KEY_ESCAPE, KEY_KP_ENTER]:
			dismiss = true
	elif event.is_action_pressed("btn_a") or event.is_action_pressed("btn_b"):
		dismiss = true

	if dismiss:
		get_viewport().set_input_as_handled()
		close()
