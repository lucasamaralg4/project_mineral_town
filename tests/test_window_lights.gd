extends SceneTree

# ==============================================================================
# Automated Test & Visual Validator for Building Window Lights (Day vs Night)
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
	log_file = FileAccess.open("res://test_window_lights_log.txt", FileAccess.WRITE)
	log_msg("=== TESTE DO SISTEMA DE ILUMINAÇÃO DE JANELAS (HM FoMT GODOT) ===")
	call_deferred("_run_validation")

func _run_validation():
	var farm_scene = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(farm_scene)
	current_scene = farm_scene
	
	for i in range(15):
		await process_frame
	
	day_night_mgr = root.get_node_or_null("DayNightManager")
	game_mgr = root.get_node_or_null("GameManager")
	
	assert(day_night_mgr != null, "ERRO: DayNightManager não encontrado!")
	
	var player = farm_scene.get_node("YSortEntities/Player")
	var cam = player.get_node("Camera2D")
	cam.position_smoothing_enabled = false
	
	# -------------------------------------------------------------
	# 1. Testar intensidades calculadas pelo DayNightManager
	# -------------------------------------------------------------
	log_msg("\n[1] Validando curva matemática de intensidade das janelas...")
	day_night_mgr.set_time(12, 0)
	var int_12h = day_night_mgr.get_window_light_intensity()
	log_msg("    Intensidade às 12:00: %.2f (esperado: 0.00)" % int_12h)
	assert(is_zero_approx(int_12h), "ERRO: Intensidade às 12:00 deve ser 0.0!")
	
	day_night_mgr.set_time(18, 15)
	var int_18h15 = day_night_mgr.get_window_light_intensity()
	log_msg("    Intensidade às 18:15: %.2f (esperado: 0.50)" % int_18h15)
	assert(absf(int_18h15 - 0.5) < 0.05, "ERRO: Intensidade às 18:15 deve ser ~0.50!")
	
	day_night_mgr.set_time(20, 30)
	var int_20h30 = day_night_mgr.get_window_light_intensity()
	log_msg("    Intensidade às 20:30: %.2f (esperado: 1.00)" % int_20h30)
	assert(is_equal_approx(int_20h30, 1.0), "ERRO: Intensidade às 20:30 deve ser 1.00!")
	
	# -------------------------------------------------------------
	# 2. Capturar FarmHouse de Dia (12:00) vs Noite (20:30)
	# -------------------------------------------------------------
	log_msg("\n[2] Testando iluminação da janela da FarmHouse...")
	# Centralizar câmera na FarmHouse: global (240, 90)
	player.global_position = Vector2(240, 95)
	cam.reset_smoothing()
	
	# Dia (12:00)
	day_night_mgr.set_time(12, 0)
	for i in range(10):
		await process_frame
	_capture_screenshot("res://screenshot_farmhouse_day.png")
	log_msg("    Salvo screenshot_farmhouse_day.png")
	
	# Entardecer (18:30)
	day_night_mgr.set_time(18, 30)
	for i in range(10):
		await process_frame
	_capture_screenshot("res://screenshot_farmhouse_sunset.png")
	log_msg("    Salvo screenshot_farmhouse_sunset.png")
	
	# Noite (20:30)
	day_night_mgr.set_time(20, 30)
	for i in range(10):
		await process_frame
	_capture_screenshot("res://screenshot_farmhouse_night.png")
	log_msg("    Salvo screenshot_farmhouse_night.png")
	
	# -------------------------------------------------------------
	# 3. Capturar Barn de Dia (12:00) vs Noite (20:30)
	# -------------------------------------------------------------
	log_msg("\n[3] Testando iluminação da janela do Barn...")
	# Centralizar câmera no Barn: global (512, 85)
	player.global_position = Vector2(512, 85)
	cam.reset_smoothing()
	
	# Dia (12:00)
	day_night_mgr.set_time(12, 0)
	for i in range(10):
		await process_frame
	_capture_screenshot("res://screenshot_barn_day.png")
	log_msg("    Salvo screenshot_barn_day.png")
	
	# Noite (20:30)
	day_night_mgr.set_time(20, 30)
	for i in range(10):
		await process_frame
	_capture_screenshot("res://screenshot_barn_night.png")
	log_msg("    Salvo screenshot_barn_night.png")
	
	log_msg("\n=======================================================")
	log_msg(">>> TESTE DE JANELAS ILUMINADAS CONCLUÍDO COM SUCESSO! <<<")
	log_msg("=======================================================")
	quit(0)

func _capture_screenshot(file_path: String):
	var vp = root.get_viewport()
	if vp and vp.get_texture():
		var img = vp.get_texture().get_image()
		if img:
			img.save_png(file_path)
