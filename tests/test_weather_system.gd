extends SceneTree

# Comprehensive Automated Test & Verification for FoMT Weather System
# Tests: Dynamic Weather, Farm Soil Rain Auto-Watering, Rain & Storm Particles, Ambient Audio, and House TV Forecast

func _init():
	call_deferred("_run_verification")

func _run_verification():
	print("=================================================================")
	print("=== INICIANDO TESTE DO SISTEMA DE CLIMA, CHUVA E TV HM FoMT ===")
	print("=================================================================")
	
	var gm = root.get_node("/root/GameManager")
	var am = root.get_node("/root/AudioManager")
	var dnm = root.get_node("/root/DayNightManager")
	var hud = root.get_node("/root/HUD")
	var we = root.get_node("/root/WeatherEffects")
	
	# -------------------------------------------------------------------------
	# TEST 1: Weather Generation & Advance Day
	# -------------------------------------------------------------------------
	print("\n--- TESTE 1: Geração de Clima e Ciclo Diário ---")
	gm.season = 0 # Spring
	gm.day = 2
	gm.set_weather("Sunny")
	gm.set_tomorrow_weather("Rainy")
	
	assert(gm.weather == "Sunny", "Weather inicial deveria ser Sunny")
	assert(gm.tomorrow_weather == "Rainy", "Tomorrow weather deveria ser Rainy")
	print("PASS: Weather inicial Sunny, Previsão amanhã Rainy.")
	
	# -------------------------------------------------------------------------
	# TEST 2: Farm Field Soil Auto-Watering on Rainy Day
	# -------------------------------------------------------------------------
	print("\n--- TESTE 2: Automação Natural de Rega na Fazenda ---")
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	
	for i in range(10):
		await process_frame
	
	# Initially, dry tilled plots exist or let's create a few dry tilled plots
	var test_idx = 10 * farm_scene.GRID_COLS + 10
	farm_scene.grid_plots[test_idx]["state"] = farm_scene.PlotState.TILLED
	farm_scene.grid_plots[test_idx]["watered"] = false
	farm_scene.update_plot_visual(test_idx)
	
	assert(farm_scene.grid_plots[test_idx]["watered"] == false, "Plot de teste deve estar seco")
	print("Plot de teste preparado como TILLED e seco.")
	
	# Advance day: Day 2 -> Day 3, Weather becomes Rainy!
	gm.advance_day()
	for i in range(10):
		await process_frame
	
	assert(gm.weather == "Rainy", "Clima atual deveria ter virado Rainy pelo avanço do dia")
	assert(farm_scene.grid_plots[test_idx]["watered"] == true, "Plot TILLED deve ter sido regado automaticamente pela chuva!")
	assert(farm_scene.grid_plots[test_idx]["state"] == farm_scene.PlotState.WATERED, "Estado deve ser WATERED!")
	print("PASS: Automação natural funcionou! Todos os blocos arados amanheceram regados na chuva.")
	
	# Check Weather Effects and Ambient BGM on Rainy Farm Field
	assert(we.rain_particles.emitting == true, "Partículas de chuva devem estar emitindo no mapa externo")
	assert(am.current_bgm_key == "rain", "BGM deve ser rain ambience durante chuva")
	print("PASS: Partículas de chuva ativas e BGM 'rain' tocando!")
	
	# Capture Screenshot 1: Rainy Farm Field with Rain Streaks & Watered Soil
	for i in range(15):
		await process_frame
	var img_rain = root.get_viewport().get_texture().get_image()
	img_rain.save_png("res://screenshot_weather_rain_field.png")
	print("Saved screenshot_weather_rain_field.png!")
	
	# -------------------------------------------------------------------------
	# TEST 3: Typhoon Weather (Storm Particles & Lightning)
	# -------------------------------------------------------------------------
	print("\n--- TESTE 3: Clima de Tempestade (Typhoon) ---")
	gm.set_weather("Typhoon")
	for i in range(10):
		await process_frame
	
	assert(we.storm_particles.emitting == true, "Partículas de tempestade devem estar ativas")
	assert(am.current_bgm_key == "storm", "BGM deve ser storm ambience durante Typhoon")
	print("PASS: Tempestade ativa com storm particles e BGM 'storm'!")
	
	var img_storm = root.get_viewport().get_texture().get_image()
	img_storm.save_png("res://screenshot_weather_storm_field.png")
	print("Saved screenshot_weather_storm_field.png!")
	
	# Clean up farm scene
	farm_scene.queue_free()
	for i in range(5):
		await process_frame
	
	# -------------------------------------------------------------------------
	# TEST 4: Farm House Interior & TV Weather Forecast Channel
	# -------------------------------------------------------------------------
	print("\n--- TESTE 4: TV da Casa e Previsão do Tempo ---")
	var house_scene = load("res://scenes/farm_house.tscn").instantiate()
	root.add_child(house_scene)
	
	for i in range(10):
		await process_frame
	
	# When inside house, weather particles must be stopped
	assert(we.is_interior_map == true, "is_interior_map deve ser true dentro da casa")
	assert(we.rain_particles.emitting == false, "Chuva deve estar desativada dentro da casa")
	print("PASS: Efeitos externos pausados no interior da casa.")
	
	# Position Pete in front of TV facing UP
	var player = house_scene.get_node("Player")
	player.global_position = Vector2(136, 75)
	player.current_facing = player.Facing.UP
	
	var tv_dialog = house_scene.get_node("TVDialog")
	assert(tv_dialog != null, "TVDialog deve existir na FarmHouse")
	
	# Set tomorrow's forecast to Rainy in Spring
	gm.season = 0 # Spring
	gm.set_tomorrow_weather("Rainy")
	
	# Open TV
	tv_dialog.open_tv()
	for i in range(5):
		await process_frame
	
	assert(tv_dialog.visible == true, "TVDialog deve estar visível")
	assert(gm.time_frozen == true, "Tempo deve congelar ao assistir TV")
	print("PASS: TV aberta, menu de canais exibido e tempo congelado.")
	
	# Select Channel 1 (Weather forecast) via Up key
	tv_dialog.play_weather_channel()
	# Fast finish typewriter typing
	tv_dialog.message_label.text = tv_dialog.full_text
	tv_dialog.is_typing = false
	
	for i in range(10):
		await process_frame
	
	print("Texto da TV exibido:\n" + tv_dialog.message_label.text)
	assert("tomorrow's forecast" in tv_dialog.message_label.text.to_lower(), "Previsão deve conter cabeçalho")
	assert("raining" in tv_dialog.message_label.text.to_lower(), "Previsão para Spring Rainy deve anunciar chuva")
	print("PASS: Canal de Previsão do Tempo anunciou a chuva de amanhã fielmente!")
	
	# Capture Screenshot 2: Pete watching Weather Forecast on TV
	var img_tv = root.get_viewport().get_texture().get_image()
	img_tv.save_png("res://screenshot_tv_weather_forecast.png")
	print("Saved screenshot_tv_weather_forecast.png!")
	
	# Test Summer Typhoon forecast
	gm.season = 1 # Summer
	gm.set_tomorrow_weather("Typhoon")
	tv_dialog.play_weather_channel()
	tv_dialog.message_label.text = tv_dialog.full_text
	print("Texto TV Verão Tempestade:\n" + tv_dialog.message_label.text)
	assert("typhoon" in tv_dialog.message_label.text.to_lower(), "Previsão de tufão no verão")
	print("PASS: Previsão de Tufão no verão validada!")
	
	# Close TV
	tv_dialog.close_tv()
	assert(tv_dialog.visible == false, "TVDialog deve fechar")
	assert(gm.time_frozen == false, "Tempo deve descongelar ao desligar TV")
	print("PASS: TV desliga e restaura o fluxo do jogo perfeitamente.")
	
	print("\n=================================================================")
	print("=== TODOS OS TESTES DO SISTEMA DE CLIMA PASSARAM COM SUCESSO! ===")
	print("=================================================================")
	quit()
