extends Area2D
class_name FrostArrowAttackSkill
@onready var vfx_animation: AnimatedSprite2D = $VfxAnimation

var skill: AttackSkill
var _next := 0
func _ready() -> void:

	vfx_animation.frame_changed.connect(_on_frame_changed)
	vfx_animation.animation_finished.connect(func(): queue_free())
	var facing = GameManager.player_ref.last_facing_dir
	if facing < 0:
		vfx_animation.position.x = 66.0
	else:
		vfx_animation.position.x = -66.0
	vfx_animation.scale.x = facing
	vfx_animation.play("frost_arrow")
	
	_on_frame_changed.call_deferred()


func _on_frame_changed() -> void:
		_next += 1 
		if _next >= 7 and _next <= 11: 
			monitoring = true
		else: monitoring = false

func _get_attack_damage(defender_eva: float) -> Dictionary:
	if not StatsData.roll_hit(defender_eva):
		return {"hit": false, "is_crit": false, "damage": 0.0}

	var base_damage: float = skill.get_value()["value"]

	var is_crit: bool = (randf() * 100.0) < StatsData.get_crit_chance()
	var final_damage: float = base_damage * StatsData.get_crit_damage() if is_crit else base_damage

	return {"hit": true, "is_crit": is_crit, "damage": final_damage}


func _on_area_entered(area: Area2D) -> void:
	print("area: ", area)
	var target_node = area.get_parent()
	if area.name == "Hurtbox" and target_node.is_in_group("enemy"):
		var evasion = target_node.get_evasion()
		var hit_data: Dictionary = _get_attack_damage(evasion)
		if hit_data['hit']:
			var dic = skill.get_value()
			var cc_duration = dic["cc_duration"]
			var cc_effect = dic["cc_effect"]
			target_node.apply_crowd_control_effect(cc_duration, cc_effect, target_node)
			target_node.take_damage(hit_data)
	pass # Replace with function body.
