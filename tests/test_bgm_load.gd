extends Node

func _ready():
	AudioManager.bgm_player.finished.connect(func(): print(">>> BGM_PLAYER FINISHED SIGNAL EMITTED!"))
	
	print("Chamando play_bgm('spring')...")
	AudioManager.play_bgm("spring", true, 0.0) # no fade
	
	for i in range(20):
		await get_tree().process_frame
		print("Frame %d: playing=%s, pos=%.2f, vol=%.1f, key=%s" % [
			i,
			AudioManager.bgm_player.playing,
			AudioManager.bgm_player.get_playback_position(),
			AudioManager.bgm_player.volume_db,
			AudioManager.current_bgm_key
		])
	
	get_tree().quit(0)
