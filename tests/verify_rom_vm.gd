extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gm = root.get_node_or_null("GameManager")
	var dlg = root.get_node_or_null("DialogueBox")
	assert(gm != null, "GameManager missing")
	assert(dlg != null, "DialogueBox missing")

	gm.reset_new_game()
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_0)

	# Auto-fecha DialogueBox quando abrir durante execução headless do bytecode
	dlg.visibility_changed.connect(func():
		if dlg.visible:
			dlg.close()
	)

	var vm_cls = load("res://scripts/rom_script_engine.gd")
	var vm = vm_cls.new()

	# 1. Script #0352 (Tool Box, gUnk_080F89D4[352]): executa opcode call 157 (0x9D)
	var state := {"tb": false}
	var ok_tb: bool = vm.run_script_sync(352, {
		"toolbox_cb": func():
			state["tb"] = true
	})
	assert(ok_tb and state["tb"], "Script #0352 should execute call 157 (Tool Box)")

	# 2. Script #0479 (Supermarket Rucksack, gUnk_080F89D4[479]) em pc=0x1E9D:
	#    Compra Rucksack (3000G) -> LEVEL_1 (4 slots), depois Large Rucksack (5000G) -> LEVEL_2 (8 slots)
	gm.gold = 3500
	var buy_cb := func(_sp: String, _pr: String, _o0: String, _o1: String) -> int:
		return 1 # "Buy" (1-based na ROM)

	var ok1: bool = vm.run_script_sync(479, {"npc_state": 15, "choice_cb": buy_cb}, 0x1E9D)
	assert(ok1, "Script #0479 first run failed")
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_1, "Expected LEVEL_1 after buying Rucksack, got %d" % gm.rucksack_level)
	assert(gm.gold == 500, "Expected 500G left after 3000G purchase, got %d" % gm.gold)

	gm.gold = 5500
	var ok2: bool = vm.run_script_sync(479, {"npc_state": 15, "choice_cb": buy_cb}, 0x1E9D)
	assert(ok2, "Script #0479 second run failed")
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_2, "Expected LEVEL_2 after buying Large Rucksack, got %d" % gm.rucksack_level)
	assert(gm.gold == 500, "Expected 500G left after 5000G purchase, got %d" % gm.gold)

	print("VERIFY_ROM_VM_OK")
	quit(0)
