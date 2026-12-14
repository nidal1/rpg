## Archer
## A ranged player class extending Player, using ArcherUnit composition for shooting arrows.
extends Player
class_name Archer

# ─── Signals ─────────────────────────────────────────────────────────────────
signal _animation_editor_arrow_attack()

# ─── Exported Variables ──────────────────────────────────────────────────────
@export var arrow_scene: PackedScene

# ─── OnReady Variables ───────────────────────────────────────────────────────
@onready var arrow_spawning_position: Node2D = %ArrowSpawningPosition
@onready var arrows_container: Node2D = %ArrowsContainer
@onready var archer_unit: ArcherUnit = $ArcherUnit if has_node("ArcherUnit") else _get_or_create_archer_unit()

# ─── Built-in Methods ────────────────────────────────────────────────────────
func _ready() -> void:
	super._ready()
	_animation_editor_arrow_attack.connect(_on_initialized_arrow_attack)
	var cls = load("res://resources/classes/archer.tres")
	_load_classe(cls)

# ─── Private Methods ─────────────────────────────────────────────────────────
func _get_or_create_archer_unit() -> ArcherUnit:
	var unit = ArcherUnit.new()
	unit.name = "ArcherUnit"
	unit.arrow_scene = arrow_scene
	unit.attack_range = attack_range
	add_child(unit)
	return unit

# ─── Signal Handlers ─────────────────────────────────────────────────────────
func _on_animation_editor_arrow_attack() -> void:
	if attack_type == AttackType.BASIC_ATTACK:
		_animation_editor_arrow_attack.emit()

func _on_initialized_arrow_attack() -> void:
	if archer_unit:
		archer_unit.arrow_scene = arrow_scene
		archer_unit.attack_range = attack_range
		var current_target = get_enemy_target()
		archer_unit.shoot_arrow(self, arrow_spawning_position, arrows_container, current_target, "enemy")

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
