extends Node
## The full weapon catalogue: 40 weapons across four classes, each with the
## exact stats, scope type and reload style the design document defines.
##
## Model files live in res://assets/models/weapons/ and are loaded one at a
## time by the rig and the armory, never all 40 at once.

const CATEGORY_SMG := "SMG"
const CATEGORY_AR := "AR"
const CATEGORY_SNIPER := "SNIPER"
const CATEGORY_PISTOL := "PISTOL"

const CATEGORY_ORDER: Array[String] = [CATEGORY_PISTOL, CATEGORY_SMG, CATEGORY_AR, CATEGORY_SNIPER]

const CATEGORY_LABEL := {
	"PISTOL": "PISTOLS",
	"SMG": "SMG",
	"AR": "ASSAULT RIFLES",
	"SNIPER": "SNIPERS",
}

const WEAPON_DIR := "res://assets/models/weapons/"

var weapons: Array[WeaponResource] = []

var _by_id: Dictionary = {}
var _by_category: Dictionary = {}


func _ready() -> void:
	_build_catalogue()


func _build_catalogue() -> void:
	weapons.clear()
	_by_id.clear()
	_by_category.clear()
	for category in CATEGORY_ORDER:
		_by_category[category] = [] as Array[WeaponResource]

	_add(1, "Kriss Vector", "SMG", "SubmachineGun_1", 24.0, 1200.0, 25, 0.80, 0.50, 85.0, 35.0, "AUTO", "2X", "AR_SMG", false)
	_add(2, "HK MP5", "SMG", "SubmachineGun_2", 27.0, 800.0, 30, 0.70, 0.40, 90.0, 45.0, "AUTO", "2X", "AR_SMG", false)
	_add(3, "FN P90", "SMG", "SubmachineGun_3", 23.0, 950.0, 50, 0.90, 0.60, 82.0, 40.0, "AUTO", "2X", "TOP_MAG", false)
	_add(4, "UMP45", "SMG", "SubmachineGun_4", 34.0, 650.0, 25, 1.10, 0.50, 80.0, 50.0, "AUTO", "2X", "AR_SMG", false)
	_add(5, "MP7A1", "SMG", "SubmachineGun_5", 24.0, 950.0, 30, 0.80, 0.40, 88.0, 42.0, "AUTO", "2X", "AR_SMG", false)
	_add(6, "PP-19 Bizon", "SMG", "Shotgun_ShortStock", 26.0, 750.0, 53, 0.90, 0.60, 83.0, 40.0, "AUTO", "2X", "AR_SMG", false)
	_add(7, "UZI Pro", "SMG", "Shotgun_SawedOff", 22.0, 1100.0, 32, 1.20, 0.90, 72.0, 30.0, "AUTO", "2X", "AR_SMG", false)
	_add(8, "SIG MPX", "SMG", "Shotgun_1", 26.0, 850.0, 30, 0.75, 0.40, 89.0, 46.0, "AUTO", "2X", "AR_SMG", false)
	_add(9, "Scorpion EVO 3", "SMG", "Shotgun_2", 23.0, 1150.0, 30, 1.10, 0.70, 76.0, 36.0, "AUTO", "2X", "AR_SMG", false)
	_add(10, "Thompson M1A1", "SMG", "Shotgun_3", 32.0, 700.0, 30, 1.30, 0.80, 74.0, 42.0, "AUTO", "2X", "AR_SMG", false)
	_add(11, "AK-47", "AR", "AssaultRifle_1", 42.0, 600.0, 30, 2.20, 1.10, 58.0, 75.0, "AUTO", "4X", "AR_SMG", false)
	_add(12, "M4A1", "AR", "AssaultRifle_2", 35.0, 750.0, 30, 1.30, 0.60, 82.0, 72.0, "AUTO", "4X", "AR_SMG", false)
	_add(13, "HK416", "AR", "AssaultRifle_3", 36.0, 780.0, 30, 1.25, 0.55, 84.0, 74.0, "AUTO", "4X", "AR_SMG", false)
	_add(14, "SCAR-H", "AR", "AssaultRifle_4", 44.0, 620.0, 20, 2.00, 0.90, 65.0, 80.0, "AUTO", "4X", "AR_SMG", false)
	_add(15, "AUG A3", "AR", "Bullpup_1", 36.0, 720.0, 30, 1.20, 0.50, 85.0, 76.0, "AUTO", "4X", "AR_SMG", false)
	_add(16, "FAMAS F1", "AR", "Bullpup_2", 33.0, 900.0, 25, 1.60, 0.90, 70.0, 68.0, "AUTO", "4X", "AR_SMG", false)
	_add(17, "G36C", "AR", "AssaultRifle2_1", 35.0, 750.0, 30, 1.30, 0.65, 80.0, 70.0, "AUTO", "4X", "AR_SMG", false)
	_add(18, "AN-94", "AR", "AssaultRifle2_2", 38.0, 680.0, 30, 1.40, 0.60, 79.0, 75.0, "AUTO", "4X", "AR_SMG", false)
	_add(19, "M16A4", "AR", "AssaultRifle2_3", 37.0, 800.0, 30, 1.10, 0.40, 86.0, 78.0, "BURST", "4X", "AR_SMG", false)
	_add(20, "GROZA", "AR", "Bullpup_3", 41.0, 750.0, 30, 1.80, 0.95, 68.0, 65.0, "AUTO", "4X", "AR_SMG", false)
	_add(21, "AS VAL", "AR", "AssaultRifle2_4", 37.0, 850.0, 20, 1.35, 0.60, 81.0, 62.0, "AUTO", "4X", "AR_SMG", true)
	_add(22, "Galil ACE", "AR", "AssaultRifle_5", 39.0, 680.0, 35, 1.60, 0.80, 73.0, 74.0, "AUTO", "4X", "AR_SMG", false)
	_add(23, "AWM", "SNIPER", "SniperRifle_1", 120.0, 40.0, 5, 4.50, 1.00, 60.0, 100.0, "BOLT", "8X", "SNIPER_BOLT", false)
	_add(24, "Barrett M82", "SNIPER", "SniperRifle_2", 135.0, 90.0, 10, 5.50, 1.50, 50.0, 100.0, "SEMI", "8X", "SNIPER_BOLT", false)
	_add(25, "Kar98k", "SNIPER", "SniperRifle_3", 95.0, 45.0, 5, 3.80, 0.80, 68.0, 92.0, "BOLT", "8X", "SNIPER_BOLT", false)
	_add(26, "M24", "SNIPER", "SniperRifle_4", 98.0, 48.0, 5, 3.60, 0.80, 70.0, 95.0, "BOLT", "8X", "SNIPER_BOLT", false)
	_add(27, "Dragunov SVD", "SNIPER", "SniperRifle_5", 75.0, 180.0, 10, 3.00, 1.10, 65.0, 88.0, "SEMI", "8X", "SNIPER_BOLT", false)
	_add(28, "CheyTac M200", "SNIPER", "SniperRifle_6", 125.0, 38.0, 7, 4.40, 0.90, 62.0, 100.0, "BOLT", "8X", "SNIPER_BOLT", false)
	_add(29, "DSR-50", "SNIPER", "Shotgun_4", 115.0, 42.0, 5, 4.20, 0.90, 64.0, 98.0, "BOLT", "8X", "SNIPER_BOLT", false)
	_add(30, "Mosin-Nagant", "SNIPER", "Revolver_5", 92.0, 44.0, 5, 3.90, 0.90, 66.0, 90.0, "BOLT", "8X", "SNIPER_BOLT", false)
	_add(31, "Glock 17", "PISTOL", "Pistol_1", 25.0, 400.0, 17, 1.00, 0.40, 88.0, 30.0, "SEMI", "4X", "PISTOL", false)
	_add(32, "Desert Eagle", "PISTOL", "Pistol_2", 62.0, 220.0, 7, 3.50, 1.20, 55.0, 45.0, "SEMI", "4X", "PISTOL", false)
	_add(33, "Beretta M9", "PISTOL", "Pistol_3", 26.0, 380.0, 15, 1.10, 0.40, 86.0, 32.0, "SEMI", "4X", "PISTOL", false)
	_add(34, "Colt M1911", "PISTOL", "Pistol_4", 35.0, 320.0, 8, 1.60, 0.60, 78.0, 35.0, "SEMI", "4X", "PISTOL", false)
	_add(35, "SIG Sauer P226", "PISTOL", "Pistol_5", 27.0, 390.0, 15, 1.10, 0.45, 85.0, 34.0, "SEMI", "4X", "PISTOL", false)
	_add(36, "USP Tactical", "PISTOL", "Pistol_6", 29.0, 360.0, 12, 1.20, 0.45, 84.0, 36.0, "SEMI", "4X", "PISTOL", false)
	_add(37, "FN Five-seveN", "PISTOL", "Revolver_2", 28.0, 420.0, 20, 1.00, 0.40, 87.0, 40.0, "SEMI", "4X", "PISTOL", false)
	_add(38, "Magnum .44 Revolver", "PISTOL", "Revolver_1", 68.0, 180.0, 6, 4.00, 1.30, 52.0, 48.0, "SEMI", "4X", "PISTOL", false)
	_add(39, "CZ-75", "PISTOL", "Revolver_3", 26.0, 410.0, 16, 1.05, 0.40, 86.0, 33.0, "SEMI", "4X", "PISTOL", false)
	_add(40, "Glock 18C", "PISTOL", "Revolver_4", 21.0, 1000.0, 19, 1.50, 0.90, 70.0, 28.0, "AUTO", "4X", "PISTOL", false)

func _add(id: int, display_name: String, category: String, model_file: String, damage: float, rpm: float, mag_size: int, recoil_v: float, recoil_h: float, stability: float, range_stat: float, fire_mode: String, scope_type: String, reload_style: String, built_in_suppressor: bool) -> void:
	var weapon := WeaponResource.new()
	weapon.id = id
	weapon.display_name = display_name
	weapon.category = category
	weapon.model_file = model_file
	weapon.damage = damage
	weapon.rpm = rpm
	weapon.mag_size = mag_size
	weapon.recoil_v = recoil_v
	weapon.recoil_h = recoil_h
	weapon.stability = stability
	weapon.range_stat = range_stat
	weapon.fire_mode = fire_mode
	weapon.scope_type = scope_type
	weapon.reload_style = reload_style
	weapon.built_in_suppressor = built_in_suppressor
	weapons.append(weapon)
	_by_id[id] = weapon
	var bucket: Array[WeaponResource] = _by_category[category]
	bucket.append(weapon)


func get_weapon(id: int) -> WeaponResource:
	if _by_id.has(id):
		return _by_id[id]
	return weapons[0] if weapons.size() > 0 else null


func get_by_category(category: String) -> Array[WeaponResource]:
	if _by_category.has(category):
		return _by_category[category]
	return [] as Array[WeaponResource]


func model_path(weapon: WeaponResource) -> String:
	if weapon == null:
		return ""
	return WEAPON_DIR + weapon.model_file + ".obj"


func category_label(category: String) -> String:
	return CATEGORY_LABEL.get(category, category)


func count() -> int:
	return weapons.size()
