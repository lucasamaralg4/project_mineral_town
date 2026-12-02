extends Node

func _ready():
	AudioManager.play_bgm("spring", true, 0.0)
	var t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500: # 1.5 seconds
		await get_tree().process_frame
		print("Time %.2fs: playing=%s, pos=%.2f" % [
			(Time.get_ticks_msec() - t0) / 1000.0,
			AudioManager.bgm_player.playing,
			AudioManager.bgm_player.get_playback_position()
		])
	get_tree().quit(0)
