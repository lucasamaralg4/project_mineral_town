extends RefCounted
class_name RomScriptEngine

## Port 1:1 de `AScriptEngine` (`re_tools/fomt-decomp/src/script_engine.cc`).
## Executa diretamente o bytecode `RIFF SCR ` extraído de `baserom.gba` (`data/rom_scripts.json`).

const SCRIPTS_DB_PATH := "res://data/rom_scripts.json"
const STACK_MAX := 100
const VMMEM_MAX := 100

static var _scripts_cache: Dictionary = {}
static var _cache_loaded: bool = false

var code: PackedByteArray = PackedByteArray()
var pc: int = 0
var strings: Array = []
var jump_bytes: PackedByteArray = PackedByteArray()
var stack: Array[int] = []
var vmmem: Array[int] = []
var unk_348: int = 0

var _context: Dictionary = {}
var _speaker_id: int = 0
var _speaker_name: String = ""
var _portrait_id: int = 0
var _dialogue_open: bool = false

static func ensure_loaded() -> void:
	if _cache_loaded:
		return
	_cache_loaded = true
	if not FileAccess.file_exists(SCRIPTS_DB_PATH):
		push_error("[RomScriptEngine] %s não encontrado" % SCRIPTS_DB_PATH)
		return
	var f := FileAccess.open(SCRIPTS_DB_PATH, FileAccess.READ)
	var j := JSON.new()
	if j.parse(f.get_as_text()) == OK and j.data is Dictionary:
		_scripts_cache = j.data.get("scripts", {})
	f.close()
	print("[RomScriptEngine] %d scripts ROM carregados." % _scripts_cache.size())

func load_script(script_id: int) -> bool:
	ensure_loaded()
	var key := str(script_id)
	if not _scripts_cache.has(key):
		return false
	var entry: Dictionary = _scripts_cache[key]
	code = Marshalls.base64_to_raw(String(entry.get("code_b64", "")))
	strings = entry.get("strings", [])
	var jb := String(entry.get("jump_b64", ""))
	jump_bytes = Marshalls.base64_to_raw(jb) if jb != "" else PackedByteArray()
	pc = 0
	stack.clear()
	vmmem.resize(VMMEM_MAX)
	vmmem.fill(0)
	unk_348 = 0
	_speaker_id = 0
	_speaker_name = ""
	_portrait_id = 0
	_dialogue_open = false
	return code.size() > 0

func _s32(v: int) -> int:
	v = v & 0xFFFFFFFF
	return v - 0x100000000 if (v & 0x80000000) != 0 else v

func _opcode(offset: int) -> int:
	return code[offset] & 0x7F

func _opcode_flag(offset: int) -> int:
	return code[offset] >> 7

func _u32_at(buf: PackedByteArray, off: int) -> int:
	return buf[off] | (buf[off + 1] << 8) | (buf[off + 2] << 16) | (buf[off + 3] << 24)

func _operand32(offset: int) -> int:
	var res := code[offset + 1] | (code[offset + 2] << 8) | (code[offset + 3] << 16) | (code[offset + 4] << 24)
	if _opcode_flag(offset) != 0:
		res += unk_348
	return res

func _operand16(offset: int) -> int:
	var res := code[offset + 1] | (code[offset + 2] << 8)
	if _opcode_flag(offset) != 0:
		res += unk_348
	return res

func _operand8(offset: int) -> int:
	var res := code[offset + 1]
	if _opcode_flag(offset) != 0:
		res += unk_348
	return res

func _push(val: int) -> void:
	if stack.size() < STACK_MAX:
		stack.append(_s32(val))

func _pop() -> int:
	if stack.is_empty():
		return 0
	return stack.pop_back()

func _top() -> int:
	if stack.is_empty():
		return 0
	return stack[stack.size() - 1]

func _set_top(val: int) -> void:
	if not stack.is_empty():
		stack[stack.size() - 1] = _s32(val)

func get_string(id: int) -> String:
	if id >= 0 and id < strings.size():
		return String(strings[id])
	return "Error"

func run_script(script_id: int, context: Dictionary = {}, start_pc: int = 0) -> bool:
	_context = context
	if not load_script(script_id):
		return false
	if start_pc > 0:
		pc = start_pc

	var steps := 0
	while pc >= 0 and pc < code.size() and steps < 50000:
		steps += 1
		var status := _exec_step()
		if status == 1:
			return true
		if status < 0:
			return false
		if status == 2:
			var call_id := _operand32(pc)
			pc += 5
			if call_id == 33 and not _context.get("headless_auto_advance", false):
				await _on_call_async(call_id)
			elif call_id in [36, 157] and not _context.get("headless_sync_cb", false):
				await _on_call_async(call_id)
			else:
				_on_call_sync(call_id)
	return true


func run_script_sync(script_id: int, context: Dictionary = {}, start_pc: int = 0) -> bool:
	_context = context
	if not load_script(script_id):
		return false
	if start_pc > 0:
		pc = start_pc

	var steps := 0
	while pc >= 0 and pc < code.size() and steps < 50000:
		steps += 1
		var status := _exec_step()
		if status == 1:
			return true
		if status < 0:
			return false
		if status == 2:
			var call_id := _operand32(pc)
			pc += 5
			_on_call_sync(call_id)
	return true


## Executa 1 instrução do bytecode: retorna 0 (continua), 1 (end), 2 (call pendente), -1 (erro).
func _exec_step() -> int:
	var op := _opcode(pc)
	match op:
		0x00: # nop
			pc += 1
		0x01: # equ
			var op2 := _pop()
			var op1 := _top()
			vmmem[op1] = op2
			_set_top(op2)
			pc += 1
		0x02: # addequ
			var op2 := _pop()
			var op1 := _top()
			var val := vmmem[op1] + op2
			vmmem[op1] = val
			_set_top(val)
			pc += 1
		0x03: # subequ
			var op2 := _pop()
			var op1 := _top()
			var val := vmmem[op1] - op2
			vmmem[op1] = val
			_set_top(val)
			pc += 1
		0x04: # mulequ
			var op2 := _pop()
			var op1 := _top()
			var val := vmmem[op1] * op2
			vmmem[op1] = val
			_set_top(val)
			pc += 1
		0x05: # divequ
			var op2 := _pop()
			if op2 == 0:
				return -1
			var op1 := _top()
			var val := int(vmmem[op1] / op2)
			vmmem[op1] = val
			_set_top(val)
			pc += 1
		0x06: # modequ
			var op2 := _pop()
			if op2 == 0:
				return -1
			var op1 := _top()
			var val := vmmem[op1] % op2
			vmmem[op1] = val
			_set_top(val)
			pc += 1
		0x07: # add
			var op2 := _pop()
			_set_top(_top() + op2)
			pc += 1
		0x08: # sub
			var op2 := _pop()
			_set_top(_top() - op2)
			pc += 1
		0x09: # mul
			var op2 := _pop()
			_set_top(_top() * op2)
			pc += 1
		0x0A: # div
			var op2 := _pop()
			if op2 == 0:
				return -1
			_set_top(int(_top() / op2))
			pc += 1
		0x0B: # mod
			var op2 := _pop()
			if op2 == 0:
				return -1
			_set_top(_top() % op2)
			pc += 1
		0x0C: # and
			var op2 := _pop()
			_set_top(1 if (_top() != 0 and op2 != 0) else 0)
			pc += 1
		0x0D: # or
			var op2 := _pop()
			_set_top(1 if (_top() != 0 or op2 != 0) else 0)
			pc += 1
		0x0E: # inc
			_set_top(_top() + 1)
			pc += 1
		0x0F: # dec
			_set_top(_top() - 1)
			pc += 1
		0x10: # neg
			_set_top(-_top())
			pc += 1
		0x11: # not
			_set_top(1 if _top() == 0 else 0)
			pc += 1
		0x12: # cmp
			var op2 := _pop()
			var op1 := _pop()
			if op1 > op2:
				_push(1)
			elif op1 < op2:
				_push(-1)
			else:
				_push(0)
			pc += 1
		0x13: # pushm
			var idx := _operand32(pc)
			_push(vmmem[idx])
			pc += 5
		0x14: # popm
			var idx := _operand32(pc)
			vmmem[idx] = _pop()
			pc += 5
		0x15: # dup
			_push(_top())
			pc += 1
		0x16: # pop
			_pop()
			pc += 1
		0x17: # push
			_push(_operand32(pc))
			pc += 5
		0x18: # b
			pc = _operand32(pc)
		0x19: # blt
			var target := _operand32(pc)
			pc += 5
			if _pop() < 0:
				pc = target
		0x1A: # ble
			var target := _operand32(pc)
			pc += 5
			if _pop() <= 0:
				pc = target
		0x1B: # beq
			var target := _operand32(pc)
			pc += 5
			if _pop() == 0:
				pc = target
		0x1C: # bne
			var target := _operand32(pc)
			pc += 5
			if _pop() != 0:
				pc = target
		0x1D: # bge
			var target := _operand32(pc)
			pc += 5
			if _pop() >= 0:
				pc = target
		0x1E: # bgt
			var target := _operand32(pc)
			pc += 5
			if _pop() > 0:
				pc = target
		0x1F: # bi
			pc = _pop()
		0x20: # end
			pc += 1
			return 1
		0x21: # call
			return 2
		0x22: # push16
			_push(_operand16(pc))
			pc += 3
		0x23: # push8
			_push(_operand8(pc))
			pc += 2
		0x24: # select (binary search on JUMP table)
			var jt_idx := _operand32(pc)
			var value := _pop()
			var jt_off := _u32_at(jump_bytes, jt_idx * 4)
			var count := _u32_at(jump_bytes, jt_off)
			var def_target := _s32(_u32_at(jump_bytes, jt_off + 4))
			var matched := false
			for i in range(count):
				var ent_val := _s32(_u32_at(jump_bytes, jt_off + 8 + i * 8))
				var ent_tgt := _u32_at(jump_bytes, jt_off + 8 + i * 8 + 4)
				if ent_val == value:
					pc = ent_tgt
					matched = true
					break
			if not matched:
				if def_target > 0:
					pc = def_target
				else:
					pc += 5
		_:
			push_warning("[RomScriptEngine] Opcode desconhecido: 0x%02X em pc=%d" % [op, pc])
			return -1
	return 0

func _on_call_async(id: int) -> void:
	match id:
		33: # ShowString(str_id)
			var str_id := _pop()
			var txt := get_string(str_id).strip_edges()
			if DialogueBox:
				DialogueBox.open(_speaker_name, txt, _speaker_name.to_lower())
				if DialogueBox.is_open:
					await DialogueBox.finished
		36: # Choice2(prompt_id, opt0_id, opt1_id) -> consome 3 args, deixa vmmem_idx na pilha e empilha escolha (0 ou 1)
			var opt1_id := _pop()
			var opt0_id := _pop()
			var prompt_id := _pop()
			var prompt_txt := get_string(prompt_id).strip_edges()
			var opt0 := get_string(opt0_id).strip_edges()
			var opt1 := get_string(opt1_id).strip_edges()
			var choice := 1
			if _context.has("choice_cb") and _context["choice_cb"] is Callable:
				choice = await _context["choice_cb"].call(_speaker_name, prompt_txt, opt0, opt1)
			_push(choice)
		157: # OpenToolBoxUI (0x9D)
			if _context.has("toolbox_cb") and _context["toolbox_cb"] is Callable:
				await _context["toolbox_cb"].call()


func _on_call_sync(id: int) -> void:
	match id:
		20: # GetNPCState(npc_id)
			var _npc_id := _pop()
			_push(int(_context.get("npc_state", 0)))
		31: # OpenDialogue
			_dialogue_open = true
		32: # CloseDialogue
			_dialogue_open = false
			if DialogueBox and DialogueBox.is_open:
				DialogueBox.close()
		33: # Headless auto-advance
			var _str_id := _pop()
		36: # Headless sync choice_cb
			var opt1_id := _pop()
			var opt0_id := _pop()
			var prompt_id := _pop()
			var choice := 1
			if _context.has("choice_cb") and _context["choice_cb"] is Callable:
				choice = int(_context["choice_cb"].call(_speaker_name, get_string(prompt_id).strip_edges(), get_string(opt0_id).strip_edges(), get_string(opt1_id).strip_edges()))
			_push(choice)
		44: # SetSpeaker(npc_id)
			_speaker_id = _pop()
			if _speaker_id == 17:
				_speaker_name = "Jeff"
		47: # SetPortrait(portrait_id)
			_portrait_id = _pop()
		51, 53: # SetPlayerFacing / WaitAnim(dir, anim)
			var _a := _pop()
			var _b := _pop()
		61: # GetFlag / GetUpgradeLevel(flag_id)
			var flag_id := _pop()
			var res := 0
			if flag_id == 44: # Rucksack::GetUpgradeLevel()
				res = GameManager.rucksack_level
			elif flag_id >= 0 and flag_id <= 6:
				if flag_id == 6:
					var w := GameManager.weather.to_lower()
					res = 3 if w in ["typhoon", "storm", "stormy"] else (4 if w == "blizzard" else 0)
			_push(res)
		13: # PlayFanfare / GiveItem(arg1, arg2)
			var _a := _pop()
			var _b := _pop()
		116, 172, 173: # Cosmetic / anim / wait
			pass
		128: # NPC anim
			var _a := _pop()
		157: # Headless sync toolbox_cb
			if _context.has("toolbox_cb") and _context["toolbox_cb"] is Callable:
				_context["toolbox_cb"].call()
		201: # Rucksack::Upgrade() (0xC9)
			GameManager.upgrade_rucksack()
		236: # GetGold() (0xEC)
			_push(GameManager.gold)
		238: # SpendGold(amount) (0xEE)
			var amt := _pop()
			GameManager.add_gold(-amt)
		_:
			pass
