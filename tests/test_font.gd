extends SceneTree

func _init():
	var lbl = Label.new()
	var default_font = lbl.get_theme_font("font")
	print("Default font on Label: ", default_font)
	quit()
