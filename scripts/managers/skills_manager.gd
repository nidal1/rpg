class_name SkillsManager
extends Node

## Number of skills points awarded per level up.
const SKILLS_POINTS_PER_LEVEL = 3

var skill_database_loader: SkillsDatabaseLoader = SkillsDatabaseLoader.new()
var player_character_class : String

var passive_skills: Array[PassiveSkill] = []
var buff_skills: Array[BuffSkill] = []
var attack_skills: Array[AttackSkill] = []

var active_skills: Array[Skill] = []

func initialize(character_class : CharacterClass) -> void:
	player_character_class = str(CharacterClass.PlayerType.keys()[character_class.player_type]).to_lower()

	attack_skills = skill_database_loader.loaded_skills[player_character_class]["attack"] as Array[AttackSkill]

	passive_skills = skill_database_loader.loaded_skills[player_character_class]["passive"] as Array[PassiveSkill]

	buff_skills = skill_database_loader.loaded_skills[player_character_class]["buff"] as Array[BuffSkill]

	update_player_current_skills_points_on_level_up()

	EventBus.upgrade_skill.connect(_on_upgrade_skill)
	EventBus.buff_skill_duration_ended.connect(_on_buff_skill_duration_ended)

func update_player_current_skills_points_on_level_up():
	var available_skills_points = SkillsData.get_player_current_skills_points() + SKILLS_POINTS_PER_LEVEL

	SkillsData.set_player_current_skills_points(available_skills_points)

func end_buff_skill_duration(_skill: BuffSkill):
	SkillsData.remove_player_upgraded_skill_exist(_skill)

func add_active_skill(_skill: Skill):
	active_skills.append(_skill)

	var active_skill_inst = _skill.get_value()["active_scene"]
	if active_skill_inst:
		active_skill_inst.skill = _skill
		add_child(active_skill_inst)

func remove_active_skill(_skill: Skill):
	active_skills.erase(_skill)

func injecting_the_skill_into_the_scene(_skill: AttackSkill, _enemy: Enemy):
	if _skill.spawned_from == AttackSkill.SpawnedFrom.enemy:
		var dic = _skill.get_value()
		var active_scene = dic["active_scene"]
		active_scene.global_position = _enemy.global_position
		active_scene.skill = _skill
		add_child(active_scene)
	
	EventBus.attack_skill_cd_started.emit(_skill)


# ─── Signal Handlers ─────────────────────────────────────────────────────────
func _on_upgrade_skill(_skill: Skill):
	var available_skills_points = SkillsData.get_player_current_skills_points()
	if available_skills_points >= _skill.skill_points_cost:
		SkillsData.remove_player_upgraded_skill_exist(_skill)
		_skill.level += 1
		SkillsData.set_player_current_skills_points(available_skills_points -  _skill.skill_points_cost)
		SkillsData.set_player_upgraded_skills(_skill)
		EventBus.skill_upgraded.emit(_skill)
	else:
		push_error("available_skills_points smaller than the skill points cost")

func _on_buff_skill_duration_ended(_skill: BuffSkill, _value: float):
	end_buff_skill_duration(_skill)
