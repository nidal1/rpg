## Warrior
## A melee player class focused on close-range combat.
extends Player
class_name Warrior

var enemies_arr: Array[Enemy] = []

# ─── Built-in Methods ────────────────────────────────────────────────────────
func _ready() -> void:
	super._ready()
	var cls = load("res://resources/classes/warrior.tres")
	_load_classe(cls)


func _get_skill_damage(defender_eva: float) -> Dictionary:
	if not StatsData.roll_hit(defender_eva):
		return {"hit": false, "is_crit": false, "damage": 0.0}
	
	var skill_damage: float = attack_skill.get_value()["value"]

	var is_crit: bool = (randf() * 100.0) < StatsData.get_crit_chance()
	var final_damage: float = skill_damage * StatsData.get_crit_damage() if is_crit else skill_damage

	return {"hit": true, "is_crit": is_crit, "damage": final_damage}

# ─── Signal Handlers ─────────────────────────────────────────────────────────
func _on_hitbox_area_entered(area: Area2D) -> void:
	var target_node = area.get_parent()
	if area.name == "Hurtbox" and target_node.is_in_group("enemy"):
		var evasion = target_node.get_evasion()
		var hit_data: Dictionary = _get_attack_damage(evasion)
		target_node.take_damage(hit_data)

func _on_skill_hitbox_area_entered(area: Area2D) -> void:
	var selected_enemy = GameManager.get_selected_enemy()
	var target_node = area.get_parent()
	if area.name == "Hurtbox" and target_node.is_in_group("enemy"):
		if attack_skill.skill_target_type == AttackSkill.TargetType.enemy:
			if selected_enemy.character_id == target_node.character_id:
				var evasion = target_node.get_evasion()
				var hit_data: Dictionary = _get_skill_damage(evasion)
				target_node.take_damage(hit_data)
	
		if attack_skill.skill_target_type == AttackSkill.TargetType.aoe: 
			var evasion = target_node.get_evasion()
			var hit_data: Dictionary = _get_skill_damage(evasion)
			target_node.take_damage(hit_data)

## Triggers the attack animation.
func _play_skill_attack_animation() -> void:
	if animation_playback and animation_tree and animation_tree.is_active():
		animation_playback.travel("skill_attack")
		skill_attack_animation_playback.travel(attack_skill.skill_id)
		animation_tree.set(
			"parameters/skill_attack/" + attack_skill.skill_id + "/blend_position",
				last_facing_dir
			)
		var _wait_time = max(0.05, combo_chain[0].combo_window)
		await get_tree().create_timer(max(0.05, _wait_time)).timeout

		if attack_state:
			attack_state.attack_ended.emit()
