## Mage
## A ranged player class extending Player, using MageUnit composition for spellcasting.
extends Player
class_name Mage

# ─── Signals ─────────────────────────────────────────────────────────────────
signal _animation_editor_bullet_attack()

# ─── Exported Variables ──────────────────────────────────────────────────────
@export var bullet_scene: PackedScene


# ─── OnReady Variables ───────────────────────────────────────────────────────
@onready var bullet_spawning_position: Node2D = %BulletSpawningPosition
@onready var bullets_container: Node2D = %BulletsContainer
@onready var mage_unit: MageUnit = $MageUnit if has_node("MageUnit") else _get_or_create_mage_unit()

# ─── Built-in Methods ────────────────────────────────────────────────────────
func _ready() -> void:
	super._ready()
	_animation_editor_bullet_attack.connect(_on_initialized_bullet_attack)
	var cls = load("res://resources/classes/mage.tres")
	_load_classe(cls)

# ─── Private Methods ─────────────────────────────────────────────────────────
func _get_or_create_mage_unit() -> MageUnit:
	var unit = MageUnit.new()
	unit.name = "MageUnit"
	unit.bullet_scene = bullet_scene
	unit.attack_range = attack_range
	add_child(unit)
	return unit

# ─── Signal Handlers ─────────────────────────────────────────────────────────
func _on_animation_editor_bullet_attack() -> void:
	if attack_type == AttackType.BASIC_ATTACK:
		_animation_editor_bullet_attack.emit()

func _on_initialized_bullet_attack() -> void:
	if mage_unit:
		mage_unit.bullet_scene = bullet_scene
		mage_unit.attack_range = attack_range
		var current_target = get_enemy_target()
		mage_unit.cast_bullet(self, bullet_spawning_position, bullets_container, current_target, "enemy")

## Triggers the attack animation.
func _play_skill_attack_animation() -> void:
	if animation_playback and animation_tree and animation_tree.is_active():
		animation_playback.travel("skill_attack")
		animation_tree.set(
			"parameters/skill_attack/blend_position",
				last_facing_dir
			)
		var speed_scale := _get_attack_speed_scale()
		var _wait_time = max(0.05, combo_chain[0].combo_window / speed_scale)
		await get_tree().create_timer(max(0.05, _wait_time)).timeout

		if attack_state:
			attack_state.attack_ended.emit()
