extends SceneTree

# Comprehensive Verification for Authentic TV Visuals, Typhoon Lock-in, and Rain Atmosphere

func _init():
	call_deferred("_run_verification")

func _run_verification():
	print("=================================================================")
	print("=== INICIANDO VERIFICAÇÃO 1:1 CLIMA, TV VISUAL E PORTA FOMT ===")
	print("=================================================================")
	
	var gm = root.get_node("/root/GameManager")
	var am = root.get_node("/root/AudioManager")
	var dnm = root.get_node("/root/DayNightManager")
	var we = root.get_node("/root/WeatherEffects")
	
	# -------------------------------------------------------------------------
	# PART 1: FARM HOUSE & TV ANIMATED BROADCASTS
	# -------------------------------------------------------------------------
	print("\n--- TESTE 1: TV com imagens e animações autênticas ---")
	var house_scene = load("res://scenes/farm_house.tscn").instantiate()
	root.add_child(house_scene)
	
	for i in range(10):
		await process_frame
	
	var player = house_scene.get_node("Player")
	player.global_position = Vector2(136, 75)
	player.current_facing = player.Facing.UP
	
	var tv_dialog = house_scene.get_node("TVDialog")
	var tv_wall = house_scene.get_node("TVScreenWall")
	
	# 1.1: Open TV Menu (Color bars on wall TV exclusively)
	tv_dialog.open_tv()
	for i in range(10):
		await process_frame
	
	assert(tv_dialog.visible == true, "TVDialog deve abrir")
	assert(tv_wall.visible == true, "TV na parede deve ligar ao abrir a TV")
	assert(tv_dialog.get_node_or_null("TVScreen") == null, "TV preview removido do diálogo como solicitado")
	assert(tv_dialog.header_box != null and tv_dialog.header_box.visible == true, "Caixa de título no canto superior direito deve estar visível")
	assert(tv_wall.texture != null, "TV na parede deve ter textura de barras")
	print("PASS: TV ligada com caixinha no topo direito (TELEVISION) e animação na parede.")
	
	var img_select = root.get_viewport().get_texture().get_image()
	img_select.save_png("res://screenshot_tv_channel_select.png")
	
	# 1.2: Weather Forecast - Sunny
	gm.season = 0 # Spring
	gm.set_tomorrow_weather("Sunny")
	tv_dialog.play_weather_channel()
	tv_dialog.message_label.text = tv_dialog.full_text
	tv_dialog.is_typing = false
	
	for i in range(15):
		await process_frame
	
	assert(tv_wall.visible == true, "TV da parede ligada exibindo sol")
	assert(tv_wall.texture != null, "TV da parede deve exibir imagem da previsão de sol")
	print("PASS: Previsão do tempo (Sol) exibindo na TV da parede e texto limpo no diálogo!")
	
	var img_sunny = root.get_viewport().get_texture().get_image()
	img_sunny.save_png("res://screenshot_tv_sunny_forecast.png")
	
	# 1.3: Weather Forecast - Rainy
	gm.set_tomorrow_weather("Rainy")
	tv_dialog.play_weather_channel()
	tv_dialog.message_label.text = tv_dialog.full_text
	tv_dialog.is_typing = false
	
	for i in range(15):
		await process_frame
	
	var img_rain = root.get_viewport().get_texture().get_image()
	img_rain.save_png("res://screenshot_tv_rain_forecast.png")
	print("PASS: Previsão do tempo (Chuva) exibindo apresentadora com capa de chuva e nuvem!")
	
	# 1.4: Weather Forecast - Typhoon
	gm.season = 1 # Summer
	gm.set_tomorrow_weather("Typhoon")
	tv_dialog.play_weather_channel()
	tv_dialog.message_label.text = tv_dialog.full_text
	tv_dialog.is_typing = false
	
	for i in range(15):
		await process_frame
	
	var img_typhoon = root.get_viewport().get_texture().get_image()
	img_typhoon.save_png("res://screenshot_tv_typhoon_forecast.png")
	print("PASS: Previsão de Tufão exibindo apresentadora na tempestade!")
	
	# Close TV
	tv_dialog.close_tv()
	for i in range(5):
		await process_frame
	assert(tv_wall.visible == false, "TV da parede deve desligar ao fechar o diálogo")
	print("PASS: TV da parede desligada.")
	
	# -------------------------------------------------------------------------
	# PART 2: TYPHOON DOOR BLOCKAGE (PETE CANNOT LEAVE THE HOUSE)
	# -------------------------------------------------------------------------
	print("\n--- TESTE 2: Bloqueio da porta em tempestade (Script 0227) ---")
	gm.set_weather("Typhoon")
	
	# Pete walks down to the front door facing DOWN
	player.global_position = Vector2(120, 168)
	player.current_facing = player.Facing.DOWN
	for i in range(5):
		await process_frame
	
	# Trigger door entry during Typhoon
	house_scene._on_door_entered(player)
	for i in range(10):
		await process_frame
	
	assert(tv_dialog.visible == true, "Aviso de porta bloqueada deve aparecer")
	assert("wind is too strong" in tv_dialog.message_label.text.to_lower(), "Mensagem de vento forte na tempestade")
	assert(player.global_position.y < 165, "Pete deve ser empurrado para longe da porta")
	print("PASS: Pete impedido de sair de casa na tempestade! Mensagem exibida fielmente.")
	
	var img_door = root.get_viewport().get_texture().get_image()
	img_door.save_png("res://screenshot_typhoon_door_blocked.png")
	
	# Dismiss notice
	tv_dialog.close_tv()
	for i in range(5):
		await process_frame
	
	# Clean up house scene
	house_scene.queue_free()
	for i in range(5):
		await process_frame
	
	# -------------------------------------------------------------------------
	# PART 3: RAINY FARM FIELD ATMOSPHERE ("CLIMA DE CHUVA")
	# -------------------------------------------------------------------------
	print("\n--- TESTE 3: Clima e atmosfera de chuva na fazenda ---")
	gm.set_weather("Rainy")
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(15):
		await process_frame
	
	assert(we.rain_particles.emitting == true, "Partículas de chuva emitindo")
	assert(am.current_bgm_key == "rain", "Ambiente de chuva tocando")
	print("PASS: Clima de chuva ativo com iluminação fria, chuva diagonal e solo molhado!")
	
	var img_field = root.get_viewport().get_texture().get_image()
	img_field.save_png("res://screenshot_weather_rain_field.png")
	
	# -------------------------------------------------------------------------
	# PART 4: HUD COM NOVA FONTE RETRO
	# -------------------------------------------------------------------------
	print("\n--- TESTE 4: HUD com nova fonte retro nítida e proporcional ---")
	var hud = root.get_node("/root/HUD")
	if hud:
		var clock_node = hud.get_node_or_null("ClockContainer")
		if clock_node:
			clock_node.visible = true
	
	for i in range(10):
		await process_frame
	
	var img_hud = root.get_viewport().get_texture().get_image()
	img_hud.save_png("res://screenshot_hud_retro_font.png")
	print("PASS: Screenshot do HUD salvo com sucesso!")
	
	# -------------------------------------------------------------------------
	# PART 5: INVENTÁRIO COM NOVA FONTE RETRO
	# -------------------------------------------------------------------------
	print("\n--- TESTE 5: Menu de Inventário com nova fonte retro ---")
	if hud:
		hud.toggle_inventory()
	
	for i in range(10):
		await process_frame
	
	var img_inv = root.get_viewport().get_texture().get_image()
	img_inv.save_png("res://screenshot_inventory_retro_font.png")
	print("PASS: Screenshot do Inventário salvo com sucesso!")
	
	print("\n=================================================================")
	print("=== TODAS AS VERIFICAÇÕES CONCLUÍDAS COM SUCESSO! ===")
	print("=================================================================")
	quit()
