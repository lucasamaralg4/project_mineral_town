extends SceneTree

# ==============================================================================
# Automated Test & Visual Validator for Day/Night System (FoMT 1:1 Port)
# ==============================================================================

var log_file: FileAccess
var day_night_mgr: Node
var game_mgr: Node

func log_msg(msg: String):
	print(msg)
	if log_file:
		log_file.store_line(msg)
		log_file.flush()

func _init():
	log_file = FileAccess.open("res://test_day_night_log.txt", FileAccess.WRITE)
	log_msg("=== INICIANDO TESTE DO SISTEMA DE DIA E NOITE (FoMT GODOT) ===")
	call_deferred("_run_validation")

func _run_validation():
	# 1. Carregar cena do campo da fazenda
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	current_scene = farm_scene
	
	for i in range(15):
		await process_frame
	
	day_night_mgr = root.get_node_or_null("DayNightManager")
	game_mgr = root.get_node_or_null("GameManager")
	
	log_msg("\n[1] Verificando nós do DayNightManager...")
	assert(day_night_mgr != null, "ERRO: DayNightManager autoload não encontrado em /root!")
	assert(day_night_mgr.active_modulate != null, "ERRO: CanvasModulate ativo não configurado!")
	log_msg("    DayNightManager ativo e conectado com sucesso.")
	
	# 2. Testar Alvorecer / Manhã (06:00 AM)
	log_msg("\n[2] Testando Manhã (06:00 AM)...")
	day_night_mgr.set_time(6, 0)
	for i in range(10):
		await process_frame
	
	var col_06h = day_night_mgr.current_color
	log_msg("    Cor 06:00: %s | Período: %s" % [str(col_06h), day_night_mgr.PERIOD_NAMES[day_night_mgr.current_period]])
	assert(day_night_mgr.current_period == day_night_mgr.TimePeriod.SUNRISE or day_night_mgr.current_period == day_night_mgr.TimePeriod.MORNING, "ERRO: Período deveria ser Sunrise/Morning!")
	
	_capture_screenshot("res://screenshot_daynight_morning_06h.png")
	log_msg("    Salvo screenshot_daynight_morning_06h.png")
	
	# 3. Testar Meio-Dia / Sol Pleno (12:00 PM)
	log_msg("\n[3] Testando Meio-Dia (12:00 PM)...")
	day_night_mgr.set_time(12, 0)
	for i in range(10):
		await process_frame
	
	var col_12h = day_night_mgr.current_color
	log_msg("    Cor 12:00: %s | Período: %s" % [str(col_12h), day_night_mgr.PERIOD_NAMES[day_night_mgr.current_period]])
	assert(day_night_mgr.current_period == day_night_mgr.TimePeriod.DAY, "ERRO: Período deveria ser DAY!")
	assert(col_12h.is_equal_approx(Color(1.0, 1.0, 1.0, 1.0)), "ERRO: Cor do meio-dia deve ser Color(1, 1, 1)!")
	assert(is_zero_approx(day_night_mgr.get_window_light_intensity()), "ERRO: Luzes de janelas devem estar apagadas às 12:00!")
	
	_capture_screenshot("res://screenshot_daynight_midday_12h.png")
	log_msg("    Salvo screenshot_daynight_midday_12h.png")
	
	# 4. Testar Pôr do Sol / Entardecer Alaranjado (18:30 PM)
	log_msg("\n[4] Testando Pôr do Sol (18:30 PM)...")
	day_night_mgr.set_time(18, 30)
	for i in range(10):
		await process_frame
	
	var col_18h = day_night_mgr.current_color
	log_msg("    Cor 18:30: %s | Período: %s" % [str(col_18h), day_night_mgr.PERIOD_NAMES[day_night_mgr.current_period]])
	assert(day_night_mgr.current_period == day_night_mgr.TimePeriod.SUNSET, "ERRO: Período deveria ser SUNSET!")
	assert(col_18h.r > col_18h.b, "ERRO: Pôr do sol deve ter tons avermelhados/dourados (R > B)!")
	
	_capture_screenshot("res://screenshot_daynight_sunset_18h30.png")
	log_msg("    Salvo screenshot_daynight_sunset_18h30.png")
	
	# 5. Testar Noite Autêntica GBA 0x6A32 (20:30 PM)
	log_msg("\n[5] Testando Noite Autêntica GBA FoMT 0x6A32 (20:30 PM)...")
	day_night_mgr.set_time(20, 30)
	for i in range(10):
		await process_frame
	
	var col_20h = day_night_mgr.current_color
	log_msg("    Cor 20:30: %s | Período: %s" % [str(col_20h), day_night_mgr.PERIOD_NAMES[day_night_mgr.current_period]])
	assert(day_night_mgr.current_period == day_night_mgr.TimePeriod.NIGHT, "ERRO: Período deveria ser NIGHT!")
	assert(col_20h.b > col_20h.r, "ERRO: Tom noturno 0x6A32 deve ter azul superior ao vermelho (B > R)!")
	assert(day_night_mgr.is_night_time() == true, "ERRO: is_night_time() deve ser true!")
	assert(is_equal_approx(day_night_mgr.get_window_light_intensity(), 1.0), "ERRO: Luzes de janelas devem estar 100% acesas às 20:30!")
	
	_capture_screenshot("res://screenshot_daynight_night_20h30.png")
	log_msg("    Salvo screenshot_daynight_night_20h30.png")
	
	# 6. Testar Madrugada Profunda (00:00 Midnight)
	log_msg("\n[6] Testando Madrugada Profunda (00:00 Midnight)...")
	day_night_mgr.set_time(0, 0)
	for i in range(10):
		await process_frame
	
	var col_00h = day_night_mgr.current_color
	log_msg("    Cor 00:00: %s | Período: %s" % [str(col_00h), day_night_mgr.PERIOD_NAMES[day_night_mgr.current_period]])
	assert(day_night_mgr.current_period == day_night_mgr.TimePeriod.NIGHT_DEEP, "ERRO: Período deveria ser NIGHT_DEEP!")
	
	_capture_screenshot("res://screenshot_daynight_midnight_00h.png")
	log_msg("    Salvo screenshot_daynight_midnight_00h.png")
	
	# 7. Testar Entrada em Interior (Farm House às 22:00)
	# Na ROM, is_interior == 1 desativa a modulação noturna!
	log_msg("\n[7] Testando Interior (Farm House às 22:00 - is_interior = true)...")
	farm_scene.queue_free()
	
	var house_scene = load("res://scenes/farm_house.tscn").instantiate()
	root.add_child(house_scene)
	for i in range(10):
		await process_frame
	
	day_night_mgr.set_time(22, 0)
	game_mgr.map_changed.emit("Farm House")
	for i in range(10):
		await process_frame
	
	log_msg("    is_interior: %s | Cor interior: %s" % [str(day_night_mgr.is_interior), str(day_night_mgr.current_color)])
	assert(day_night_mgr.is_interior == true, "ERRO: Farm House deve ser interior!")
	assert(day_night_mgr.current_color == day_night_mgr.COLOR_INTERIOR, "ERRO: Interior deve manter Color(1, 1, 1) mesmo à noite!")
	
	_capture_screenshot("res://screenshot_daynight_house_interior.png")
	log_msg("    Salvo screenshot_daynight_house_interior.png")
	
	log_msg("\n=======================================================")
	log_msg(">>> TESTE DE DIA E NOITE CONCLUÍDO COM 100% DE SUCESSO! <<<")
	log_msg("=======================================================")
	
	quit(0)

func _capture_screenshot(file_path: String):
	var vp = root.get_viewport()
	if vp and vp.get_texture():
		var img = vp.get_texture().get_image()
		if img:
			img.save_png(file_path)
