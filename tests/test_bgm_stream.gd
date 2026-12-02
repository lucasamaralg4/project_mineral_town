extends Node

func _ready():
	var stream = load("res://assets/audio/bgm/bgm_01_spring_farm.wav") as AudioStreamWAV
	print("--- INSPECAO DO STREAM ---")
	print("loop_mode: ", stream.loop_mode)
	print("loop_begin: ", stream.loop_begin)
	print("loop_end: ", stream.loop_end)
	print("format: ", stream.format)
	print("mix_rate: ", stream.mix_rate)
	print("data length: ", stream.data.size())
	print("get_length(): ", stream.get_length())
	
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	print("Apos set loop_mode: ", stream.loop_mode)
	print("loop_end: ", stream.loop_end)
	
	get_tree().quit(0)
