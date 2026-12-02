extends Node

func _ready():
	print("--- TESTE DIRETO COM AUDIOSTREAMPLAYER ---")
	var p = AudioStreamPlayer.new()
	add_child(p)
	
	var stream = load("res://assets/audio/bgm/bgm_01_spring_farm.wav")
	print("Stream: ", stream)
	p.stream = stream
	print("Bus: ", p.bus)
	print("Bus volume: ", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")))
	print("AudioServer device: ", AudioServer.get_output_device_list())
	
	p.play()
	print("p.playing logo apos play(): ", p.playing)
	
	await get_tree().create_timer(0.1).timeout
	print("p.playing apos 0.1s: ", p.playing)
	print("p.get_playback_position(): ", p.get_playback_position())
	
	get_tree().quit(0)
