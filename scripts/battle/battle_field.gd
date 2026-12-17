extends Node2D

@onready var background_sprite: Sprite2D = $BackgroundSprite
@onready var background_material: ShaderMaterial = $BackgroundSprite.material as ShaderMaterial
@onready var player_units_container: Node2D = $Lane/PlayerUnits
@onready var enemy_units_container: Node2D = $Lane/EnemyUnits
@onready var camera: Camera2D = $Camera2D
@onready var lane_aura: Node2D = get_node_or_null("LaneAura")
@onready var pause_menu: CanvasLayer = $PauseMenu

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		if not get_tree().paused:
			pause_menu.open()

var unit_base_scene: PackedScene

# Per-level road calibration (measured on the 1280x720 backgrounds):
# Level 1 (The Underworld): walkable floor spans Y=405 to Y=499 (center Y=452.0)
# Level 2 (The Surface):     paved road spans Y=421 to Y=496 (center Y=458.5)
# Level 3 (Celestial Realm): bridge deck spans Y=403 to Y=461 (center Y=432.0)
const LEVEL_LANE_Y = {
	1: [430.0, 452.0, 474.0],
	2: [441.0, 459.0, 477.0],
	3: [414.0, 432.0, 450.0]
}

const LEVEL_BASE_Y = {
	1: 452.0,
	2: 465.0,
	3: 438.0
}

## Rayon horizontal d'une meteorite : au-dela, l'ennemi est hors du souffle.
const METEOR_HIT_RADIUS_X := 150.0
## Part des degats encaisses dans la voie frappee, et dans les voies voisines.
## Le total reste proche d'un gros impact, mais reparti sur toute la pluie.
const METEOR_DIRECT_DAMAGE_SCALE := 0.4
const METEOR_SPLASH_DAMAGE_SCALE := 0.2

const LANE_SCALE_MULT = [0.90, 1.00, 1.10]
const LANE_MODULATE = [Color(0.88, 0.88, 0.94), Color(1.0, 1.0, 1.0), Color(1.05, 1.05, 1.05)]

## Les bases sont a x=100 et x=1180 : leurs remparts s'arretent a ~60 px du
## centre. Les unites apparaissent donc 105 px devant la porte, pas dedans.
const PLAYER_SPAWN_X = 205.0
const ENEMY_SPAWN_X = 1075.0

var bg_textures = {
	1: preload("res://assets/backgrounds/level_1_hell_screen.png"),
	2: preload("res://assets/backgrounds/level_2_earth_screen.png"),
	3: preload("res://assets/backgrounds/level_3_sky_screen.png")
}

## Ambiance proceduralre propre a chaque niveau (voir
## shaders/animated_battle_background.gdshader) : lave et braises aux Enfers,
## pollen et brume a la Surface, etoiles et aurores dans le Royaume Celeste.
const LEVEL_BACKGROUND_EFFECT := {
	1: {"mode": 1, "strength": 1.0},
	2: {"mode": 2, "strength": 0.9},
	3: {"mode": 3, "strength": 1.0}
}

var current_level_idx: int = 1
var selected_player_lane: int = 1

## Cadence d'echantillonnage de la telemetrie de ligne : ce que le joueur peut
## lire du plateau, plusieurs fois par seconde (voir LaneTelemetry).
const TELEMETRY_SAMPLE_INTERVAL := 0.25
var _telemetry_timer := 0.0

func _process(delta: float) -> void:
	_update_lane_aura()
	_telemetry_timer += delta
	if _telemetry_timer < TELEMETRY_SAMPLE_INTERVAL:
		return
	_telemetry_timer = 0.0
	var telemetry := get_node_or_null("/root/LaneTelemetry")
	if telemetry == null:
		return
	telemetry.record_sample(selected_player_lane, _get_highest_threat_lane_for_player(), _lane_enemy_counts(), _player_base_hp())

## Couleurs de couloir : la voie choisie en or, les voies ou des ennemis
## vivants sont engages en rouge pulsant. Le joueur lit donc le plateau sans
## devoir deviner de quelle ligne vient chaque unite.
func _update_lane_aura() -> void:
	if lane_aura == null:
		return
	lane_aura.level = current_level_idx
	lane_aura.lane_ys = LEVEL_LANE_Y.get(current_level_idx, [430.0, 452.0, 474.0])
	lane_aura.selected_lane = selected_player_lane
	var counts := _lane_enemy_counts()
	lane_aura.enemy_lanes = [counts[0] > 0, counts[1] > 0, counts[2] > 0]

## Ennemis vivants par ligne, tel que le joueur peut le voir a l'ecran.
func _lane_enemy_counts() -> Array:
	var counts := [0, 0, 0]
	if enemy_units_container == null:
		return counts
	for e in enemy_units_container.get_children():
		if is_instance_valid(e) and e is UnitBase and e.current_state != UnitBase.State.DIE:
			counts[clampi(int(e.lane_index), 0, 2)] += 1
	return counts

func _player_base_hp() -> float:
	var base := get_node_or_null("Bases/PlayerBase")
	if base == null:
		return -1.0
	var health := base.get_node_or_null("HealthComponent")
	if health == null:
		return -1.0
	return float(health.current_health)

func _ready() -> void:
	unit_base_scene = load("res://scenes/units/unit_base.tscn")
	Events.unit_spawn_requested.connect(_on_unit_spawn_requested)
	Events.meteor_triggered.connect(_on_meteor_triggered)
	Events.level_changed.connect(_on_level_changed)
	Events.base_damaged.connect(_on_base_damaged)
	var hud = get_node_or_null("HUD")
	if hud and hud.has_signal("lane_changed"):
		hud.lane_changed.connect(_on_player_lane_changed)
		if hud.has_method("get_selected_lane"):
			_on_player_lane_changed(hud.get_selected_lane())
	
	var initial_level = 1
	var wave_mgr = get_node_or_null("/root/WaveManager")
	if wave_mgr:
		initial_level = wave_mgr.current_level
	_update_background(initial_level)
	_realign_bases_for_level(initial_level)
	_update_lane_aura()
	if has_node("/root/EconomyManager"):
		EconomyManager.reset_for_level()
	GameManager.start_battle()
	
	if has_node("/root/MusicManager"):
		MusicManager.play_level(initial_level)

## Relaie les degats des portails au directeur de vagues : en mode divin, les
## degats du portail ennemi ouvrent le niveau 2 puis le niveau 3.
func _on_base_damaged(team_num: int, current_hp: int, max_hp: int) -> void:
	var wave_mgr = get_node_or_null("/root/WaveManager")
	if wave_mgr and wave_mgr.has_method("on_base_damaged"):
		wave_mgr.on_base_damaged(team_num, current_hp, max_hp)

func _on_level_changed(level_num: int, _title: String) -> void:
	_update_background(level_num)
	_realign_bases_for_level(level_num)
	_realign_active_units_for_level(level_num)
	if has_node("/root/MusicManager"):
		MusicManager.play_level(level_num)

func _update_background(level_num: int) -> void:
	current_level_idx = clamp(level_num, 1, 3)
	var tex = bg_textures.get(current_level_idx)
	if tex and background_sprite:
		var effect: Dictionary = LEVEL_BACKGROUND_EFFECT.get(current_level_idx, LEVEL_BACKGROUND_EFFECT[1])
		var tween = create_tween()
		tween.tween_property(background_sprite, "modulate:a", 0.4, 0.2)
		if background_material:
			tween.parallel().tween_property(background_material, "shader_parameter/effect_strength", 0.0, 0.2)
		tween.tween_callback(func():
			background_sprite.texture = tex
			if background_material:
				background_material.set_shader_parameter("effect_mode", effect["mode"])
		)
		tween.tween_property(background_sprite, "modulate:a", 1.0, 0.3)
		if background_material:
			tween.parallel().tween_property(background_material, "shader_parameter/effect_strength", effect["strength"], 0.3)

func _realign_bases_for_level(level_num: int) -> void:
	var base_y = LEVEL_BASE_Y.get(level_num, 452.0)
	var player_base = get_node_or_null("Bases/PlayerBase")
	var enemy_base = get_node_or_null("Bases/EnemyBase")
	if player_base and is_instance_valid(player_base):
		player_base.global_position.y = base_y
	if enemy_base and is_instance_valid(enemy_base):
		enemy_base.global_position.y = base_y

func _realign_active_units_for_level(level_num: int) -> void:
	var target_lanes = LEVEL_LANE_Y.get(level_num, [430.0, 452.0, 474.0])
	var all_units = player_units_container.get_children() + enemy_units_container.get_children()
	for unit in all_units:
		if is_instance_valid(unit) and unit is UnitBase and unit.current_state != UnitBase.State.DIE:
			# La ligne d'arret devant les portails depend du niveau et des voies.
			unit.lane_ys = target_lanes.duplicate()
			unit.battle_level = level_num
			var target_y = target_lanes[unit.lane_index]
			var tween = create_tween()
			tween.tween_property(unit, "global_position:y", target_y, 0.4)

func _on_player_lane_changed(lane_idx: int) -> void:
	var previous := selected_player_lane
	selected_player_lane = clampi(lane_idx, 0, 2)
	if previous == selected_player_lane:
		return
	var telemetry := get_node_or_null("/root/LaneTelemetry")
	if telemetry == null:
		return
	telemetry.record_switch(previous, selected_player_lane, _get_highest_threat_lane_for_player(), _lane_enemy_counts(), _player_base_hp())

func _on_unit_spawn_requested(unit_data_res: Resource, team: int) -> void:
	if not unit_base_scene or not unit_data_res:
		return
	
	var lane_idx = selected_player_lane if team == GameManager.Team.PLAYER else _get_strategic_lane_for_enemy()
	
	var active_lanes = LEVEL_LANE_Y.get(current_level_idx, [430.0, 452.0, 474.0])
	var unit = unit_base_scene.instantiate()
	unit.unit_data = unit_data_res
	unit.team = team
	unit.lane_index = lane_idx
	unit.lane_ys = active_lanes.duplicate()
	unit.battle_level = current_level_idx
	unit.depth_scale_mult = LANE_SCALE_MULT[lane_idx]
	unit.modulate = LANE_MODULATE[lane_idx]
	if team == GameManager.Team.ENEMY:
		unit.enemy_health_multiplier = WaveManager.get_enemy_stat_multiplier("health")
		unit.enemy_damage_multiplier = WaveManager.get_enemy_stat_multiplier("damage")
		unit.enemy_speed_multiplier = WaveManager.get_enemy_stat_multiplier("speed")
		unit.bounty_multiplier = WaveManager.get_enemy_stat_multiplier("bounty")
		unit.enemy_level_bounty_multiplier = [1.0, 1.05, 1.10][WaveManager.current_level - 1]
		var uid = str(unit_data_res.id).to_lower()
		if uid == "enemy_king" or "boss" in uid or "king" in uid:
			unit.add_to_group("boss_units")
	
	if team == GameManager.Team.PLAYER:
		unit.global_position = Vector2(PLAYER_SPAWN_X, active_lanes[lane_idx])
		player_units_container.add_child(unit)
	else:
		unit.global_position = Vector2(ENEMY_SPAWN_X, active_lanes[lane_idx])
		enemy_units_container.add_child(unit)

func _get_highest_threat_lane_for_player() -> int:
	var enemy_units = enemy_units_container.get_children()
	var closest_x = INF
	var threat_lane = -1
	
	for enemy in enemy_units:
		if is_instance_valid(enemy) and enemy is UnitBase and enemy.current_state != UnitBase.State.DIE:
			if enemy.global_position.x < closest_x:
				closest_x = enemy.global_position.x
				threat_lane = enemy.lane_index
	
	if threat_lane != -1:
		return threat_lane
		
	var lane_counts = [0, 0, 0]
	for u in player_units_container.get_children():
		if is_instance_valid(u) and u is UnitBase and u.current_state != UnitBase.State.DIE:
			lane_counts[u.lane_index] += 1
	return lane_counts.find(lane_counts.min())

func _get_strategic_lane_for_enemy() -> int:
	var player_units = player_units_container.get_children()
	var max_x = -INF
	var most_advanced_lane = -1
	
	for player_u in player_units:
		if is_instance_valid(player_u) and player_u is UnitBase and player_u.current_state != UnitBase.State.DIE:
			if player_u.global_position.x > max_x:
				max_x = player_u.global_position.x
				most_advanced_lane = player_u.lane_index
				
	# Le mode divin concentre davantage l'assaut sur la voie la plus avancee :
	# le joueur ne peut plus gagner en ignorant les autres portes.
	var focus_chance := 0.65
	if GlobalVariables and "divine_mode" in GlobalVariables and GlobalVariables.divine_mode:
		focus_chance = 0.8
	if most_advanced_lane != -1 and randf() < focus_chance:
		return most_advanced_lane
	
	return randi() % 3

func _is_boss_unit(unit: Node) -> bool:
	if not is_instance_valid(unit):
		return false
	if unit.is_in_group("boss_units") or unit.is_in_group("boss"):
		return true
	if unit is UnitBase and unit.unit_data:
		var uid = str(unit.unit_data.id).to_lower()
		if uid == "enemy_king" or "boss" in uid or "king" in uid:
			return true
	return false

func get_meteor_damage(is_boss: bool = false, level: int = -1, difficulty: int = -1) -> int:
	var wave_mgr = get_node_or_null("/root/WaveManager")
	if wave_mgr and wave_mgr.has_method("get_meteor_damage"):
		return wave_mgr.get_meteor_damage(is_boss, level, difficulty)
	var lvl := clampi(current_level_idx if level <= 0 else level, 1, 3)
	var diff := difficulty
	if diff < 0:
		diff = int(GlobalVariables.current_difficulty) if GlobalVariables and "current_difficulty" in GlobalVariables else 0
	diff = clampi(diff, 0, 2)
	if is_boss:
		var base_boss := 80.0 + float(lvl) * 15.0
		var boss_diff_mult := 1.0 + float(diff) * 0.15
		return roundi(base_boss * boss_diff_mult)
	else:
		var base_regular := 60.0 + float(lvl) * 30.0
		var diff_mult := 1.0 + float(diff) * 0.10
		return roundi(base_regular * diff_mult)

func _on_meteor_triggered() -> void:
	_spawn_meteor_shower()
	_shake_camera()

## Une meteorite frappe sa voie, et projette des degats reduits sur les voies
## juste au-dessus et au-dessous : la pluie couvre donc les trois axes au lieu
## de ne toucher qu'une seule ligne.
func _on_meteor_impact(impact_position: Vector2, lane_index: int) -> void:
	if enemy_units_container == null:
		return
	for enemy in enemy_units_container.get_children():
		if not is_instance_valid(enemy) or not (enemy is UnitBase):
			continue
		if enemy.current_state == UnitBase.State.DIE or not enemy.has_node("HealthComponent"):
			continue
		if absf(enemy.global_position.x - impact_position.x) > METEOR_HIT_RADIUS_X:
			continue
		var lane_diff: int = absi(int(enemy.lane_index) - lane_index)
		var damage_scale := 0.0
		if lane_diff == 0:
			damage_scale = METEOR_DIRECT_DAMAGE_SCALE
		elif lane_diff == 1:
			damage_scale = METEOR_SPLASH_DAMAGE_SCALE
		else:
			continue
		var damage: int = maxi(1, roundi(float(get_meteor_damage(_is_boss_unit(enemy))) * damage_scale))
		enemy.get_node("HealthComponent").take_damage(damage)

## Age of War style special: a long rain of small meteors sweeping the whole
## battlefield, not a single big impact. The damage follows the landings.
func _spawn_meteor_shower() -> void:
	var shower_scene = load("res://effects/meteor_shower.tscn")
	if shower_scene == null:
		return
	var shower = shower_scene.instantiate()
	shower.lane_ys = LEVEL_LANE_Y.get(current_level_idx, [430.0, 452.0, 474.0])
	shower.impact_callback = _on_meteor_impact
	add_child(shower)

func _shake_camera() -> void:
	if camera == null:
		return
	var tween = create_tween()
	tween.tween_property(camera, "offset", Vector2(randf_range(-14, 14), randf_range(-14, 14)), 0.06)
	tween.tween_property(camera, "offset", Vector2.ZERO, 0.1)
