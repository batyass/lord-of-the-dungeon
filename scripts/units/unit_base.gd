extends CharacterBody2D
class_name UnitBase

@export var unit_data: Resource
var team: int = 0 # 0 = Player (moves right), 1 = Enemy (moves left)
var facing_direction: float = 1.0
var lane_index: int = 1 # 0 = Upper, 1 = Center, 2 = Lower
var depth_scale_mult: float = 1.0
var enemy_health_multiplier: float = 1.0
var enemy_damage_multiplier: float = 1.0
var enemy_speed_multiplier: float = 1.0
var bounty_multiplier: float = 1.0
var enemy_level_bounty_multiplier: float = 1.0

@onready var health_component: HealthComponent = $HealthComponent
@onready var combat_component: CombatComponent = $CombatComponent
@onready var sprite: Sprite2D = $Sprite2D
@onready var sfx_attack: AudioStreamPlayer2D = $SFX_Attack
@onready var sfx_die: AudioStreamPlayer2D = $SFX_Die

enum State { WALK, IDLE, ATTACK, DIE }
var current_state: State = State.WALK

var target_node: Node2D = null

# Animation frame management
var anim_timer: float = 0.0
var anim_frame: int = 0
var anim_fps: float = 8.0
var is_dying: bool = false

# Attack cadence
var attack_timer: float = 0.0
var has_dealt_damage: bool = false

# Stats (cf. UnitData.Status) : duree restante et puissance par effet.
const STATUS_TICK := 0.5
var _status_times: Dictionary = {}
var _status_power: Dictionary = {}
var _burn_timer: float = 0.0
var _burn_vfx: Node = null
var _slow_vfx: Node = null
# Soutien : cadence de soin.
var _heal_timer: float = 0.0

var die_sounds = [
	preload("res://age_of_war_sprites/audio/sfx/die_01.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/die_02.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/die_03.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/die_04.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/die_05.mp3")
]

var attack_sounds = [
	preload("res://age_of_war_sprites/audio/sfx/sword_clash_01.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/sword_clash_02.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/stab_01.mp3"),
	preload("res://age_of_war_sprites/audio/sfx/stab_02.mp3")
]

func _ready() -> void:
	if team == 0:
		facing_direction = 1.0
		sprite.flip_h = false
		collision_layer = 2 # Layer 2 = Player
		collision_mask = 0
	else:
		facing_direction = -1.0
		sprite.flip_h = true
		collision_layer = 4 # Layer 3 = Enemy
		collision_mask = 0
	
	if unit_data:
		_apply_unit_data()
	add_to_group("player_units" if team == GameManager.Team.PLAYER else "wave_enemy_units")
	
	health_component.died.connect(_on_died)
	health_component.health_changed.connect(_on_health_changed)
	
	Events.unit_spawned.emit(self, team)
	_set_state(State.WALK)
	_update_depth_sort()

func _apply_unit_data() -> void:
	var is_scaled_enemy := team == GameManager.Team.ENEMY
	var health_mult := enemy_health_multiplier if is_scaled_enemy else 1.0
	var damage_mult := enemy_damage_multiplier if is_scaled_enemy else 1.0
	var speed_mult := enemy_speed_multiplier if is_scaled_enemy else 1.0
	health_component.initialize(roundi(unit_data.max_health * health_mult), unit_data.armor)
	combat_component.initialize(
		roundi(unit_data.attack_damage * damage_mult),
		unit_data.attack_range,
		unit_data.attack_cooldown,
		unit_data.is_ranged,
		unit_data.projectile_speed,
		unit_data.projectile_color,
		unit_data.status_effect,
		unit_data.status_duration,
		unit_data.status_power
	)
	
	# Teinte de variante (ex. meutes de loups-garous colorees) : self_modulate
	# laisse intacts le flash de degats et la teinte de voie qui passent par
	# modulate.
	sprite.self_modulate = unit_data.unit_color
	
	if unit_data.texture_walk:
		sprite.texture = unit_data.texture_walk
		sprite.hframes = unit_data.walk_frames
		sprite.vframes = 1
		sprite.scale = unit_data.sprite_scale * depth_scale_mult
		# Le decalage vertical suit l'echelle de profondeur, sinon les pieds
		# quittent la ligne de sol dans les voies avant/arriere.
		sprite.position.y = unit_data.sprite_offset_y * depth_scale_mult
		_apply_sprite_offset()
	queue_redraw()

## Recentre les planches dont le personnage n'est pas au milieu de sa cellule.
## Le decalage suit le miroir du sprite, sinon l'unite parait decalee quand
## elle fait face a l'autre camp.
func _apply_sprite_offset() -> void:
	if not unit_data:
		return
	sprite.position.x = unit_data.sprite_offset_x * (-1.0 if sprite.flip_h else 1.0)

## Oriente le sprite vers un point du monde (l'ennemi qu'on affronte).
func _face_towards(x_position: float) -> void:
	_set_facing(x_position >= global_position.x)

## Oriente le sprite. Les planches regardent a droite : flip_h = inverse.
## Sans ce rappel en marche, un sprite reste tourne vers sa derniere cible et
## avance a l'envers (l'effet "moonwalk").
func _set_facing(right: bool) -> void:
	if sprite == null:
		return
	var wanted_flip := not right
	if sprite.flip_h == wanted_flip:
		return
	sprite.flip_h = wanted_flip
	_apply_sprite_offset()

func _physics_process(delta: float) -> void:
	if current_state == State.DIE:
		_update_die_animation(delta)
		return
	
	_update_statuses(delta)

	# Archetype de soutien : soigne la ligne au lieu de combattre.
	if unit_data and unit_data.is_support:
		_update_animation(delta)
		_support_logic(delta)
		return

	_check_environment_and_targets()
	if current_state == State.WALK and _reached_opposing_base():
		_set_state(State.ATTACK)
	_update_animation(delta)
	
	match current_state:
		State.WALK:
			_set_facing(facing_direction >= 0.0)
			velocity.x = facing_direction * _walk_speed() * _move_speed_mult()
			# L'allie devant soi tient sa place : on attend derriere lui au lieu
			# de se superposer a lui. Apres BLOCKED_GIVE_UP secondes, on avance
			# quand meme : un embouteillage ne doit jamais figer une vague.
			_ignore_ally_time = maxf(0.0, _ignore_ally_time - delta)
			if _ignore_ally_time <= 0.0 and _ally_ahead() != null:
				velocity.x = 0.0
				if _anti_jam_enabled():
					_blocked_time += delta
					if _blocked_time >= BLOCKED_GIVE_UP:
						_blocked_time = 0.0
						_ignore_ally_time = BLOCKED_IGNORE_TIME
				_hold_walk_pose()
			else:
				_blocked_time = 0.0
			move_and_slide()
			_update_depth_sort()
		State.IDLE:
			velocity = Vector2.ZERO
		State.ATTACK:
			velocity = Vector2.ZERO
			_handle_attack_logic(delta)

func _update_depth_sort() -> void:
	z_index = clampi(roundi(global_position.y), -4095, 4095)
	sprite.z_as_relative = false
	sprite.z_index = z_index + 1

func _get_opposing_base() -> BaseFortress:
	var scene = get_tree().current_scene
	if not scene:
		return null
	var base_path = "Bases/EnemyBase" if team == GameManager.Team.PLAYER else "Bases/PlayerBase"
	return scene.get_node_or_null(base_path) as BaseFortress

func _reached_opposing_base() -> bool:
	var opposing_base = _get_opposing_base()
	if not opposing_base:
		return false
	var base_center = opposing_base.global_position + opposing_base.hitbox_offset
	var half_size = opposing_base.hitbox_size * 0.5
	var forward_distance = (base_center.x - global_position.x) * facing_direction
	return forward_distance >= -half_size.x and forward_distance <= half_size.x + 12.0 and absf(base_center.y - global_position.y) <= half_size.y + 25.0

## Distance de contact : l'unite s'arrete des que l'ennemi est a portee, au
## lieu de continuer a avancer (l'ancien +20 px faisait frapper dans le vide).
func _engage_distance(range_dist: float) -> float:
	return maxf(range_dist, 24.0)

## Ecart minimal entre deux allies de la meme voie. Sans lui, les unites d'une
## meute s'empilent au pixel pres : une seule silhouette (et une seule barre de
## vie) represente plusieurs loups, et la mort de celui du dessous passe
## inapercue sous les autres qui continuent de frapper.
const ALLY_SPACING := 22.0
# Anti-embouteillage : une unite qui attend un allie depuis BLOCKED_GIVE_UP
# secondes avance quand meme pendant BLOCKED_IGNORE_TIME. Une colonne bloquee
# ne doit jamais figer une vague entiere.
const BLOCKED_GIVE_UP := 1.2
const BLOCKED_IGNORE_TIME := 0.8
var _blocked_time := 0.0
var _ignore_ally_time := 0.0

## L'anti-embouteillage ne s'applique qu'au mode divin. En campagne, une
## unite continue d'attendre son allie sans jamais le traverser.
func _anti_jam_enabled() -> bool:
	return GlobalVariables != null and bool(GlobalVariables.divine_mode)

## Allie le plus proche devant soi dans la voie, a moins de ALLY_SPACING.
func _ally_ahead() -> UnitBase:
	var scene = get_tree().current_scene
	if scene == null:
		return null
	var container_path := "Lane/PlayerUnits" if team == GameManager.Team.PLAYER else "Lane/EnemyUnits"
	var container = scene.get_node_or_null(container_path)
	if container == null:
		return null
	var nearest: UnitBase = null
	var nearest_distance := INF
	for ally in container.get_children():
		if not is_instance_valid(ally) or not (ally is UnitBase) or ally == self:
			continue
		if ally.current_state == State.DIE:
			continue
		# Les voies sont espacees d'environ 20 px : au-dela, c'est une autre voie.
		if absf(ally.global_position.y - global_position.y) > 14.0:
			continue
		var forward_distance: float = (ally.global_position.x - global_position.x) * facing_direction
		if forward_distance <= 0.0 or forward_distance > ALLY_SPACING:
			continue
		if forward_distance < nearest_distance:
			nearest_distance = forward_distance
			nearest = ally
	return nearest

## Ennemi le plus proche dans la voie, a moins de `limit` pixels.
func _nearest_enemy_in(limit: float) -> Node2D:
	var battle_scene = get_tree().current_scene
	if battle_scene == null:
		return null
	var enemy_container_path = "Lane/EnemyUnits" if team == GameManager.Team.PLAYER else "Lane/PlayerUnits"
	var enemy_container = battle_scene.get_node_or_null(enemy_container_path)
	if enemy_container == null:
		return null
	var nearest: Node2D = null
	var nearest_distance: float = INF
	for col in enemy_container.get_children():
		if not is_instance_valid(col) or not (col is UnitBase) or col.current_state == State.DIE:
			continue
		var horizontal_distance = absf(col.global_position.x - global_position.x)
		var vertical_distance = absf(col.global_position.y - global_position.y)
		# Les melees ne se bloquent que dans la meme voie (dy <= 14), les
		# distances peuvent viser d'une voie a l'autre (dy <= 45).
		var max_allowed_dy = 45.0 if (unit_data and unit_data.is_ranged) else 14.0
		if horizontal_distance > limit or vertical_distance > max_allowed_dy:
			continue
		if horizontal_distance < nearest_distance:
			nearest_distance = horizontal_distance
			nearest = col
	return nearest

func _check_environment_and_targets() -> void:
	var range_dist = unit_data.attack_range if unit_data else 50.0
	# Search enemy in the same lane (or close vertical alignment)
	var nearest_enemy: Node2D = _nearest_enemy_in(_engage_distance(range_dist))
	var nearest_distance: float = INF
	if nearest_enemy:
		nearest_distance = absf(nearest_enemy.global_position.x - global_position.x)

	var opposing_base = _get_opposing_base()
	if opposing_base:
		var base_center = opposing_base.global_position + opposing_base.hitbox_offset
		var base_half_size = opposing_base.hitbox_size * 0.5
		var base_forward_distance = (base_center.x - global_position.x) * facing_direction
		var base_vertical_distance = absf(base_center.y - global_position.y)
		var base_attack_reach = range_dist + base_half_size.x
		var base_in_attack_range = base_forward_distance >= -base_half_size.x and base_forward_distance <= base_attack_reach and base_vertical_distance <= base_half_size.y + 25.0
		if base_in_attack_range and (nearest_distance == INF or absf(base_forward_distance) <= nearest_distance):
			nearest_enemy = opposing_base

	if nearest_enemy:
		target_node = nearest_enemy
		if current_state != State.ATTACK:
			_set_state(State.ATTACK)
		_face_towards(nearest_enemy.global_position.x)
		return

	if current_state == State.ATTACK:
		target_node = null
		_set_state(State.WALK)

func _handle_attack_logic(delta: float) -> void:
	if not target_node or not is_instance_valid(target_node):
		_set_state(State.WALK)
		return
		
	if target_node is UnitBase and target_node.current_state == State.DIE:
		target_node = null
		_set_state(State.WALK)
		return
	
	# Ne frappe que sous sa portee : si la cible s'est eloignee, on repart.
	if target_node is UnitBase and unit_data:
		var reach: float = unit_data.attack_range + 12.0
		if global_position.distance_to(target_node.global_position) > reach:
			target_node = null
			_set_state(State.WALK)
			return
	
	attack_timer += delta * _action_speed_mult()
	var cooldown = unit_data.attack_cooldown if unit_data else 1.0
	
	if attack_timer >= cooldown:
		attack_timer = 0.0
		anim_frame = 0
		has_dealt_damage = false
		_play_attack_sound()
	
	# Deal damage midway through attack animation
	var total_atk_frames = unit_data.attack_frames if unit_data else 8
	var trigger_frame = total_atk_frames / 2
	if anim_frame >= trigger_frame and not has_dealt_damage:
		has_dealt_damage = true
		combat_component.perform_attack(self, target_node)

func _update_animation(delta: float) -> void:
	if not unit_data:
		return
		
	anim_timer += delta
	var frame_duration = 1.0 / anim_fps
	
	if anim_timer >= frame_duration:
		anim_timer = 0.0
		anim_frame += 1
		
		match current_state:
			State.WALK:
				if anim_frame >= unit_data.walk_frames:
					anim_frame = 0
				sprite.frame = anim_frame
			State.ATTACK:
				if anim_frame >= unit_data.attack_frames:
					anim_frame = unit_data.attack_frames - 1
				sprite.frame = anim_frame

func _update_die_animation(delta: float) -> void:
	if not unit_data or not unit_data.texture_death:
		queue_free()
		return
		
	anim_timer += delta
	var frame_duration = 1.0 / 10.0
	
	if anim_timer >= frame_duration:
		anim_timer = 0.0
		anim_frame += 1
		if anim_frame >= unit_data.death_frames:
			queue_free()
		else:
			sprite.frame = anim_frame

func _set_state(new_state: State) -> void:
	if current_state == new_state:
		return
	current_state = new_state
	anim_frame = 0
	anim_timer = 0.0
	# La planche precedente laissait un index de frame hors de la nouvelle
	# (frame 8 de marche -> planche de mort a 2 frames) : la mort s'affichait
	# sur une frame vide, donc l'unite semblait disparaitre sans mourir.
	if sprite != null:
		sprite.frame = 0
	
	if not unit_data:
		return
		
	match current_state:
		State.WALK:
			sprite.texture = unit_data.texture_walk
			sprite.hframes = unit_data.walk_frames
		State.ATTACK:
			sprite.texture = unit_data.texture_attack
			sprite.hframes = unit_data.attack_frames
			attack_timer = unit_data.attack_cooldown
			has_dealt_damage = false
		State.DIE:
			sprite.texture = unit_data.texture_death
			sprite.hframes = unit_data.death_frames
			_play_die_sound()
	# La barre suit le haut mesure de la feuille courante (marche / attaque).
	queue_redraw()

func _play_attack_sound() -> void:
	if attack_sounds.size() > 0:
		var snd = attack_sounds[randi() % attack_sounds.size()]
		sfx_attack.stream = snd
		sfx_attack.pitch_scale = randf_range(0.9, 1.1)
		sfx_attack.play()

func _play_die_sound() -> void:
	if die_sounds.size() > 0:
		var snd = die_sounds[randi() % die_sounds.size()]
		sfx_die.stream = snd
		sfx_die.pitch_scale = randf_range(0.85, 1.15)
		sfx_die.play()

func _on_health_changed(_cur: int, _max: int) -> void:
	# Subtle white flash feedback on hit
	var tween = create_tween()
	tween.tween_property(sprite, "modulate", Color(2.5, 2.5, 2.5), 0.06)
	tween.tween_property(sprite, "modulate", Color(1.0, 1.0, 1.0), 0.08)
	queue_redraw()

func _on_died() -> void:
	_set_state(State.DIE)
	var bounty: int = roundi((unit_data.gold_bounty if unit_data else 10) * bounty_multiplier * enemy_level_bounty_multiplier) if team == GameManager.Team.ENEMY else (unit_data.gold_bounty if unit_data else 10)
	Events.unit_died.emit(self, team, bounty)
	
	# Credit gold to opposing team
	if team == GameManager.Team.ENEMY:
		EconomyManager.add_gold(GameManager.Team.PLAYER, bounty)
	else:
		EconomyManager.add_gold(GameManager.Team.ENEMY, bounty)

## Vitesse de marche de base, multiplicateurs ennemis inclus.
func _walk_speed() -> float:
	if unit_data == null:
		return 60.0
	return unit_data.move_speed * (enemy_speed_multiplier if team == GameManager.Team.ENEMY else 1.0)

## Ralentissement : fraction de vitesse retiree. La petrification fige l'unite.
func _move_speed_mult() -> float:
	if _status_times.has(UnitData.Status.PETRIFY):
		return 0.0
	return clampf(1.0 - float(_status_power.get(UnitData.Status.SLOW, 0.0)), 0.0, 1.0)

## Cadence d'attaque : le ralentissement ralentit aussi les attaques.
func _action_speed_mult() -> float:
	if _status_times.has(UnitData.Status.PETRIFY):
		return 0.0
	return clampf(1.0 - float(_status_power.get(UnitData.Status.SLOW, 0.0)), 0.0, 1.0)

## Applique un effet de statut. Un nouveau tir rafraichit la duree sans
## empiler les degats.
func apply_status(kind: int, duration: float, power: float) -> void:
	if kind == UnitData.Status.NONE or duration <= 0.0 or is_dying:
		return
	_status_times[kind] = maxf(float(_status_times.get(kind, 0.0)), duration)
	_status_power[kind] = power
	match kind:
		UnitData.Status.SLOW:
			if _slow_vfx == null or not is_instance_valid(_slow_vfx):
				_slow_vfx = StatusVfx.play_loop(self, "slow", _vfx_anchor(), _vfx_height())
		UnitData.Status.BURN:
			if _burn_vfx == null or not is_instance_valid(_burn_vfx):
				_burn_vfx = StatusVfx.play_loop(self, "burn", _vfx_anchor(), _vfx_height())
		UnitData.Status.PETRIFY:
			StatusVfx.play_once(self, "petrify", _vfx_anchor(), _vfx_height())

## Centre du corps dessine, en coordonnees locales de l'unite. Les effets
## etaient poses a l'origine (les pieds) : la flamme se retrouvait a moitie sous
## la route, hors de la voie.
func _vfx_anchor() -> Vector2:
	var bounds := _sprite_bounds()
	if sprite == null or sprite.texture == null or bounds.size.y <= 0.0:
		return Vector2.ZERO
	var cell_h := float(sprite.texture.get_height())
	var center_y := bounds.position.y + bounds.size.y * 0.5
	return Vector2(0.0, sprite.position.y + (center_y - cell_h * 0.5) * sprite.scale.y)

## Hauteur du corps dessine en pixels monde : la taille que l'effet doit faire.
func _vfx_height() -> float:
	var bounds := _sprite_bounds()
	if bounds.size.y <= 0.0:
		return 0.0
	return bounds.size.y * sprite.scale.y

func _sprite_bounds() -> Rect2:
	if sprite == null or sprite.texture == null:
		return Rect2()
	return _art_bounds_px(sprite.texture)

func _update_statuses(delta: float) -> void:
	if _status_times.is_empty():
		return
	for kind in _status_times.keys():
		var remaining := float(_status_times[kind]) - delta
		if remaining > 0.0:
			_status_times[kind] = remaining
			continue
		_status_times.erase(kind)
		_status_power.erase(kind)
		if kind == UnitData.Status.BURN and _burn_vfx and is_instance_valid(_burn_vfx):
			_burn_vfx.queue_free()
			_burn_vfx = null
		elif kind == UnitData.Status.SLOW and _slow_vfx and is_instance_valid(_slow_vfx):
			_slow_vfx.queue_free()
			_slow_vfx = null
	# Brulure : degats dans le temps, sans reduction d'armure.
	if _status_times.has(UnitData.Status.BURN):
		_burn_timer += delta
		while _burn_timer >= STATUS_TICK:
			_burn_timer -= STATUS_TICK
			health_component.take_direct_damage(roundi(float(_status_power.get(UnitData.Status.BURN, 0.0)) * STATUS_TICK))

## Le soutien avance avec la ligne et soigne l'allié le plus abime a portee.
func _support_logic(delta: float) -> void:
	if unit_data == null:
		return
	# Arrive a la base adverse, le soutien attaque comme n'importe quelle unite.
	if _reached_opposing_base():
		target_node = _get_opposing_base()
		if current_state != State.ATTACK:
			_set_state(State.ATTACK)
		_handle_attack_logic(delta)
		return
	if current_state == State.ATTACK:
		target_node = null
		_set_state(State.WALK)
	_heal_timer += delta
	if _heal_timer >= unit_data.heal_interval:
		var ally := _find_wounded_ally()
		if ally != null:
			_heal_timer = 0.0
			_heal_ally(ally)
	# Un soutien n'attaque pas les unites, mais il ne les traverse pas non
	# plus : il s'arrete devant l'ennemi qui lui fait face et continue de
	# soigner au lieu de marcher au travers de la ligne.
	_set_facing(facing_direction >= 0.0)
	if _nearest_enemy_in(_engage_distance(unit_data.attack_range)) != null:
		velocity = Vector2.ZERO
		_hold_walk_pose()
		return
	_ignore_ally_time = maxf(0.0, _ignore_ally_time - delta)
	if _ignore_ally_time <= 0.0 and _ally_ahead() != null:
		velocity = Vector2.ZERO
		if _anti_jam_enabled():
			_blocked_time += delta
			if _blocked_time >= BLOCKED_GIVE_UP:
				_blocked_time = 0.0
				_ignore_ally_time = BLOCKED_IGNORE_TIME
		_hold_walk_pose()
		return
	_blocked_time = 0.0
	velocity.x = facing_direction * _walk_speed() * _move_speed_mult()
	move_and_slide()
	_update_depth_sort()

## Immobile mais toujours en etat WALK (l'unite garde sa feuille de marche) :
## on fige la premiere image, sinon elle "marche sur place" devant l'ennemi.
func _hold_walk_pose() -> void:
	anim_frame = 0
	anim_timer = 0.0
	if sprite != null:
		sprite.frame = 0

func _find_wounded_ally() -> UnitBase:
	if unit_data == null or unit_data.heal_radius <= 0.0:
		return null
	var scene = get_tree().current_scene
	if scene == null:
		return null
	var container_path := "Lane/PlayerUnits" if team == GameManager.Team.PLAYER else "Lane/EnemyUnits"
	var container = scene.get_node_or_null(container_path)
	if container == null:
		return null
	var best: UnitBase = null
	var best_ratio := 0.95
	for ally in container.get_children():
		if not (ally is UnitBase) or ally == self or ally.current_state == State.DIE:
			continue
		var ratio := float(ally.health_component.current_health) / maxf(1.0, float(ally.health_component.max_health))
		if ratio >= best_ratio:
			continue
		if ally.global_position.distance_to(global_position) > unit_data.heal_radius:
			continue
		best_ratio = ratio
		best = ally
	return best

func _heal_ally(ally: UnitBase) -> void:
	if unit_data == null or unit_data.heal_amount <= 0:
		return
	ally.health_component.heal(unit_data.heal_amount)
	StatusVfx.play_once(ally, "heal", ally._vfx_anchor(), ally._vfx_height() * 0.9)

## Cache des bornes d'art par feuille : une mesure par texture, pas par frame.
## Cache des bornes d'art par feuille (Rect2 en pixels de cellule).
static var _art_top_cache: Dictionary = {}

## Union des pixels opaques de la feuille (toutes les frames), en pixels de
## cellule. Sert a poser la barre de vie au-dessus du dessin reel et a
## dimensionner les effets sur le corps : une hauteur fixe tombait dans le corps
## des unites courtes, et sprite_scale envoyait des flammes enormes.
func _art_bounds_px(tex: Texture2D) -> Rect2:
	var key := tex.resource_path
	if _art_top_cache.has(key):
		return _art_top_cache[key]
	var union := Rect2()
	var img: Image = tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		var frames: int = maxi(1, sprite.hframes)
		var cell_w := float(img.get_width()) / float(frames)
		var cell_h := float(img.get_height())
		var first := true
		for f in frames:
			var region := img.get_region(Rect2i(int(cell_w * f), 0, int(cell_w), int(cell_h)))
			var used := region.get_used_rect()
			if used.size == Vector2i.ZERO:
				continue
			var r := Rect2(Vector2(used.position) + Vector2(cell_w * f, 0.0), Vector2(used.size))
			union = r if first else union.merge(r)
			first = false
	_art_top_cache[key] = union
	return union

func _draw() -> void:
	if current_state == State.DIE or not health_component:
		return
	
	# Barre de vie ancree sur le haut MESURE du sprite, pas a 38 px fixes.
	var top_local := 0.0
	if sprite.texture:
		var cell_h := float(sprite.texture.get_height())
		top_local = sprite.position.y + (_art_bounds_px(sprite.texture).position.y - cell_h * 0.5) * sprite.scale.y
	var bar_w = 36.0 * depth_scale_mult
	var bar_h = 4.0
	var bar_x = -bar_w / 2.0
	var bar_y = top_local - (6.0 * depth_scale_mult)
	
	draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), Color(0.1, 0.1, 0.1, 0.8))
	var pct = float(health_component.current_health) / float(max(1, health_component.max_health))
	var bar_color = Color(0.2, 0.8, 0.3) if team == 0 else Color(0.9, 0.25, 0.25)
	draw_rect(Rect2(bar_x, bar_y, bar_w * pct, bar_h), bar_color)
