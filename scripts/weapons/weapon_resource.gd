class_name WeaponResource
extends Resource
## One weapon definition. Every field is data only: the runtime reads it,
## nothing here loads models or touches the scene tree.

@export var id: int = 0
@export var display_name: String = ""
## "SMG" | "AR" | "SNIPER" | "PISTOL"
@export var category: String = "SMG"
## File name (without extension) inside res://assets/models/weapons/
@export var model_file: String = ""
@export var damage: float = 25.0
@export var rpm: float = 600.0
@export var mag_size: int = 30
@export var recoil_v: float = 1.0
@export var recoil_h: float = 0.5
@export var stability: float = 80.0
@export var range_stat: float = 40.0
## "AUTO" | "SEMI" | "BURST" | "BOLT"
@export var fire_mode: String = "AUTO"
## "2X" | "4X" | "8X"
@export var scope_type: String = "2X"
## "AR_SMG" | "TOP_MAG" | "PISTOL" | "SNIPER_BOLT"
@export var reload_style: String = "AR_SMG"
@export var built_in_suppressor: bool = false

## Seconds between two shots.
func shot_interval() -> float:
	return 60.0 / maxf(rpm, 1.0)

## Handheld vibration length in ms, scaled by class as the spec asks.
func vibration_ms() -> int:
	match category:
		"SMG":
			return 25
		"AR":
			return 55
		"SNIPER":
			return 120
		_:
			return 40

## The scope magnification this weapon uses, as a float.
func scope_magnification() -> float:
	match scope_type:
		"8X":
			return 8.0
		"4X":
			return 4.0
		_:
			return 2.0
