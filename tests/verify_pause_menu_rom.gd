extends SceneTree

## verify_pause_menu_rom.gd
## Verifica os menus START e SELECT 1:1 com a ROM:
## - START: barra inferior 240x24 em y=136 com os 7 ícones navegáveis (0x71E7A8) + cursor
## - SELECT: open_memo() abre diretamente o Memo
## - World Map: fundo 240x104 + regiões 0x080FD080 + Pete/Dog/NPCs
## - Farm Map: fundo farm_normal/winter + grade 43x25 + Pete/Dog
## - Memo (8 abas) & Earnings: linhas com ícones reais da ROM

func _memo_texts(memo_list: VBoxContainer) -> String:
	var parts: Array[String] = []
	for row in memo_list.get_children():
		for child in row.get_children():
			if child is Label:
				parts.append(child.text)
	return "\n".join(parts)

func _init() -> void:
	await process_frame

	var pm = root.get_node_or_null("PauseMenu")
	var gm = root.get_node_or_null("GameManager")
	assert(pm != null and gm != null, "Autoloads missing")

	gm.reset_new_game()
	gm.animals.add_chicken("Clucky", 7, 7)
	gm.animals.add_cow("Bessie", 34, 21)
	gm.animals.add_sheep("Fluffy", 20, 14)

	# 1. START menu (240x24 bottom bar with 7 ROM icons)
	pm.open()
	assert(pm.is_open, "PauseMenu deve abrir")
	assert(pm.OPTIONS.size() == 7, "Menu START deve ter as 7 opções da ROM")
	assert(pm.start_icon_nodes.size() == 7, "Barra START deve ter os 7 ícones extraídos")
	for tr in pm.start_icon_nodes:
		assert(tr.texture != null, "Ícone START não pode ser nulo")
	assert(pm.panel.position == Vector2(0, 136), "Barra START deve ficar em y=136")
	assert(pm.panel.size == Vector2(240, 24), "Barra START deve ter 240x24")
	assert(pm.start_bar.visible and pm.bar_label.text == "Diary", "Barra deve iniciar em Diary")
	assert(not pm.dim_rect.visible, "Dim deve ficar oculto na barra START")

	pm._handle_horizontal(1)
	assert(pm.bar_label.text == "Rucksack", "A/D deve trocar para Rucksack")

	# 2. Diary (1:1 com a ROM: Diary Save/Load, Data 1/2, Buttons, Clock, Face, Name)
	pm.selected = 0
	pm.activate()
	assert(pm.current_screen == pm.Screen.DIARY, "Deve abrir Diary")
	assert(pm.panel.size == Vector2(240, 160), "Subtela ocupa 240x160")
	assert(pm.diary_view.visible, "DiaryView deve estar visivel")
	assert(pm.diary_desc_label.text == "Write in diary.", "Diary deve iniciar com Write in diary.")
	pm.diary_cursor = 2 # Clock
	pm.activate()
	assert(not gm.show_clock, "Clock toggle deve desligar relógio")
	var hud = root.get_node_or_null("HUD")
	if hud and hud.get("clock_container"):
		assert(not hud.clock_container.visible, "HUD clock_container deve ocultar")
	pm.activate()
	assert(gm.show_clock, "Clock toggle deve religar relógio")
	if hud and hud.get("clock_container"):
		assert(hud.clock_container.visible, "HUD clock_container deve reaparecer")
	pm.diary_cursor = 4 # Name
	pm.activate()
	assert(not gm.show_name, "Name toggle deve desligar nome")
	pm.activate()
	assert(gm.show_name, "Name toggle deve religar nome")

	# Verifica DialogueBox respeitando Face e Name
	var dlg = root.get_node_or_null("DialogueBox")
	if dlg:
		gm.show_portrait = false
		gm.show_name = false
		dlg.open("Ann", "Hi!")
		assert(not dlg.name_plate.visible, "NamePlate deve ocultar quando show_name=false")
		assert(not dlg.portrait_rect.visible, "Portrait deve ocultar quando show_portrait=false")
		dlg.close()
		gm.show_portrait = true
		gm.show_name = true
		dlg.open("Ann", "Hi!")
		assert(dlg.name_plate.visible, "NamePlate deve aparecer quando show_name=true")
		assert(dlg.portrait_rect.visible and dlg.portrait_rect.texture != null, "Portrait deve aparecer quando show_portrait=true")
		dlg.close()
		dlg.open("Mayor Thomas", "Welcome!", "thomas")
		assert(dlg.portrait_rect.visible and dlg.portrait_rect.texture != null, "Portrait via character_id deve carregar thomas")
		dlg.close()
		dlg.open("Baby", "Goo!", "baby")
		assert(dlg.portrait_rect.visible and dlg.portrait_rect.texture != null, "Portrait de baby deve fazer fallback para happy.png")
		dlg.close()
		pm.is_open = true
		gm.time_frozen = true

	# 3. World Map (0x080FD080 + Pete + Dog + Time Window em y=0..104)
	pm.current_screen = pm.Screen.MAIN
	pm.selected = 2
	pm.activate()
	assert(pm.current_screen == pm.Screen.WORLD_MAP, "Deve abrir World Map")
	assert(pm.sub_container.position == Vector2(0, 0), "World Map deve ocupar topo y=0")
	assert(not pm.title_label.visible and not pm.hint_label.visible, "World Map sem barra extra de titulo/dica")
	assert(pm.world_map_regions.size() >= 20, "Regiões 0x080FD080 devem estar carregadas")
	assert(pm.map_canvas.visible and pm.map_canvas.bg_tex != null, "World Map deve exibir textura da ROM")
	assert(not pm.map_canvas.time_data.is_empty(), "Time Window deve ter dados do HUD")
	assert(pm.hand_cursor.visible and pm.hand_cursor.z_index >= 20, "Mãozinha deve ficar visível acima do mapa")
	assert(pm.map_canvas.markers.size() >= 2, "World Map deve ter marcadores de Pete e Dog")
	var first_region: String = pm.sub_body_label.text
	pm.world_cursor_pos = Vector2(20, 40) # Mother's Hill
	pm._update_world_map_hover()
	assert(pm.sub_body_label.text.contains("Harvest Goddess") and not pm.sub_body_label.text.contains("\n\n"), "Mother's Hill deve exibir descrição limpa sem \\n\\n")
	pm.world_cursor_pos = Vector2(132, 8) # Supermarket
	pm._update_world_map_hover()
	assert(pm.sub_body_label.text.contains("Seeds and ingredients"), "Supermarket modo normal")
	pm.activate()
	assert(pm.sub_body_label.text.contains("Hours: 9AM-5PM"), "Supermarket modo detalhe com Z deve exibir horários")
	pm.activate()
	pm.world_cursor_pos = Vector2(228, 94) # Time Window Weather
	pm._update_world_map_hover()
	assert(pm.sub_body_label.text.contains("weather"), "Cursor sobre Time Window deve exibir descrição do clima")
	assert(pm.sub_body_label.text != first_region, "Mover cursor deve atualizar descrição")

	# 4. Farm Map (tela cheia 240x160 em escala 0.5x rolável + farm_tiles + crops + Pete + Dog)
	gm.field.plots[0]["state"] = 7 # GROWING
	gm.field.plots[0]["crop_id"] = "turnip"
	gm.field.plots[0]["stage"] = 1
	pm.current_screen = pm.Screen.MAIN
	pm.selected = 3
	pm.activate()
	assert(pm.current_screen == pm.Screen.FARM_MAP, "Deve abrir Farm Map")
	assert(pm.map_canvas.visible and pm.map_canvas.bg_tex != null, "Farm Map deve exibir farm_normal/winter.png")
	assert(pm.map_canvas.farm_tiles_tex != null, "Farm Map deve usar farm_tiles.png real")
	assert(pm.map_canvas.farm_crop_textures.size() >= 1, "Farm Map deve carregar textura real da plantação")
	assert(pm.map_canvas.size == Vector2(240, 160), "Farm Map deve ocupar 240x160")
	assert(not pm.title_label.visible and not pm.sub_body_label.visible, "Farm Map sem barras extras")
	assert(pm.map_canvas.markers.size() >= 2, "Farm Map deve ter Pete e Dog")
	var cam_before: Vector2 = pm.farm_map_cam
	pm._handle_horizontal(1)
	assert(pm.farm_map_cam.x != cam_before.x or pm.farm_map_cam.x == 272.0, "Farm Map deve rolar horizontalmente")

	# 5. Earnings (abre direto na aba Earnings Report + daily_ledger)
	gm.add_gold(350)
	gm.add_gold(-120)
	assert(gm.story.season_income >= 350, "StoryState deve registrar season_income")
	assert(gm.story.season_expenses >= 120, "StoryState deve registrar season_expenses")
	assert(int(gm.story.daily_ledger[gm.day - 1]["income"]) >= 350, "daily_ledger deve registrar income do dia")
	pm.current_screen = pm.Screen.MAIN
	pm.selected = 4
	pm.activate()
	assert(pm.current_screen == pm.Screen.MEMO and pm.memo_tab == 5, "Earnings deve abrir diretamente na aba Earnings Report (tab 5)")
	assert(pm.report_canvas.visible and pm.report_canvas.title_str == "Earnings Report", "ReportCanvas deve exibir Earnings Report")
	assert(not pm.title_label.visible and not pm.hint_label.visible, "Earnings/Memo nao deve exibir footer/barra extra")
	pm._handle_horizontal(1)
	assert(pm.memo_tab == 6 and pm.report_canvas.title_str == "Tool Level List", "A/D deve trocar de aba no Report")

	# 6. Tutorial (lista de topicos da ROM + leitura)
	pm.current_screen = pm.Screen.MAIN
	pm.selected = 6
	pm.activate()
	assert(pm.current_screen == pm.Screen.TUTORIAL, "Deve abrir Tutorial")
	assert(not pm.map_canvas.visible and not pm.report_canvas.visible, "Tutorial nao deve exibir canvas de mapa/report")
	assert(pm.tutorial_canvas.visible and pm.tutorial_canvas.topics.size() >= 8, "Tutorial deve carregar os 8 topicos base da ROM")
	assert(String(pm.tutorial_canvas.topics[0].get("title", "")) == "Controls", "Primeiro topico da ROM deve ser Controls")
	pm._handle_vertical(1)
	assert(pm.tutorial_cursor == 1, "W/S deve navegar na lista do Tutorial")
	pm.activate()
	assert(pm.tutorial_reading and pm.tutorial_canvas.is_reading, "Z deve abrir a leitura do topico")
	pm.tutorial_reading = false
	pm.close()

	# 7. SELECT (M) -> abre Memo diretamente na aba 0 (<FarmName> Property) + todas as 8 abas + scroll W/S
	pm.open_memo()
	assert(pm.is_open and pm.opened_via_select, "SELECT deve abrir diretamente")
	assert(pm.current_screen == pm.Screen.MEMO and pm.memo_tab == 0, "SELECT deve abrir direto em Property (tab 0)")
	assert(pm.report_canvas.title_str.ends_with("Property"), "Tab 0 deve exibir <FarmName> Property")
	for icon_name in ["icon_chicken_feed.png", "icon_animal_fodder.png", "icon_lumber.png", "icon_recipe_book.png", "task_water.png", "task_harvest.png", "task_animals.png", "heart_small_pink.png", "heart_small_empty.png"]:
		assert(pm._load_tex("res://assets/ui/menu_rom/earnings_icons/" + icon_name) != null, "Icone earnings_icons/%s deve carregar" % icon_name)
	for t in range(pm.MEMO_TABS.size()):
		pm.memo_tab = t
		pm.memo_scroll = 0
		pm.refresh()
		assert(pm.report_canvas.visible, "Memo tab %d deve manter report_canvas visivel" % t)
		if pm.report_canvas.get_max_scroll() > 0:
			pm._handle_vertical(1)
			assert(pm.memo_scroll == 1, "Tab %d deve permitir rolagem vertical W/S" % t)
			pm._handle_vertical(-1)
			assert(pm.memo_scroll == 0, "Tab %d deve voltar rolagem com W" % t)

	pm.close()
	assert(not pm.is_open, "PauseMenu deve fechar")
	print("VERIFY_PAUSE_MENU_ROM_OK")
	quit(0)
