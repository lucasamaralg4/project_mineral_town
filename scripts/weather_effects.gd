extends CanvasLayer

# Weather Effects - Harvest Moon: Friends of Mineral Town (1:1 Native Architecture)
# Manages authentic rain streaks, typhoon storm particles, thunder lightning, and snow.

@onready var rain_particles: CPUParticles2D = $RainParticles
@onready var storm_particles: CPUParticles2D = $StormParticles
@onready var snow_particles: CPUParticles2D = $SnowParticles
@onready var blizzard_particles: CPUParticles2D = $BlizzardParticles
@onready var lightning_flash: ColorRect = $LightningFlash

var lightning_timer: float = 0.0
var is_active: bool = false
var current_weather: String = "Sunny"
var is_interior_map: bool = false

func _ready():
	GameManager.weather_changed.connect(_on_weather_changed)
	GameManager.map_changed.connect(_on_map_changed)
	
	# Determine initial map and weather
	current_weather = GameManager.weather
	lightning_flash.color = Color(1, 1, 1, 0)
	lightning_timer = randf_range(4.0, 10.0)
	
	update_weather_state()

func _on_map_changed(map_name: String):
	var m = map_name.to_lower()
	is_interior_map = (m in ["farm house", "barn", "chicken coop", "coop", "supermarket", "clinic", "church", "inn", "mine"]) \
		or GameManager.current_map_is_interior
	update_weather_state()

func _on_weather_changed(new_weather: String):
	current_weather = new_weather
	update_weather_state()

func update_weather_state():
	# Interior maps never render outdoor rain or storm particles
	if is_interior_map:
		_stop_all()
		return
	
	match current_weather.to_lower():
		"rainy", "rain":
			_stop_all()
			rain_particles.emitting = true
			rain_particles.visible = true
			is_active = true
		"typhoon", "storm", "stormy":
			_stop_all()
			storm_particles.emitting = true
			storm_particles.visible = true
			is_active = true
			lightning_timer = randf_range(3.0, 7.0)
		"snowy", "snow":
			_stop_all()
			snow_particles.emitting = true
			snow_particles.visible = true
			is_active = true
		"blizzard":
			_stop_all()
			blizzard_particles.emitting = true
			blizzard_particles.visible = true
			is_active = true
		_:
			_stop_all()

func _stop_all():
	is_active = false
	if rain_particles:
		rain_particles.emitting = false
		rain_particles.visible = false
	if storm_particles:
		storm_particles.emitting = false
		storm_particles.visible = false
	if snow_particles:
		snow_particles.emitting = false
		snow_particles.visible = false
	if blizzard_particles:
		blizzard_particles.emitting = false
		blizzard_particles.visible = false
	if lightning_flash:
		lightning_flash.color = Color(1, 1, 1, 0)

func _process(delta: float):
	if is_interior_map:
		return
	
	# Typhoon random thunder and lightning flashes
	if current_weather.to_lower() in ["typhoon", "storm", "stormy"]:
		lightning_timer -= delta
		if lightning_timer <= 0.0:
			trigger_lightning()
			lightning_timer = randf_range(6.0, 14.0)

func trigger_lightning():
	if is_interior_map or not lightning_flash:
		return
	
	AudioManager.play_sfx("thunder")
	
	# Authentic double flash animation
	var tween = create_tween()
	tween.tween_property(lightning_flash, "color:a", 0.65, 0.04)
	tween.tween_property(lightning_flash, "color:a", 0.0, 0.04)
	tween.tween_property(lightning_flash, "color:a", 0.45, 0.03)
	tween.tween_property(lightning_flash, "color:a", 0.0, 0.08)
