extends SceneTree

func _init():
	var f = FileAccess.open("res://validator.log", FileAccess.WRITE)
	f.store_line("[Validator] Started at " + str(Time.get_datetime_string_from_system()))
	f.close()
	quit()
