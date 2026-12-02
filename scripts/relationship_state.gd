extends RefCounted
class_name RelationshipState

## RelationshipState - Estado de relacionamentos 1:1 com a ROM (`func_0809EEE8`).
##
## Modela `Npc` (npc.hh/npc.cc), `Bachelorette` (bachelorette.hh/bachelorette.cc),
## `HarvestSprite` (harvest_sprite.hh/harvest_sprite.cc) e estado de casamento/filho.

const BACHELORETTES := ["ann", "elli", "karen", "mary", "popuri", "harvest_goddess"]
const HARVEST_SPRITES := ["chef", "nappy", "hoggy", "bold", "staid", "aqua", "timid"]
const ALL_NPCS := [
	"ann", "elli", "karen", "mary", "popuri",
	"cliff", "doctor", "gray", "kai", "rick",
	"anna", "barley", "basil", "carter", "doug",
	"duke", "ellen", "gotz", "harris", "jeff",
	"lillia", "manna", "may", "saibara", "sasha",
	"stu", "thomas", "won", "zack", "baby",
	"harvest_goddess", "kappa", "gourmet", "lou",
	"chef", "nappy", "hoggy", "bold", "staid", "aqua", "timid"
]

enum SpriteTask {
	TASK_HARVEST = 0,
	TASK_WATER = 1,
	TASK_ANIMALS = 2,
	TASK_NONE = 3,
}

var npcs: Dictionary = {}
var marriage: Dictionary = {
	"married": false,
	"spouse_id": "",
	"wedding_year": 0,
	"wedding_season": 0,
	"wedding_day": 0,
	"has_child": false,
	"child_name": "",
	"child_stage": 0,
}

func _init() -> void:
	reset()

func reset() -> void:
	npcs.clear()
	for cid in ALL_NPCS:
		npcs[cid] = _default_entry(cid)
	marriage = {
		"married": false,
		"spouse_id": "",
		"wedding_year": 0,
		"wedding_season": 0,
		"wedding_day": 0,
		"has_child": false,
		"child_name": "",
		"child_stage": 0,
	}

func _default_entry(cid: String) -> Dictionary:
	# Base Npc (npc.cc: friendship = 50)
	var entry := {
		"friendship": 50,
		"days_since_last_spoken": 0,
		"spoken_today": false,
		"spoken_just_now": false,
		"gifted_today": false,
		"met": false,
	}
	if cid in BACHELORETTES:
		entry["kind"] = "bachelorette"
		entry["love"] = 0
		entry["player_events"] = 0
		entry["days_since_player_event"] = 0
		entry["rival_events"] = 0
		entry["days_since_rival_event"] = 0
		entry["unk_17_4"] = 0
	elif cid in HARVEST_SPRITES:
		entry["kind"] = "harvest_sprite"
		entry["task_exp"] = [0, 0, 0]
		entry["minigame_exp"] = [0, 0, 0]
		entry["current_task"] = SpriteTask.TASK_NONE
		entry["work_days_left"] = 0
		entry["played_minigame"] = false
	else:
		entry["kind"] = "npc"
	return entry

func ensure_npc(cid: String) -> Dictionary:
	if not npcs.has(cid):
		npcs[cid] = _default_entry(cid)
	return npcs[cid]

func has_met(cid: String) -> bool:
	return bool(ensure_npc(cid).get("met", false))

func get_friendship(cid: String) -> int:
	return int(ensure_npc(cid).get("friendship", 50))

func get_love(cid: String) -> int:
	return int(ensure_npc(cid).get("love", 0))

func add_friendship(cid: String, amount: int) -> void:
	var e := ensure_npc(cid)
	e["friendship"] = clampi(int(e.get("friendship", 50)) + amount, 0, 255)

func set_friendship(cid: String, value: int) -> void:
	var e := ensure_npc(cid)
	e["friendship"] = clampi(value, 0, 255)

func add_love(cid: String, amount: int) -> void:
	if not (cid in BACHELORETTES):
		return
	var e := ensure_npc(cid)
	e["love"] = clampi(int(e.get("love", 0)) + amount, 0, 0xFFFF)

func set_love(cid: String, value: int) -> void:
	if not (cid in BACHELORETTES):
		return
	var e := ensure_npc(cid)
	e["love"] = clampi(value, 0, 0xFFFF)

## Espelha `Npc::SetSpokenTo()` (npc.cc)
func mark_spoken(cid: String) -> void:
	var e := ensure_npc(cid)
	if bool(e.get("met", false)):
		e["spoken_today"] = true
		e["spoken_just_now"] = true
	else:
		e["met"] = true
	e["days_since_last_spoken"] = 0

## Espelha `Npc::SetGifted()` (npc.cc)
func mark_gifted(cid: String) -> void:
	var e := ensure_npc(cid)
	e["gifted_today"] = true
	e["days_since_last_spoken"] = 0

## Espelha `Bachelorette::PlayerEventUpdate()` (bachelorette.cc)
func record_player_event(cid: String) -> void:
	if not (cid in BACHELORETTES):
		return
	var e := ensure_npc(cid)
	var count := int(e.get("player_events", 0))
	if count < 6:
		e["player_events"] = count + 1
		e["days_since_player_event"] = 0

## Espelha `Bachelorette::RivalEventUpdate()` (bachelorette.cc)
func record_rival_event(cid: String) -> void:
	if not (cid in BACHELORETTES):
		return
	var e := ensure_npc(cid)
	var count := int(e.get("rival_events", 0))
	if count < 5:
		e["rival_events"] = count + 1
		e["days_since_rival_event"] = 0

## Espelha `HarvestSprite::StartTask()` (harvest_sprite.cc)
func start_sprite_task(cid: String, task: int, days: int) -> void:
	if not (cid in HARVEST_SPRITES):
		return
	var e := ensure_npc(cid)
	e["current_task"] = clampi(task, 0, SpriteTask.TASK_NONE)
	e["work_days_left"] = clampi(days, 0, 7)

## Espelha `HarvestSprite::SetPlayedMinigame()` (harvest_sprite.cc)
func set_sprite_minigame(cid: String, task: int, succeeded: bool) -> void:
	if not (cid in HARVEST_SPRITES):
		return
	if task < 0 or task >= 3:
		return
	var e := ensure_npc(cid)
	e["played_minigame"] = true
	var m_exp: Array = e["minigame_exp"]
	if succeeded and int(m_exp[task]) != 31:
		m_exp[task] = int(m_exp[task]) + 1

	var cur_m := int(m_exp[task])
	var delta := 4
	if cur_m < 6:
		delta = 1
	elif cur_m < 11:
		delta = 2
	elif cur_m < 17:
		delta = 3
	if not succeeded:
		delta = -delta

	var t_exp: Array = e["task_exp"]
	t_exp[task] = clampi(int(t_exp[task]) + delta, 0, 255)
	add_friendship(cid, 1)

## Espelha `DayUpdate` de `npc.cc`, `bachelorette.cc` e `harvest_sprite.cc`.
func day_update(decay_love: bool = false) -> void:
	for cid in npcs.keys():
		var e: Dictionary = npcs[cid]
		var roll := randi() % 100
		var kind := String(e.get("kind", "npc"))

		if kind == "bachelorette":
			if bool(e.get("spoken_today", false)):
				add_love(cid, 200)
			_npc_day_update(e, roll)
			if int(e.get("days_since_last_spoken", 0)) != 0 and roll < 10:
				add_love(cid, -200)
			if decay_love:
				if int(e.get("player_events", 0)) > 5:
					if int(e.get("days_since_last_spoken", 0)) > 4 and (randi() % 100) < 10:
						add_love(cid, -1000)
				else:
					add_love(cid, -100)
			if int(e.get("days_since_player_event", 0)) < 7:
				e["days_since_player_event"] = int(e.get("days_since_player_event", 0)) + 1
			if int(e.get("days_since_rival_event", 0)) < 7:
				e["days_since_rival_event"] = int(e.get("days_since_rival_event", 0)) + 1
		elif kind == "harvest_sprite":
			_npc_day_update(e, roll)
			e["played_minigame"] = false
			var wdl := int(e.get("work_days_left", 0))
			if wdl > 0:
				wdl -= 1
				e["work_days_left"] = wdl
				if wdl == 0:
					e["current_task"] = SpriteTask.TASK_NONE
				add_friendship(cid, -2)
		else:
			_npc_day_update(e, roll)

func _npc_day_update(e: Dictionary, roll: int) -> void:
	if not bool(e.get("spoken_today", false)) and not bool(e.get("gifted_today", false)):
		var d := int(e.get("days_since_last_spoken", 0))
		if d < 31:
			e["days_since_last_spoken"] = d + 1
		if roll < 10:
			e["friendship"] = clampi(int(e.get("friendship", 50)) - 1, 0, 255)
	e["spoken_today"] = false
	e["spoken_just_now"] = false
	e["gifted_today"] = false

func to_save_dict() -> Dictionary:
	return {
		"npcs": npcs.duplicate(true),
		"marriage": marriage.duplicate(true),
	}

func load_from_save_dict(data: Dictionary, legacy_met_npcs: Dictionary = {}) -> void:
	reset()
	var saved_npcs = data.get("npcs", {})
	if saved_npcs is Dictionary:
		for cid in saved_npcs.keys():
			var s = saved_npcs[cid]
			if not (s is Dictionary):
				continue
			var dst := ensure_npc(String(cid))
			for k in s.keys():
				dst[k] = s[k]
	# Migração de saves v1 que só tinham `met_npcs`
	for cid in legacy_met_npcs.keys():
		if bool(legacy_met_npcs[cid]):
			ensure_npc(String(cid))["met"] = true
	var saved_marriage = data.get("marriage", {})
	if saved_marriage is Dictionary:
		for k in marriage.keys():
			if saved_marriage.has(k):
				marriage[k] = saved_marriage[k]
