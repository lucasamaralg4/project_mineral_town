extends Node

# Audio Manager for Harvest Moon: Friends of Mineral Town
# Authentically manages all 37 BGM tracks and 107 sound effects extracted from HMFoMT (GBA)

var sfx_players: Array[AudioStreamPlayer] = []
const MAX_SFX_CHANNELS = 16

var bgm_player: AudioStreamPlayer
var current_bgm_key: String = ""
var bgm_fade_tween: Tween
var _bgm_seq: int = 0

var sfx_cache: Dictionary = {}
var bgm_cache: Dictionary = {}

# Convenient alias map pointing to authentic extracted assets
const ALIAS_MAP: Dictionary = {
	# Player Actions
	"step": "sfx/player/step_1.wav",
	"step1": "sfx/player/step_1.wav",
	"step2": "sfx/player/step_2.wav",
	"step_1": "sfx/player/step_1.wav",
	"step_2": "sfx/player/step_2.wav",
	"step_indoor": "sfx/player/step_indoor.wav",
	"step_outdoor": "sfx/player/step_outdoor.wav",
	"step_snow": "sfx/player/step_snow.wav",
	"footstep": "sfx/player/step_1.wav",
	"jump": "sfx/player/jump.wav",
	"hop": "sfx/player/jump.wav",
	"fence_jump": "sfx/player/jump.wav",
	"sweat": "sfx/player/sweat_drop.wav",
	"sweat_drop": "sfx/player/sweat_drop.wav",
	"tired": "sfx/player/tired_pant.wav",
	"pant": "sfx/player/tired_pant.wav",
	"fatigue": "sfx/player/tired_pant.wav",
	"hot_spring": "sfx/player/hot_spring.wav",
	"bath": "sfx/player/hot_spring.wav",
	"eat": "sfx/player/eat_bite.wav",
	"eat_bite": "sfx/player/eat_bite.wav",
	"bite": "sfx/player/eat_bite.wav",
	"munch": "sfx/player/eat_bite.wav",
	"eat_swallow": "sfx/player/eat_swallow.wav",
	"swallow": "sfx/player/eat_swallow.wav",
	"chew": "sfx/player/eat_swallow.wav",
	"drink": "sfx/player/drink.wav",
	"potion": "sfx/player/drink.wav",
	"pickup": "sfx/player/item_pickup.wav",
	"item_pickup": "sfx/player/item_pickup.wav",
	"harvest": "sfx/player/item_pickup.wav",
	"drop": "sfx/player/item_drop.wav",
	"item_drop": "sfx/player/item_drop.wav",
	"throw": "sfx/player/item_throw.wav",
	"item_throw": "sfx/player/item_throw.wav",
	"trash": "sfx/player/item_throw.wav",
	"splash": "sfx/player/water_splash.wav",
	"water_splash": "sfx/player/water_splash.wav",
	"whistle": "sfx/player/whistle.wav",
	"whistle_dog": "sfx/player/whistle_dog.wav",
	"whistle_horse": "sfx/player/whistle_horse.wav",
	"faint": "sfx/player/faint.wav",
	"wake_up": "sfx/player/wake_up.wav",
	"wake_up_alt": "sfx/player/wake_up_alt.wav",

	# Farming Tools - Actions & Impacts
	"swing": "sfx/tools/tool_swing.wav",
	"tool_swing": "sfx/tools/tool_swing.wav",
	"sickle": "sfx/tools/sickle_cut.wav",
	"sickle_cut": "sfx/tools/sickle_cut.wav",
	"hammer": "sfx/tools/hammer_smash.wav",
	"hammer_smash": "sfx/tools/hammer_smash.wav",
	"smash": "sfx/tools/hammer_smash.wav",
	"water": "sfx/tools/water_pour.wav",
	"water_pour": "sfx/tools/water_pour.wav",
	"water_refill": "sfx/tools/water_refill.wav",
	"hoe": "sfx/tools/hoe_till.wav",
	"hoe_till": "sfx/tools/hoe_till.wav",
	"till": "sfx/tools/hoe_till.wav",
	"axe": "sfx/tools/axe_chop.wav",
	"axe_chop": "sfx/tools/axe_chop.wav",
	"chop": "sfx/tools/axe_chop.wav",
	"milker": "sfx/tools/milker.wav",
	"clippers": "sfx/tools/clippers.wav",
	"shear": "sfx/tools/clippers.wav",
	"brush": "sfx/tools/brush.wav",
	"seeds": "sfx/tools/seeds_sow.wav",
	"seeds_sow": "sfx/tools/seeds_sow.wav",
	"miracle_potion": "sfx/tools/miracle_potion.wav",
	"fish": "sfx/tools/fishing_cast.wav",
	"fishing": "sfx/tools/fishing_lv1.wav",
	"fishing_cast": "sfx/tools/fishing_cast.wav",
	"fishing_bite": "sfx/tools/fishing_bite.wav",
	"tool_charge": "sfx/tools/tool_charge.wav",
	"tool_equip": "sfx/tools/tool_equip.wav",

	# Farming Tools - Level 1 Charges (Iron)
	"sickle_lv1": "sfx/tools/sickle_lv1.wav",
	"hammer_lv1": "sfx/tools/hammer_lv1.wav",
	"water_can_lv1": "sfx/tools/water_can_lv1.wav",
	"hoe_lv1": "sfx/tools/hoe_lv1.wav",
	"axe_lv1": "sfx/tools/axe_lv1.wav",

	# Animals
	"chick": "sfx/animals/chick_chirp.wav",
	"chick_chirp": "sfx/animals/chick_chirp.wav",
	"chicken": "sfx/animals/chicken_cluck.wav",
	"cluck": "sfx/animals/chicken_cluck.wav",
	"rooster": "sfx/animals/rooster_crow.wav",
	"rooster_crow": "sfx/animals/rooster_crow.wav",
	"cow": "sfx/animals/cow_moo.wav",
	"cow_moo": "sfx/animals/cow_moo.wav",
	"cow_moo_unhappy": "sfx/animals/cow_moo_unhappy.wav",
	"sheep": "sfx/animals/sheep_baa.wav",
	"sheep_baa": "sfx/animals/sheep_baa.wav",
	"sheep_baa_unhappy": "sfx/animals/sheep_baa_unhappy.wav",
	"dog": "sfx/animals/dog_bark.wav",
	"dog_bark": "sfx/animals/dog_bark.wav",
	"dog_whine": "sfx/animals/dog_whine.wav",
	"dog_action": "sfx/animals/dog_action.wav",
	"puppy": "sfx/animals/puppy_bark.wav",
	"wild_dog": "sfx/animals/wild_dog_bark.wav",
	"wild_dog_bark": "sfx/animals/wild_dog_bark.wav",
	"horse": "sfx/animals/horse_neigh.wav",
	"horse_neigh": "sfx/animals/horse_neigh.wav",
	"horse_gallop": "sfx/animals/horse_gallop.wav",
	"gallop": "sfx/animals/horse_gallop.wav",
	"cat": "sfx/animals/cat_meow.wav",
	"cicada": "sfx/animals/cicada_chirp.wav",
	"bird": "sfx/animals/bird_chirp.wav",

	# World & Ambience
	"door": "sfx/world/door_open.wav",
	"door_open": "sfx/world/door_open.wav",
	"door_close": "sfx/world/door_close.wav",
	"door_knock": "sfx/world/door_knock.wav",
	"gate_open": "sfx/world/gate_open.wav",
	"earthquake": "sfx/world/earthquake.wav",
	"heavy_thud": "sfx/world/heavy_thud.wav",
	"thunder": "sfx/world/thunder.wav",
	"church_bell": "sfx/world/church_bell.wav",
	"bell": "sfx/world/bell_chime.wav",
	"bell_chime": "sfx/world/bell_chime.wav",
	"bell_ring_loop": "sfx/world/bell_ring_loop.wav",
	"fireworks_launch": "sfx/world/fireworks_launch.wav",
	"fireworks_explode": "sfx/world/fireworks_explode.wav",
	"crowd_cheer": "sfx/world/crowd_cheer.wav",
	"chest_open": "sfx/world/chest_open.wav",
	"secret_chime": "sfx/world/secret_chime.wav",
	"mine_fall": "sfx/world/mine_fall.wav",
	"goddess": "sfx/world/goddess_appear.wav",
	"blue_feather": "sfx/world/blue_feather.wav",
	"money": "sfx/world/money_earned.wav",
	"cash": "sfx/world/money_earned.wav",
	"shipping_bin": "sfx/world/shipping_bin.wav",
	"ka_ching": "sfx/world/shipping_bin.wav",
	"heart_beat": "sfx/world/heart_beat.wav",
	"clock_tick": "sfx/world/clock_tick.wav",
	"rain": "sfx/world/rain_loop.wav",
	"storm": "sfx/world/storm_loop.wav",

	# UI & Menus
	"cursor": "sfx/ui/cursor.wav",
	"menu_tap": "sfx/ui/menu_tap.wav",
	"select": "sfx/ui/select.wav",
	"confirm": "sfx/ui/select.wav",
	"ok": "sfx/ui/select.wav",
	"cancel": "sfx/ui/cancel.wav",
	"back": "sfx/ui/cancel.wav",
	"window_open": "sfx/ui/window_open.wav",
	"window_close": "sfx/ui/window_close.wav",
	"tab_switch": "sfx/ui/tab_switch.wav",
	"error": "sfx/ui/error_buzzer.wav",
	"buzzer": "sfx/ui/error_buzzer.wav",
	"text": "sfx/ui/dialogue_letter_male.wav",
	"text_male": "sfx/ui/dialogue_letter_male.wav",
	"text_female": "sfx/ui/dialogue_letter_female.wav",
	"page_advance": "sfx/ui/page_advance.wav",
	"surprise": "sfx/ui/dialogue_exclamation.wav",
	"exclamation": "sfx/ui/dialogue_exclamation.wav",

	# Fanfares
	"fish_catch": "sfx/fanfares/fish_catch.wav",
	"flute": "sfx/fanfares/flute_melody.wav",
	"harp": "sfx/fanfares/harp_fanfare.wav",
	"organ": "sfx/fanfares/organ_chord.wav",
	"trumpet": "sfx/fanfares/trumpet_fanfare.wav",
	"power_berry": "sfx/fanfares/power_berry.wav",
	"level_up": "sfx/fanfares/level_up.wav"
}

# BGM mapping table (37 tracks)
const BGM_MAP: Dictionary = {
	"spring": "bgm/bgm_01_spring_farm.wav",
	"summer": "bgm/bgm_02_summer_farm.wav",
	"autumn": "bgm/bgm_03_autumn_farm.wav",
	"fall": "bgm/bgm_03_autumn_farm.wav",
	"winter": "bgm/bgm_04_winter_farm.wav",
	"sadness": "bgm/bgm_05_sadness_funeral.wav",
	"wedding": "bgm/bgm_06_wedding.wav",
	"festival": "bgm/bgm_07_festivity.wav",
	"music_festival": "bgm/bgm_08_music_festival.wav",
	"animal_festival": "bgm/bgm_09_animal_festival.wav",
	"rain": "bgm/bgm_10_rain_ambience.wav",
	"storm": "bgm/bgm_11_storm_ambience.wav",
	"beach": "bgm/bgm_12_beach_ambience.wav",
	"town": "bgm/bgm_13_mineral_town.wav",
	"mineral_town": "bgm/bgm_13_mineral_town.wav",
	"night": "bgm/bgm_14_night_ambience.wav",
	"church": "bgm/bgm_15_church_organ.wav",
	"rival_event": "bgm/bgm_16_rival_event.wav",
	"love_event": "bgm/bgm_17_love_event.wav",
	"record_01": "bgm/bgm_18_record_01_spring_sfc.wav",
	"record_02": "bgm/bgm_19_record_02_town_spirit_sfc.wav",
	"record_03": "bgm/bgm_20_record_03_flower_bud_fall_n64.wav",
	"record_04": "bgm/bgm_21_record_04_64_memories_n64.wav",
	"record_05": "bgm/bgm_22_record_05_marine_jazz_btn.wav",
	"record_06": "bgm/bgm_23_record_06_butterfly_btn.wav",
	"record_07": "bgm/bgm_24_record_07_summer_memories_sth.wav",
	"record_08": "bgm/bgm_25_record_08_autumn_joy_sth.wav",
	"record_09": "bgm/bgm_26_record_09_quiet_winter_awl.wav",
	"record_10": "bgm/bgm_27_record_10_griffin_blue_awl.wav",
	"jingle_new_day": "bgm/bgm_28_jingle_new_day.wav",
	"jingle_item_found": "bgm/bgm_29_jingle_item_found.wav",
	"jingle_fanfare_short": "bgm/bgm_30_jingle_fanfare_short.wav",
	"jingle_event_clear": "bgm/bgm_31_jingle_event_clear.wav",
	"jingle_fanfare_grand": "bgm/bgm_32_jingle_fanfare_grand.wav",
	"horse_race": "bgm/bgm_33_minigame_horse_race.wav",
	"harvest_sprites": "bgm/bgm_34_harvest_sprites.wav",
	"title": "bgm/bgm_35_title_screen.wav",
	"title_screen": "bgm/bgm_35_title_screen.wav",
	"credits": "bgm/bgm_36_credits.wav",
	"childhood": "bgm/bgm_37_childhood_prologue.wav"
}

func _ready():
	# Create pool of AudioStreamPlayers for polyphonic sound effects
	for i in range(MAX_SFX_CHANNELS):
		var p = AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		sfx_players.append(p)
	
	bgm_player = AudioStreamPlayer.new()
	bgm_player.bus = &"Master"
	add_child(bgm_player)
	
	preload_common_sfx()

func preload_common_sfx():
	var common_keys = ["cursor", "select", "cancel", "eat", "drink", "pickup", "drop", "text", "door_open", "door_close", "jump"]
	for k in common_keys:
		get_or_load_stream(k)

# --- SFX Methods ---

func get_or_load_stream(sound_identifier: String) -> AudioStream:
	if sound_identifier in sfx_cache:
		return sfx_cache[sound_identifier]
		
	var path = ""
	if sound_identifier in ALIAS_MAP:
		path = "res://assets/audio/" + ALIAS_MAP[sound_identifier]
	elif sound_identifier.begins_with("res://"):
		path = sound_identifier
	elif sound_identifier.ends_with(".wav"):
		path = "res://assets/audio/" + sound_identifier
	else:
		# Check category subdirectories
		var search_dirs = ["player", "tools", "animals", "world", "ui", "fanfares", "by_id"]
		for dir in search_dirs:
			var test_path = "res://assets/audio/sfx/" + dir + "/" + sound_identifier + ".wav"
			if ResourceLoader.exists(test_path):
				path = test_path
				break

	if path != "" and ResourceLoader.exists(path):
		var stream = load(path) as AudioStream
		sfx_cache[sound_identifier] = stream
		return stream
		
	push_warning("[AudioManager] SFX file not found for: " + sound_identifier + " (path: " + path + ")")
	return null

func play_sfx(sound_name: String, pitch_scale: float = 1.0) -> AudioStreamPlayer:
	var stream = get_or_load_stream(sound_name)
	if stream == null:
		return null
		
	for p in sfx_players:
		if not p.playing:
			p.stream = stream
			p.pitch_scale = pitch_scale
			p.play()
			return p
			
	# Channel stealing
	var p0 = sfx_players[0]
	p0.stream = stream
	p0.pitch_scale = pitch_scale
	p0.play()
	return p0

func play_sfx_by_id(song_id: int, pitch_scale: float = 1.0) -> AudioStreamPlayer:
	var sound_name = "sfx_%03d" % song_id
	return play_sfx(sound_name, pitch_scale)

# Plays tool sound with exact GBA charge level formula:
# Tool types: 0=Sickle, 1=Hoe, 2=Axe, 3=Hammer, 4=WateringCan, 5=FishingRod
func play_tool(tool_type: int, charge_level: int = 1) -> AudioStreamPlayer:
	charge_level = clampi(charge_level, 1, 7)
	var tool_names = ["sickle", "hoe", "axe", "hammer", "water_can", "fishing"]
	if tool_type >= 0 and tool_type < tool_names.size():
		var sound_name = "%s_lv%d" % [tool_names[tool_type], charge_level]
		return play_sfx(sound_name)
	return null

# Gameplay convenience actions
func play_step(surface: String = ""):
	if surface == "wood" or surface == "stone" or surface == "outdoor":
		play_sfx("step_2")
	else:
		play_sfx("step_1")
func play_eat(): play_sfx("eat")
func play_swallow(): play_sfx("swallow")
func play_drink(): play_sfx("drink")
func play_pickup(): play_sfx("pickup")
func play_drop(): play_sfx("drop")
func play_jump(): play_sfx("jump")
func play_sweat(): play_sfx("sweat")
func play_faint(): play_sfx("faint")
func play_wake_up(): play_sfx("wake_up")
func play_hoe(charge: int = 1): play_tool(1, charge)
func play_sickle(charge: int = 1): play_tool(0, charge)
func play_axe(charge: int = 1): play_tool(2, charge)
func play_hammer(charge: int = 1): play_tool(3, charge)
func play_water(charge: int = 1): play_tool(4, charge)
func play_whistle(): play_sfx("whistle")
func play_cursor(): play_sfx("cursor")
func play_select(): play_sfx("select")
func play_cancel(): play_sfx("cancel")
func play_error(): play_sfx("error")
func play_text_blip(female: bool = false): play_sfx("text_female" if female else "text")

# --- BGM Methods ---

func get_or_load_bgm(bgm_identifier: String) -> AudioStream:
	if bgm_identifier in bgm_cache:
		return bgm_cache[bgm_identifier]
		
	var path = ""
	var key_lower = bgm_identifier.to_lower()
	if key_lower in BGM_MAP:
		path = "res://assets/audio/" + BGM_MAP[key_lower]
	elif bgm_identifier.begins_with("res://"):
		path = bgm_identifier
	elif bgm_identifier.ends_with(".wav"):
		path = "res://assets/audio/bgm/" + bgm_identifier
	else:
		var test_path = "res://assets/audio/bgm/" + bgm_identifier + ".wav"
		if ResourceLoader.exists(test_path):
			path = test_path

	if path != "" and ResourceLoader.exists(path):
		var stream = load(path) as AudioStream
		# Configure loop on AudioStreamWAV if supported
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			if stream.loop_end <= 0 and stream.mix_rate > 0:
				stream.loop_begin = 0
				stream.loop_end = int(round(stream.get_length() * float(stream.mix_rate)))
		bgm_cache[bgm_identifier] = stream
		return stream
		
	push_warning("[AudioManager] BGM file not found for: " + bgm_identifier + " (path: " + path + ")")
	return null

func play_bgm(bgm_key: String, loop: bool = true, fade_time: float = 0.5):
	if current_bgm_key == bgm_key and bgm_player.playing:
		return
		
	var stream = get_or_load_bgm(bgm_key)
	if stream == null:
		return
		
	if stream is AudioStreamWAV:
		if loop:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			if stream.loop_end <= 0 and stream.mix_rate > 0:
				stream.loop_begin = 0
				stream.loop_end = int(round(stream.get_length() * float(stream.mix_rate)))
		else:
			stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		
	_bgm_seq += 1
	var seq := _bgm_seq
	current_bgm_key = bgm_key
	
	if bgm_fade_tween:
		bgm_fade_tween.kill()
		bgm_fade_tween = null

	if fade_time > 0 and bgm_player.playing:
		bgm_fade_tween = create_tween()
		bgm_fade_tween.tween_property(bgm_player, "volume_db", -40.0, fade_time)
		await bgm_fade_tween.finished
		if seq != _bgm_seq:
			return
		
	bgm_player.stream = stream
	bgm_player.volume_db = 0.0
	bgm_player.play()

func stop_bgm(fade_time: float = 0.5):
	if not bgm_player.playing:
		return
	current_bgm_key = ""
	if fade_time > 0:
		if bgm_fade_tween:
			bgm_fade_tween.kill()
		bgm_fade_tween = create_tween()
		bgm_fade_tween.tween_property(bgm_player, "volume_db", -40.0, fade_time)
		await bgm_fade_tween.finished
		bgm_player.stop()
		bgm_player.volume_db = 0.0
	else:
		bgm_player.stop()

func pause_bgm():
	bgm_player.stream_paused = true

func resume_bgm():
	bgm_player.stream_paused = false

func set_bgm_volume(volume_db: float):
	bgm_player.volume_db = volume_db

func play_season_bgm(season_name: String):
	var s = season_name.to_lower()
	if s in ["spring", "summer", "autumn", "fall", "winter"]:
		play_bgm(s)
