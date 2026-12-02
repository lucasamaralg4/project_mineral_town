extends SceneTree

func check(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		quit(1)

func _init():
	await process_frame
	await process_frame

	var gm = root.get_node("GameManager")
	var dnm = root.get_node("DayNightManager")
	var am = root.get_node("AudioManager")
	check(gm != null and dnm != null and am != null, "Autoloads missing")

	# 1. Daytime Sunny across seasons on Farm (0) and Mother's Hill (14)
	gm.weather = "Sunny"
	gm.hour = 10
	gm.minute = 0
	var expected_seasons = {
		gm.Season.SPRING: "spring",
		gm.Season.SUMMER: "summer",
		gm.Season.FALL: "autumn",
		gm.Season.WINTER: "winter",
	}
	for s in expected_seasons.keys():
		gm.season = s
		check(dnm.get_rom_bgm_key(0) == expected_seasons[s], "Farm season %d failed" % s)
		check(dnm.get_rom_bgm_key(14) == expected_seasons[s], "Mother's Hill season %d failed" % s)
		check(dnm.get_rom_bgm_key(41) == expected_seasons[s], "Farm House season %d failed" % s)

	# 2. Beach group plays "beach" day and night
	gm.season = gm.Season.WINTER
	for b_map in [8, 9, 27, 28, 54]:
		gm.hour = 12
		check(dnm.get_rom_bgm_key(b_map) == "beach", "Beach map %d day failed" % b_map)
		gm.hour = 22
		check(dnm.get_rom_bgm_key(b_map) == "beach", "Beach map %d night failed" % b_map)

	# 3. Mineral Town & Town interiors play "mineral_town" by day and "night" at 20:00..05:59
	gm.season = gm.Season.SPRING
	for t_map in [2, 4, 6, 10, 25, 31, 48, 52, 55]:
		gm.hour = 12
		check(dnm.get_rom_bgm_key(t_map) == "mineral_town", "Town map %d day failed" % t_map)
		gm.hour = 20
		check(dnm.get_rom_bgm_key(t_map) == "night", "Town map %d 20:00 failed" % t_map)
		gm.hour = 3
		check(dnm.get_rom_bgm_key(t_map) == "night", "Town map %d 03:00 failed" % t_map)

	# 4. Weather overrides
	gm.hour = 12
	gm.weather = "Rainy"
	check(dnm.get_rom_bgm_key(2) == "rain", "Rainy override failed")
	gm.weather = "Typhoon"
	check(dnm.get_rom_bgm_key(14) == "storm", "Typhoon override failed")

	# 5. Live map_changed switches AudioManager.current_bgm_key
	gm.weather = "Sunny"
	gm.season = gm.Season.SUMMER
	gm.current_map_id = 4
	gm.map_changed.emit("Town North")
	check(am.current_bgm_key == "mineral_town", "Expected mineral_town, got %s" % am.current_bgm_key)
	gm.current_map_id = 8
	gm.map_changed.emit("Beach")
	check(am.current_bgm_key == "beach", "Expected beach, got %s" % am.current_bgm_key)
	gm.current_map_id = 14
	gm.map_changed.emit("Mothers Hill Middle")
	check(am.current_bgm_key == "summer", "Expected summer, got %s" % am.current_bgm_key)

	await create_timer(1.2).timeout
	print("BGM_PLAY_STATE: playing=%s pos=%.3f vol=%.1f loop_begin=%d loop_end=%d" % [
		str(am.bgm_player.playing),
		am.bgm_player.get_playback_position(),
		am.bgm_player.volume_db,
		am.bgm_player.stream.loop_begin if am.bgm_player.stream is AudioStreamWAV else -99,
		am.bgm_player.stream.loop_end if am.bgm_player.stream is AudioStreamWAV else -99
	])
	check(am.bgm_player.playing, "BGM player must actually be playing!")
	check(am.bgm_player.get_playback_position() > 0.1, "BGM playback position must advance!")

	print("VERIFY_BGM_OK: all ROM map/season/weather/night BGM rules passed!")
	quit(0)
