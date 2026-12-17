extends Node

var current_level: int = 1
var current_wave: int = 1
var is_wave_active: bool = false
var is_wave_transitioning: bool = false
var spawn_timer: float = 0.0
var wave_enemies_spawned: int = 0
var wave_spawn_cursor: int = 0
var wave_base_composition: Array = []
var wave_remaining_composition: Array = []
var max_enemies_for_wave: int = 8
var live_enemy_count: int = 0
var wave_clear_pending: bool = false
var phase_timer: float = 0.0
var ai_phase: int = 0
var _previous_pressure_difference: float = 0.0
var stage_generation: int = 0

const PHASE_DURATION := 32.0
const MAX_LIVE_ENEMIES := 9

# --- Mode divin ---
# Vagues sans fin : aucun plafond de vague, la partie s'arrete seulement quand
# un portail tombe. Le niveau passe de 1 a 2 puis 3 quand le portail ennemi a
# perdu 33 % puis 66 % de ses PV. A partir de DIVINE_BOSS_ONLY_WAVE, seuls les
# boss des trois niveaux apparaissent.
const DIVINE_LEVEL_DAMAGE_THRESHOLDS: Array = [0.33, 0.66]
## Tolerance des seuils : 1 - 1675/2500 vaut 0.32999... en flottant.
const DIVINE_THRESHOLD_EPSILON := 0.0005
const DIVINE_BOSS_ONLY_WAVE := 6
## Mode divin : la campagne Impossible a ete durcie (PV ennemis x1.5) pour
## tenir sa propre cible. Le mode divin garde une base de PV plus douce,
## sinon les premieres vagues deviennent infranchissables. Calibre avec
## test/simulate_divine.gd (cible 30 % +/- 7.5 points).
const DIVINE_ENEMY_HEALTH_SCALE := 0.710
const DIVINE_HEALTH_GROWTH := 1.07
const DIVINE_DAMAGE_GROWTH := 1.06
const DIVINE_SPAWN_INTERVAL_BASE := 3.0
const DIVINE_SPAWN_INTERVAL_STEP := 0.06
const DIVINE_MIN_SPAWN_INTERVAL := 1.6
## Delai maximal, apres la derniere apparition, avant de lancer la vague
## suivante. Sans lui, un ennemi reste sur une voie ignoree et la vague ne se
## termine jamais : le spawn s'arrete et la partie devient triviale.
const DIVINE_WAVE_GRACE := 20.0
## Economie du mode divin : chaque vague qui contient un boss verse un bonus
## d'or et releve le revenu passif, pour que le joueur puisse suivre la montee
## des ennemis. Le bonus part au debut de la vague : verse seulement au spawn
## du boss, il arrivait apres le tiers de la vague, trop tard pour defendre.
const DIVINE_BOSS_GOLD_BASE := 40
const DIVINE_BOSS_GOLD_PER_WAVE := 12
const DIVINE_BOSS_INCOME_STEP := 2
const DIVINE_INCOME_BONUS_MAX := 18
var divine_wave_grace_timer: float = 0.0
var divine_income_bonus: int = 0

var divine_boss_pool: Array[Resource] = []

# --- Niveaux de difficulté (pour les statistiques des ennemis) ---
# Echelle etalonnee avec test/simulate_balance.gd (100 runs par configuration) :
# chaque cran durcit les ennemis et resserre l'economie, pour que les trois
# difficultes se distinguent sur plusieurs axes a la fois et pas seulement sur
# un point de bascule. Les PV ennemis portent l'essentiel de la separation ;
# en Impossible, le revenu passif reste au niveau de Difficile car les autres
# statistiques et les primes plus basses suffisent deja a creuser l'ecart.
# Valeurs cibles : Normal ~75%, Difficile ~50%, Impossible ~30% de victoires.
# Regenerer le rapport apres toute modification.
const DIFFICULTY := {
	0: {"health": 2.685, "damage": 1.500, "speed": 1.00, "interval": 0.472, "count": 1.286, "income": 1.0, "bounty": 0.78, "reward": 0.78},
	1: {"health": 2.706, "damage": 1.523, "speed": 1.04, "interval": 0.4655, "count": 1.2925, "income": 1.0, "bounty": 0.70, "reward": 0.70},
	2: {"health": 2.720, "damage": 1.532, "speed": 1.08, "interval": 0.464, "count": 1.294, "income": 1.0, "bounty": 0.62, "reward": 0.62}
}

# --- Revenus passifs ---
# Les valeurs par niveau + difficulté vivent uniquement dans
# EconomyManager.passive_income_config. Ne pas en dupliquer une copie ici :
# deux tables différentes donnaient deux revenus différents en jeu.

# Niveaux de difficulté
const DIFFICULTY_NAMES := {
	0: {"name": "Normal", "label": "Normal"},
	1: {"name": "Difficile", "label": "Difficile"},
	2: {"name": "Impossible", "label": "Impossible"}
}

const LEVEL_WAVES := {
	1: [[7, 2, 0], [8, 4, 0], [10, 5, 0]],
	2: [[8, 3, 0], [10, 7, 1], [12, 8, 1]],
	3: [[10, 5, 0], [12, 9, 1], [15, 11, 2]]
}

# Echelle de niveau, separee PV / degats. Etalonnee avec test/simulate_balance.gd
# (modele avec armure, focus et 3 unites de melee au front) :
# le niveau 1 etait trop facile en Difficile et Impossible (+7 % de PV),
# le niveau 3 touchait le haut de la bande Normal (+3 % de degats).
# Le niveau 2 a ete adouci cote chevalier solaire (PV 145, degats 22, armure 2) :
# 2 loups de givre ou 1 loup sanguinaire battent maintenant un chevalier en duel
# (3 loups maudits l'amenent a moins de 40 PV).
# Le niveau 3 compense par +2,2 % de PV.
const LEVEL_HEALTH_SCALER: Array = [1.07, 1.08, 1.247]
const LEVEL_DAMAGE_SCALER: Array = [1.0, 1.08, 1.2566]
const SPAWN_INTERVALS := {1: [3.2, 2.8, 2.4], 2: [2.9, 2.5, 2.2], 3: [2.6, 2.2, 1.9]}

var enemy_warrior_data: Resource
var enemy_archer_data: Resource
var enemy_boss_data: Resource

var level_names = {
	1: "The Underworld",
	2: "The Surface",
	3: "The Celestial Realm"
}

var wave_subtitles = {
	1: "SCOUTS",
	2: "ELITE BATTALION",
	3: "THE ROYAL ARMY"
}

func _ready() -> void:
	Events.game_state_changed.connect(_on_game_state_changed)
	Events.unit_died.connect(_on_unit_died)
	start_level(1)

## Charge le roster du niveau. Un roster incomplet retombe sur les unites
## d'origine : sans melee ni ranged, la vague ne pourrait plus avancer.
func _apply_enemy_roster(lvl: int) -> void:
	var level: int = clampi(lvl, 1, 3)
	var roster := UnitRosters.load_units(UnitRosters.ENEMY_BY_LEVEL.get(level, []))
	if roster.size() < 3:
		push_warning("WaveManager: roster ennemi incomplet au niveau %d, roster par defaut." % level)
		roster = UnitRosters.load_units(UnitRosters.FALLBACK_ENEMY)
	if roster.size() < 3:
		push_warning("WaveManager: aucun roster ennemi utilisable, roster precedent conserve.")
		return
	enemy_warrior_data = roster[0]
	enemy_archer_data = roster[1]
	enemy_boss_data = roster[2]

func _on_game_state_changed(_old_state: int, new_state: int) -> void:
	if new_state == GameManager.GameState.PLAYING:
		if is_divine():
			start_divine_mode()
		else:
			start_level(current_level)

## Vrai quand la partie courante est le mode divin (vagues sans fin).
func is_divine() -> bool:
	var global_vars := get_node_or_null("/root/GlobalVariables")
	if global_vars == null:
		return false
	return bool(global_vars.divine_mode)

func start_level(lvl: int) -> void:
	var global_vars := get_node_or_null("/root/GlobalVariables")
	if global_vars:
		global_vars.divine_mode = false
	stage_generation += 1
	is_wave_transitioning = false
	if lvl == 1:
		for enemy in get_tree().get_nodes_in_group("wave_enemy_units"):
			if is_instance_valid(enemy):
				enemy.remove_from_group("wave_enemy_units")
				enemy.queue_free()
		live_enemy_count = 0
	current_level = clamp(lvl, 1, 3)
	_apply_enemy_roster(current_level)
	# Reset apres avoir fixe le niveau : l'or de depart depend du niveau.
	if has_node("/root/EconomyManager"):
		EconomyManager.reset_for_level()
	current_wave = 1
	phase_timer = 0.0
	ai_phase = 0
	_previous_pressure_difference = 0.0
	divine_income_bonus = 0
	var lvl_name = level_names.get(current_level, "LEVEL " + str(current_level))
	Events.level_changed.emit(current_level, lvl_name)
	start_wave(1)

## Demarre une partie en mode divin : niveau 1, vague 1, puis vagues sans fin.
## Appelee par l'ecran de difficulte et par le redemarrage de partie.
func start_divine_mode() -> void:
	stage_generation += 1
	is_wave_transitioning = false
	for enemy in get_tree().get_nodes_in_group("wave_enemy_units"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("wave_enemy_units")
			enemy.queue_free()
	live_enemy_count = 0
	current_level = 1
	_apply_enemy_roster(current_level)
	_load_divine_boss_pool()
	# Reset apres avoir fixe le niveau : l'or de depart depend du niveau.
	if has_node("/root/EconomyManager"):
		EconomyManager.reset_for_level()
	current_wave = 1
	phase_timer = 0.0
	ai_phase = 0
	_previous_pressure_difference = 0.0
	divine_income_bonus = 0
	Events.level_changed.emit(current_level, level_names.get(current_level, "LEVEL 1"))
	start_wave(1)

## Le pool contient le boss de chaque niveau, sans doublon de ressource.
func _load_divine_boss_pool() -> void:
	divine_boss_pool.clear()
	var seen: Dictionary = {}
	for lvl in [1, 2, 3]:
		var roster := UnitRosters.load_units(UnitRosters.ENEMY_BY_LEVEL.get(lvl, []))
		if roster.size() < 3 or roster[2] == null:
			continue
		var boss: Resource = roster[2]
		var key: String = boss.resource_path
		if seen.has(key):
			continue
		seen[key] = true
		divine_boss_pool.append(boss)
	if divine_boss_pool.is_empty() and enemy_boss_data:
		divine_boss_pool.append(enemy_boss_data)

func _divine_boss_for_spawn() -> Resource:
	if divine_boss_pool.is_empty():
		return enemy_boss_data
	return divine_boss_pool[(wave_enemies_spawned + current_wave) % divine_boss_pool.size()]

func start_wave(w: int) -> void:
	stage_generation += 1
	is_wave_transitioning = false
	if is_divine():
		current_wave = maxi(1, w)
	else:
		current_wave = clampi(w, 1, 3)
	is_wave_active = true
	wave_enemies_spawned = 0
	wave_spawn_cursor = 0
	spawn_timer = 2.0 # First enemy appears after 2s
	live_enemy_count = _count_live_wave_enemies()
	wave_clear_pending = false
	phase_timer = 0.0
	ai_phase = mini(2, current_wave - 1)
	_previous_pressure_difference = 0.0
	divine_wave_grace_timer = 0.0
	
	max_enemies_for_wave = get_wave_enemy_count(current_level, current_wave)
	wave_base_composition = get_wave_composition(current_level, current_wave)
	wave_remaining_composition = wave_base_composition.duplicate()
	# Mode divin : le bonus de boss part avant le premier ennemi de la vague,
	# pour que le joueur puisse acheter une defense avec cet or.
	var boss_bonus := 0
	if is_divine() and int(wave_remaining_composition[2]) > 0:
		boss_bonus = _grant_divine_wave_boss_bonus()
	
	var lvl_name = level_names.get(current_level, "LEVEL " + str(current_level))
	var full_title: String
	if is_divine():
		var bonus_suffix := "" if boss_bonus <= 0 else " • BOSS +%dg" % boss_bonus
		full_title = "LVL %d %s: WAVE %d: %s%s" % [current_level, lvl_name, current_wave, _divine_wave_subtitle(current_wave), bonus_suffix]
	else:
		var wave_sub = wave_subtitles.get(current_wave, "ASSAULT")
		full_title = "LVL %d %s: WAVE %d/3: %s" % [current_level, lvl_name, current_wave, wave_sub]
	
	Events.wave_started.emit(current_wave, full_title)

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING or not is_wave_active or is_wave_transitioning:
		return
	
	live_enemy_count = _count_live_wave_enemies()
	var pressure_difference = _get_player_army_strength() - live_enemy_count * 1.5
	if absf(pressure_difference - _previous_pressure_difference) >= 2.0:
		_previous_pressure_difference = pressure_difference
		if pressure_difference >= 6.0:
			ai_phase = 2
		elif pressure_difference >= 3.0:
			ai_phase = maxi(ai_phase, 1)
		elif pressure_difference <= -3.0:
			ai_phase = 0
	
	phase_timer += delta
	if phase_timer >= PHASE_DURATION:
		phase_timer = 0.0
		if ai_phase == 0:
			ai_phase = 1
		elif ai_phase == 1:
			ai_phase = 2
	
	if wave_clear_pending:
		live_enemy_count = _count_live_wave_enemies()
		if live_enemy_count <= 0 and wave_enemies_spawned >= max_enemies_for_wave:
			_advance_wave()
			return
		# Mode divin : les survivants ne bloquent plus la vague suivante.
		if is_divine() and wave_enemies_spawned >= max_enemies_for_wave:
			divine_wave_grace_timer += delta
			if divine_wave_grace_timer >= DIVINE_WAVE_GRACE:
				_advance_wave()
		return
	
	if wave_enemies_spawned >= max_enemies_for_wave or live_enemy_count >= MAX_LIVE_ENEMIES:
		# Mode divin : le plafond d'ennemis vivants ne gele plus la vague.
		# Si le terrain reste plein 20 s, la vague suivante part quand meme.
		if is_divine() and wave_enemies_spawned > 0:
			divine_wave_grace_timer += delta
			if divine_wave_grace_timer >= DIVINE_WAVE_GRACE:
				_advance_wave()
		return

	spawn_timer += delta
	var spawn_interval = _get_spawn_interval()
	if spawn_timer >= spawn_interval:
		spawn_timer = 0.0
		_spawn_next_enemy()
		divine_wave_grace_timer = 0.0

## Surcharge d'etalonnage : vide en jeu. Elle permet a test/simulate_balance.gd
## de tester une echelle de difficulte candidate a travers exactement le meme
## chemin de lecture que le jeu, sans reecrire ce fichier entre deux essais.
## DIFFICULTY reste la source de verite des valeurs livrees.
var difficulty_override: Dictionary = {}

func get_difficulty_value(key: String) -> float:
	var difficulty_index: int = clampi(int(GlobalVariables.current_difficulty), 0, 2)
	if difficulty_override.has(difficulty_index):
		var override_row: Dictionary = difficulty_override[difficulty_index]
		if override_row.has(key):
			return float(override_row[key])
	return float(DIFFICULTY[difficulty_index][key])

func get_wave_composition(level: int, wave: int) -> Array:
	if is_divine():
		return get_divine_wave_composition(wave)
	var row: Array = LEVEL_WAVES[clampi(level, 1, 3)][clampi(wave, 1, 3) - 1]
	var count_mult := get_difficulty_value("count")
	var result: Array = []
	for base_count in row:
		result.append(maxi(1, roundi(base_count * count_mult)) if base_count > 0 else 0)
	return result

func get_wave_enemy_count(level: int, wave: int) -> int:
	var total := 0
	for count in get_wave_composition(level, wave):
		total += count
	return total

func get_enemy_stat_multiplier(stat: String, level: int = -1) -> float:
	var lvl := clampi(current_level if level <= 0 else level, 1, 3)
	var base_mult := get_difficulty_value(stat)
	if stat in ["health", "damage"]:
		var level_scaler: float = float(LEVEL_HEALTH_SCALER[lvl - 1]) if stat == "health" else float(LEVEL_DAMAGE_SCALER[lvl - 1])
		var mult: float = base_mult * level_scaler
		# Mode divin : base de PV propre, puis chaque vague durcit les
		# ennemis sans plafond.
		if is_divine():
			if stat == "health":
				mult *= DIVINE_ENEMY_HEALTH_SCALE
			mult *= get_divine_wave_multiplier(stat)
		return mult
	return base_mult

func get_meteor_damage(is_boss: bool = false, level: int = -1, difficulty: int = -1) -> int:
	var lvl := clampi(current_level if level <= 0 else level, 1, 3)
	var diff := clampi(int(GlobalVariables.current_difficulty) if difficulty < 0 and GlobalVariables and "current_difficulty" in GlobalVariables else (0 if difficulty < 0 else difficulty), 0, 2)
	# Degats releves de 50% : un meteor doit vraiment vider un groupe d'ennemis.
	if is_boss:
		var base_boss := 120.0 + float(lvl) * 22.5
		var boss_diff_mult := 1.0 + float(diff) * 0.15
		return roundi(base_boss * boss_diff_mult)
	else:
		var base_regular := 90.0 + float(lvl) * 45.0
		var diff_mult := 1.0 + float(diff) * 0.10
		return roundi(base_regular * diff_mult)

func get_meteor_cooldown(level: int = -1, difficulty: int = -1) -> float:
	var lvl := clampi(current_level if level <= 0 else level, 1, 3)
	var diff := clampi(int(GlobalVariables.current_difficulty) if difficulty < 0 and GlobalVariables and "current_difficulty" in GlobalVariables else (0 if difficulty < 0 else difficulty), 0, 2)
	var base_cooldown: float = 20.0 + float(lvl) * 2.0
	var diff_add: float = float(diff) * 3.0
	return base_cooldown + diff_add

func get_wave_spawn_interval(level: int, wave: int) -> float:
	if is_divine():
		return get_divine_wave_spawn_interval(wave)
	return float(SPAWN_INTERVALS[clampi(level, 1, 3)][clampi(wave, 1, 3) - 1]) * get_difficulty_value("interval")

func _get_spawn_interval() -> float:
	var base_interval := get_wave_spawn_interval(current_level, current_wave)
	var phase_factor: float = [1.1, 1.0, 0.9][ai_phase]
	var pressure_adjustment := clampf((_get_player_army_strength() - live_enemy_count * 1.5) * 0.035, -0.1, 0.1)
	return clampf(base_interval * phase_factor * (1.0 - pressure_adjustment) + randf_range(-0.25, 0.25), 1.6, 5.2)

func _get_player_army_strength() -> float:
	var count := 0
	for unit in get_tree().get_nodes_in_group("player_units"):
		if unit is UnitBase and is_instance_valid(unit) and unit.current_state != UnitBase.State.DIE:
			count += 1
	return float(count)

func _spawn_next_enemy() -> void:
	if wave_enemies_spawned >= max_enemies_for_wave or _count_live_wave_enemies() >= MAX_LIVE_ENEMIES:
		return
	var enemy_data = _choose_enemy_unit()
	if not enemy_data:
		return
	live_enemy_count = _count_live_wave_enemies() + 1
	wave_enemies_spawned += 1
	Events.unit_spawn_requested.emit(enemy_data, GameManager.Team.ENEMY)
	if wave_enemies_spawned >= max_enemies_for_wave:
		wave_clear_pending = true

func _choose_enemy_unit() -> Resource:
	var composition := wave_remaining_composition
	# Vague de boss (mode divin) : plus aucune unite standard, uniquement les
	# boss des trois niveaux.
	if is_divine() and composition.size() >= 3 and int(composition[0]) + int(composition[1]) <= 0 and int(composition[2]) > 0:
		composition[2] -= 1
		wave_spawn_cursor += 1
		return _divine_boss_for_spawn()
	if composition[2] > 0 and wave_enemies_spawned >= int(max_enemies_for_wave / 3.0) and enemy_boss_data:
		composition[2] -= 1
		return enemy_boss_data
	var non_boss_total: int = composition[0] + composition[1]
	if non_boss_total <= 0:
		return enemy_boss_data
	var original_non_boss_total: int = wave_base_composition[0] + wave_base_composition[1]
	var warrior_threshold: int = roundi(float(wave_spawn_cursor + 1) * float(wave_base_composition[0]) / float(original_non_boss_total))
	var previous_threshold: int = roundi(float(wave_spawn_cursor) * float(wave_base_composition[0]) / float(original_non_boss_total))
	var choose_warrior: bool = bool(warrior_threshold > previous_threshold) and bool(int(composition[0]) > 0)
	if choose_warrior:
		composition[0] -= 1
		wave_spawn_cursor += 1
		return enemy_warrior_data
	composition[1] -= 1
	wave_spawn_cursor += 1
	return enemy_archer_data

func _on_unit_died(unit: Node2D, team: int, _bounty: int) -> void:
	if team == GameManager.Team.ENEMY and unit.is_in_group("wave_enemy_units"):
		unit.remove_from_group("wave_enemy_units")
		live_enemy_count = _count_live_wave_enemies()
		if not is_wave_transitioning and live_enemy_count <= 0 and wave_enemies_spawned >= max_enemies_for_wave:
			wave_clear_pending = true
	if team == GameManager.Team.PLAYER and unit.is_in_group("player_units"):
		unit.remove_from_group("player_units")

func _count_live_wave_enemies() -> int:
	var count := 0
	for unit in get_tree().get_nodes_in_group("wave_enemy_units"):
		if unit is UnitBase and is_instance_valid(unit) and unit.current_state != UnitBase.State.DIE:
			count += 1
	return count

func get_wave_clear_reward(level: int, wave: int) -> int:
	var base_reward := 15 + wave * 12 + level * 5
	var mult: float = get_difficulty_value("reward")
	return maxi(5, roundi(float(base_reward) * mult))

func get_level_clear_reward(level: int) -> int:
	var base_reward := 50 + level * 15
	var mult: float = get_difficulty_value("reward")
	return maxi(15, roundi(float(base_reward) * mult))

func _advance_wave() -> void:
	is_wave_transitioning = true
	wave_clear_pending = false
	var cleared_level = current_level
	var cleared_wave = current_wave
	var transition_generation = stage_generation
	# Mode divin : pas de fin apres 3 vagues. Seule la destruction d'un
	# portail arrete la partie ; le niveau avance avec les degats du portail.
	if is_divine():
		EconomyManager.add_gold(GameManager.Team.PLAYER, get_wave_clear_reward(cleared_level, cleared_wave))
		await get_tree().create_timer(1.0).timeout
		if stage_generation != transition_generation:
			return
		if GameManager.current_state != GameManager.GameState.PLAYING:
			is_wave_transitioning = false
			return
		is_wave_transitioning = false
		start_wave(cleared_wave + 1)
		return
	var next_wave = current_wave + 1
	var next_level = current_level + 1
	if current_wave < 3:
		EconomyManager.add_gold(GameManager.Team.PLAYER, get_wave_clear_reward(current_level, current_wave))
	elif current_level < 3:
		EconomyManager.add_gold(GameManager.Team.PLAYER, get_level_clear_reward(current_level))
	else:
		is_wave_active = false
		is_wave_transitioning = false
		GameManager.change_state(GameManager.GameState.VICTORY)
		return

	await get_tree().create_timer(1.5).timeout
	if stage_generation != transition_generation:
		return
	if GameManager.current_state != GameManager.GameState.PLAYING or current_level != cleared_level:
		is_wave_transitioning = false
		return
	is_wave_transitioning = false
	if cleared_wave < 3:
		start_wave(next_wave)
	else:
		start_level(next_level)

# --- Mode divin : vagues sans fin et paliers de niveau ---

## Composition d'une vague divine. La taille monte doucement, puis les unites
## standard disparaissent au profit des boss des trois niveaux.
func get_divine_wave_composition(wave: int) -> Array:
	var w := maxi(1, wave)
	if w >= DIVINE_BOSS_ONLY_WAVE:
		return [0, 0, mini(6, 3 + int((w - DIVINE_BOSS_ONLY_WAVE) / 2))]
	var melee := 7 + w
	var archer := 1 + int(w / 2)
	var boss := 0
	if w >= 4:
		boss = 1 + int((w - 4) / 4)
	return [melee, archer, boss]

## Multiplicateur de statistique par vague, sans plafond.
func get_divine_wave_multiplier(stat: String) -> float:
	var w := maxi(1, current_wave)
	match stat:
		"health":
			return pow(DIVINE_HEALTH_GROWTH, float(w - 1))
		"damage":
			return pow(DIVINE_DAMAGE_GROWTH, float(w - 1))
	return 1.0

## Les apparitions s'accelerent avec les vagues, sans descendre sous la borne
## de securite du mode normal.
func get_divine_wave_spawn_interval(wave: int) -> float:
	var w := maxi(1, wave)
	var base := clampf(DIVINE_SPAWN_INTERVAL_BASE - DIVINE_SPAWN_INTERVAL_STEP * float(w - 1), DIVINE_MIN_SPAWN_INTERVAL, DIVINE_SPAWN_INTERVAL_BASE)
	return base * get_difficulty_value("interval")

func _divine_wave_subtitle(wave: int) -> String:
	var w := maxi(1, wave)
	if w >= DIVINE_BOSS_ONLY_WAVE:
		return "TITANS"
	if w < 3:
		return String(wave_subtitles.get(w, "ASSAULT"))
	if w < 7:
		return "ASCENDED HOST"
	return "ROYAL ARMY"

## Bonus verse au debut d'une vague de boss en mode divin : or immediat et
## revenu passif permanent. Le montant suit la vague, le revenu est plafonne.
## Renvoie l'or verse, pour l'annoncer dans le bandeau de vague.
func _grant_divine_wave_boss_bonus() -> int:
	var gold_bonus := get_divine_boss_gold_bonus(current_wave)
	EconomyManager.add_gold(GameManager.Team.PLAYER, gold_bonus)
	divine_income_bonus = mini(divine_income_bonus + DIVINE_BOSS_INCOME_STEP, DIVINE_INCOME_BONUS_MAX)
	return gold_bonus

## Or immediat donne par un boss a la vague `wave` (negative = vague courante).
func get_divine_boss_gold_bonus(wave: int = -1) -> int:
	var w := maxi(1, current_wave if wave < 0 else wave)
	return DIVINE_BOSS_GOLD_BASE + DIVINE_BOSS_GOLD_PER_WAVE * (w - 1)

## Revenu passif gagne grace aux boss divins, en or par seconde.
func get_divine_income_bonus() -> int:
	return divine_income_bonus if is_divine() else 0

## Appele a chaque coup encaisse par un portail (voir battle_field.gd).
## En mode divin, les degats sur le portail ennemi font avancer le niveau :
## 33 % de PV perdus donnent le niveau 2, 66 % donnent le niveau 3.
func on_base_damaged(team: int, current_hp: int, max_hp: int) -> void:
	if not is_divine() or team != GameManager.Team.ENEMY or max_hp <= 0:
		return
	var damage_fraction := 1.0 - float(current_hp) / float(max_hp)
	var target_level := 1
	if damage_fraction >= float(DIVINE_LEVEL_DAMAGE_THRESHOLDS[1]) - DIVINE_THRESHOLD_EPSILON:
		target_level = 3
	elif damage_fraction >= float(DIVINE_LEVEL_DAMAGE_THRESHOLDS[0]) - DIVINE_THRESHOLD_EPSILON:
		target_level = 2
	# Un palier a la fois : le joueur voit chaque monde s'ouvrir.
	while current_level < target_level:
		_advance_divine_level(current_level + 1)

func _advance_divine_level(new_level: int) -> void:
	current_level = clampi(new_level, 1, 3)
	_apply_enemy_roster(current_level)
	Events.level_changed.emit(current_level, level_names.get(current_level, "LEVEL %d" % current_level))
