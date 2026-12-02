class_name ShippingBin
extends Node2D

## Authentic GBA FoMT Shipping Bin (Caixa de Envio)
## Reverse-engineered from ROM baserom.gba:
## - func_08037EB4: stores item into bin buffer, triggers timer & sound 0x6E
## - func_08037F74: sets hop timer to 10 frames (0x0A)
## - func_08037F60: decrements timer every frame
## - func_08037F7C: draws bin with subs r2, #2 (Y - 2 px) while timer > 0

@onready var sprite: Sprite2D = $Sprite
@onready var interaction_area: Area2D = $InteractionArea

const HOP_FRAMES: int = 10
var hop_timer: int = 0

func _ready() -> void:
	if interaction_area:
		interaction_area.body_entered.connect(_on_interaction_area_entered)

func _physics_process(_delta: float) -> void:
	if hop_timer > 0:
		hop_timer -= 1
		# Authentic GBA FoMT recoil displacement (-2 pixels on Y)
		sprite.position.y = -2.0
	else:
		sprite.position.y = 0.0

func play_ship_reaction() -> void:
	hop_timer = HOP_FRAMES
	sprite.position.y = -2.0
	AudioManager.play_sfx("shipping_bin")

func _on_interaction_area_entered(body: Node2D) -> void:
	# Authentic GBA FoMT: shipping requires pressing Action button facing the bin,
	# walking into the bin proximity does not auto-consume held items.
	pass
