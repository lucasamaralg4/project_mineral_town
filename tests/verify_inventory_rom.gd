extends SceneTree

## verify_inventory_rom.gd
## Verifica paridade funcional do inventário com a ROM (rucksack.cc / rucksack_item.cc):
## 1. rucksack_items NÃO empilha (1 item por slot) e respeita capacidade 2/4/8
## 2. rucksack_tools (incluindo sementes) empilha até 99
## 3. cycle_tool() e cycle_item() fazem rotação circular completa sem perder itens
## 4. upgrade_rucksack() expande 2 -> 4 -> 8 slots
## 5. Save/Load preserva wrapped e bônus de comida

func _init() -> void:
	await process_frame

	var gm = root.get_node_or_null("GameManager")
	var ss = root.get_node_or_null("SaveSystem")
	assert(gm != null, "GameManager autoload missing")
	assert(ss != null, "SaveSystem autoload missing")

	# 1. Sementes iniciais vão para rucksack_tools (como ToolStack na ROM)
	gm.reset_new_game()
	var found_turnip_seed := false
	for t in gm.rucksack_tools:
		if String(t.get("id", "")) == "turnip_seeds":
			found_turnip_seed = true
			assert(int(t.get("amount", 0)) == 2, "turnip_seeds deve empilhar para 2 em rucksack_tools")
	assert(found_turnip_seed, "Sementes iniciais devem estar em rucksack_tools")

	# 2. rucksack_items NÃO empilha: 2 turnips ocupam 2 slots distintos
	gm.rucksack_level = gm.RucksackLevel.LEVEL_0 # 2 slots
	gm.rucksack_items = [{}, {}]
	gm.held_item = {}
	var turnip: Dictionary = gm.get_item_def("turnip")
	assert(gm.add_item_to_rucksack(turnip), "1o turnip deve caber")
	assert(gm.add_item_to_rucksack(turnip), "2o turnip deve caber no 2o slot (sem empilhar)")
	assert(String(gm.rucksack_items[0].get("id", "")) == "turnip", "Slot 0 ocupado")
	assert(String(gm.rucksack_items[1].get("id", "")) == "turnip", "Slot 1 ocupado")
	assert(int(gm.rucksack_items[0].get("amount", 0)) == 1, "Slot 0 amount == 1")
	assert(not gm.add_item_to_rucksack(turnip), "3o turnip deve ser recusado em LEVEL_0 (2 slots)")

	# 3. upgrade_rucksack() 2 -> 4 -> 8
	assert(gm.upgrade_rucksack(), "Upgrade 0 -> 1 deve funcionar")
	assert(gm.get_rucksack_capacity() == 4, "Capacidade deve ser 4")
	assert(gm.upgrade_rucksack(), "Upgrade 1 -> 2 deve funcionar")
	assert(gm.get_rucksack_capacity() == 8, "Capacidade deve ser 8")
	assert(not gm.upgrade_rucksack(), "Nao deve passar de LEVEL_2")

	# 4. cycle_tool() rotaciona circularmente por todas as ferramentas
	gm.reset_new_game()
	var first_tool: String = gm.get_equipped_tool()
	var seen_tools: Array[String] = [first_tool]
	for _i in range(8):
		gm.cycle_tool()
		seen_tools.append(gm.get_equipped_tool())
	assert(seen_tools.has("WateringCan") and seen_tools.has("Sickle") and seen_tools.has("Axe") and seen_tools.has("Hammer") and seen_tools.has("turnip_seeds"), "cycle_tool deve percorrer toda a fila")
	assert(gm.get_equipped_tool() == first_tool, "Após uma volta completa, deve retornar à ferramenta inicial")

	# 5. cycle_item() rotaciona circularmente pelos itens
	gm.rucksack_items = [{}, {}, {}, {}, {}, {}, {}, {}]
	gm.held_item = {}
	gm.add_item_to_rucksack(gm.get_item_def("turnip"))
	gm.add_item_to_rucksack(gm.get_item_def("potato"))
	gm.cycle_item()
	assert(String(gm.held_item.get("id", "")) == "turnip", "1o cycle_item pega turnip")
	gm.cycle_item()
	assert(String(gm.held_item.get("id", "")) == "potato", "2o cycle_item pega potato")
	gm.cycle_item()
	assert(String(gm.held_item.get("id", "")) == "turnip", "3o cycle_item volta para turnip")

	# 6. wrapped e bônus sobrevivem ao Save/Load
	gm.held_item["wrapped"] = true
	gm.held_item["stamina_bonus"] = 5
	assert(ss.save_game(2), "save_game(2) failed")
	gm.held_item = {}
	assert(ss.load_game(2), "load_game(2) failed")
	assert(bool(gm.held_item.get("wrapped", false)), "wrapped deve persistir no save")
	assert(int(gm.held_item.get("stamina_bonus", 0)) == 5, "stamina_bonus deve persistir no save")
	ss.delete_save(2)

	print("VERIFY_INVENTORY_ROM_OK")
	quit(0)
