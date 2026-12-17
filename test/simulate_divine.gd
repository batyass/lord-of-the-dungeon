extends SceneTree

## Simulation headless du mode divin (vagues sans fin, portails decisifs).
## Lancer avec :
##   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
##       --script res://test/simulate_divine.gd
##
## Le modele reutilise les formules livrees : compositions et multiplicateurs de
## WaveManager, revenus et or de depart de EconomyManager, statistiques des
## UnitRosters, et le modele de joueur de test/simulate_balance.gd (trois voies,
## delais de reaction humaine, meteore, discipline de ligne). Il ajoute deux
## regles du mode divin :
##   1. le portail ennemi encaisse les unites joueur quand une voie est vide ;
##   2. le niveau passe de 1 a 2 puis 3 aux seuils de degats du portail ennemi.
##
## Le bot est un joueur imparfait : il ne couvre pas toujours la bonne voie
## (LANE_DISCIPLINE), reagit avec un delai humain, et achete selon la meme
## politique que le simulateur de campagne. Ce n'est pas un joueur optimal :
## les taux obtenus sont donc plutot pessimistes.
##
## Sortie : taux de victoire, vagues et niveau atteints, duree, causes de
## defaite, et un rapport test/divine_report.md. Code de sortie 1 si un run
## bloque ou si le taux sort de la bande cible 20 % ± 7.5 points.

const TICK := 0.1
const RUNS_DEFAULT := 200
var _runs: int = RUNS_DEFAULT
const PLAYER_BASE_HP := 2500.0
const ENEMY_BASE_HP := 2500.0
const LANE_COUNT := 3
const LANE_LENGTH := 1100.0
const PLAYER_SPAWN_X := 205.0
const ENEMY_SPAWN_X := 1075.0
const MAX_WAVE_SECONDS := 240.0
const MAX_WAVES := 60
const MAX_RUN_SECONDS := 2400.0
const DIFFICULTY_INDEX := 2
const MIN_SPAWN_INTERVAL := 1.6
const TARGET_WIN_RATE := 30.0
const TARGET_HALF_WIDTH := 7.5

## Modele de joueur : repli identique a test/simulate_balance.gd. Le fichier de
## telemetrie est utilise s'il existe.
const LANE_DISCIPLINE_FALLBACK := 0.1
const LANE_REACTION_MIN := 0.6
const LANE_REACTION_MAX := 1.8
const LANE_RETRY_MIN := 3.0
const LANE_RETRY_MAX := 8.0
const LANE_CHECK_INTERVAL := 0.25
const LANE_TELEMETRY_SUMMARY := "res://test/lane_telemetry_summary.json"

var _wm: Node
var _global_vars: Node
var _economy: Node
var _player_rosters: Dictionary = {}
var _enemy_rosters: Dictionary = {}
var _boss_pool: Array[Resource] = []
var _player_data: Array = []
var _lane_discipline: float = LANE_DISCIPLINE_FALLBACK
var _lane_reaction_min: float = LANE_REACTION_MIN
var _lane_reaction_max: float = LANE_REACTION_MAX
var _lane_telemetry_note := "fallback assumption (no telemetry summary)"
var _verbose := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	_wm = root.get_node_or_null("WaveManager")
	_global_vars = root.get_node_or_null("GlobalVariables")
	_economy = root.get_node_or_null("EconomyManager")
	if _wm == null or _global_vars == null or _economy == null:
		push_error("Divine simulation needs WaveManager, GlobalVariables and EconomyManager")
		quit(1)
		return
	# Le mode divin se lit depuis l'autoload : le simulateur passe par exactement
	# le meme chemin que le jeu.
	_global_vars.divine_mode = true
	_global_vars.current_difficulty = DIFFICULTY_INDEX
	# Nombre de runs surchargeable pour les iterations rapides (etalonnage).
	var env_runs := OS.get_environment("DIVINE_RUNS")
	if env_runs.is_valid_int() and int(env_runs) > 0:
		_runs = int(env_runs)
	_verbose = OS.get_environment("DIVINE_VERBOSE") == "1"
	_load_rosters()
	_load_lane_telemetry()

	print("=== Age of War: divine mode simulation ===")
	print("Vagues sans fin | boss seuls des la vague %d | paliers de niveau %s | %d runs | tick %.1fs" % [
		int(_wm.DIVINE_BOSS_ONLY_WAVE), str(_wm.DIVINE_LEVEL_DAMAGE_THRESHOLDS), _runs, TICK])
	print("Joueur: discipline de ligne %.2f (%s), reaction %.2f-%.2fs, distraction %.0f-%.0fs" % [
		_lane_discipline, _lane_telemetry_note, _lane_reaction_min, _lane_reaction_max, LANE_RETRY_MIN, LANE_RETRY_MAX])
	print("")

	var wins := 0
	var defeats := 0
	var stuck := 0
	var total_waves := 0
	var total_level := 0.0
	var total_seconds := 0.0
	var total_meteors := 0
	var total_level3_runs := 0
	var total_boss_runs := 0
	var total_deepest := 0
	var run_rates: Array = []

	for run_index in range(_runs):
		var result := _simulate_run(5000 + run_index)
		if result.outcome == "victory":
			wins += 1
		else:
			defeats += 1
		if result.stuck:
			stuck += 1
		total_waves += int(result.waves)
		total_level += float(result.level)
		total_seconds += float(result.seconds)
		total_meteors += int(result.meteors)
		if int(result.level) >= 3:
			total_level3_runs += 1
		if int(result.boss_waves) > 0:
			total_boss_runs += 1
		total_deepest = maxi(total_deepest, int(result.deepest_wave))
		run_rates.append(1.0 if result.outcome == "victory" else 0.0)

	var rate := 100.0 * float(wins) / float(_runs)
	var runs_f := float(_runs)
	print("Resultats : %d/%d victoires (%.1f %%) | defaites %d | runs bloques %d" % [wins, _runs, rate, defeats, stuck])
	print("Moyennes  : vagues %d, niveau %.2f, duree %.0fs, meteores %.1f, runs au niveau 3 %d/%d, runs avec vague de boss %d/%d, vague la plus profonde %d" % [
		int(round(float(total_waves) / runs_f)), total_level / runs_f, total_seconds / runs_f,
		float(total_meteors) / runs_f, total_level3_runs, _runs, total_boss_runs, _runs, total_deepest])

	var low := TARGET_WIN_RATE - TARGET_HALF_WIDTH
	var high := TARGET_WIN_RATE + TARGET_HALF_WIDTH
	var in_band := rate >= low and rate <= high
	print("Bande cible : %.1f-%.1f %% -> %s" % [low, high, "OK" if in_band else "HORS BANDE"])

	var report := _build_report(rate, wins, defeats, stuck, total_waves, total_level, total_seconds, total_meteors, total_level3_runs, total_boss_runs, in_band)
	var path := "res://test/divine_report.md"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(report)
		file.close()
		print("Rapport ecrit dans %s" % path)
	else:
		push_error("Impossible d'ecrire %s" % path)

	quit(1 if stuck > 0 or not in_band else 0)

func _load_rosters() -> void:
	for lvl in range(1, 4):
		var player_roster := UnitRosters.load_units(UnitRosters.PLAYER_BY_LEVEL.get(lvl, []))
		var enemy_roster := UnitRosters.load_units(UnitRosters.ENEMY_BY_LEVEL.get(lvl, []))
		if player_roster.size() < 3 or enemy_roster.size() < 3:
			push_error("Rosters incomplets au niveau %d, simulation impossible" % lvl)
			quit(1)
			return
		# Le bot raisonne en [tank, milieu, cheap] : trier par cout decroissant.
		player_roster.sort_custom(func(a, b): return a.gold_cost > b.gold_cost)
		_player_rosters[lvl] = player_roster
		_enemy_rosters[lvl] = enemy_roster
	# Pool de boss identique a WaveManager._load_divine_boss_pool : le boss de
	# chaque niveau, sans doublon de ressource.
	var seen: Dictionary = {}
	for lvl in range(1, 4):
		var roster: Array = _enemy_rosters[lvl]
		var boss: Resource = roster[2]
		var key: String = boss.resource_path
		if seen.has(key):
			continue
		seen[key] = true
		_boss_pool.append(boss)
	if _boss_pool.is_empty():
		push_error("Aucun boss charge, simulation impossible")
		quit(1)

func _load_lane_telemetry() -> void:
	if not FileAccess.file_exists(LANE_TELEMETRY_SUMMARY):
		return
	var file := FileAccess.open(LANE_TELEMETRY_SUMMARY, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary) or not parsed.has("hit_rate"):
		return
	_lane_discipline = clampf(float(parsed["hit_rate"]), 0.0, 1.0)
	var p25 := float(parsed.get("reaction_p25", LANE_REACTION_MIN))
	var p75 := float(parsed.get("reaction_p75", LANE_REACTION_MAX))
	_lane_reaction_min = maxf(0.05, minf(p25, p75))
	_lane_reaction_max = maxf(_lane_reaction_min + 0.05, maxf(p25, p75))
	_lane_telemetry_note = "mesure: %s" % str(parsed.get("source", "sans nom"))

func _simulate_run(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var level := 1
	var wave := 1
	var gold := float(_economy.get_starting_gold(1))
	var income_bonus := 0
	var base_hp := PLAYER_BASE_HP
	var enemy_base_hp := ENEMY_BASE_HP
	var army: Array = []
	var transit: Array = []
	# Les ennemis survivants restent sur le terrain d'une vague a l'autre.
	var pending: Array = []
	var elapsed := 0.0
	var bot_decision_at := 0.0
	var bot_action_at := 0.0
	var unit_cooldowns: Array = [0.0, 0.0, 0.0]
	var affordable_since: Array = [-1.0, -1.0, -1.0]
	var selected_lane := 1
	var lane_switch_at := -1.0
	var meteor_cd := 0.0
	var meteor_reaction_target := -1.0
	# Ligne de front joueur dans chaque voie, en x monde (205 = porte joueur,
	# 1075 = portail ennemi). Une unite doit marcher jusqu'au portail avant de
	# pouvoir le frapper : sans cela la simulation tuait le portail en vague 1.
	var lane_front: Array = [PLAYER_SPAWN_X, PLAYER_SPAWN_X, PLAYER_SPAWN_X]
	var outcome := "in_progress"
	var peak_level := 1
	var peak_wave := 1
	var deepest_wave := 1
	var waves_cleared := 0
	var softlocks := 0
	var stuck := false
	var boss_waves := 0
	var meteors := 0

	while outcome == "in_progress":
		if wave > MAX_WAVES or elapsed >= MAX_RUN_SECONDS:
			outcome = "stuck"
			stuck = true
			softlocks += 1
			break
		_wm.current_level = level
		_wm.current_wave = wave
		deepest_wave = maxi(deepest_wave, wave)
		var composition: Array = _wm.get_wave_composition(level, wave)
		var boss_only: bool = int(composition[0]) + int(composition[1]) <= 0 and int(composition[2]) > 0
		if boss_only:
			boss_waves += 1
		var wave_result := _simulate_wave(level, wave, composition, boss_only, rng, {
			"gold": gold,
			"base_hp": base_hp,
			"enemy_base_hp": enemy_base_hp,
			"army": army,
			"transit": transit,
			"elapsed": elapsed,
			"bot_decision_at": bot_decision_at,
			"bot_action_at": bot_action_at,
			"unit_cooldowns": unit_cooldowns,
			"affordable_since": affordable_since,
			"selected_lane": selected_lane,
			"lane_switch_at": lane_switch_at,
			"meteor_cd": meteor_cd,
			"meteor_reaction_target": meteor_reaction_target,
			"lane_front": lane_front,
			"pending": pending,
			"income_bonus": income_bonus,
		})
		gold = wave_result.gold
		base_hp = wave_result.base_hp
		enemy_base_hp = wave_result.enemy_base_hp
		army = wave_result.army
		transit = wave_result.transit
		elapsed = wave_result.elapsed
		bot_decision_at = wave_result.bot_decision_at
		bot_action_at = wave_result.bot_action_at
		unit_cooldowns = wave_result.unit_cooldowns
		affordable_since = wave_result.affordable_since
		selected_lane = int(wave_result.selected_lane)
		lane_switch_at = float(wave_result.lane_switch_at)
		meteor_cd = wave_result.meteor_cd
		meteor_reaction_target = wave_result.meteor_reaction_target
		lane_front = wave_result.lane_front
		pending = wave_result.pending
		income_bonus = int(wave_result.income_bonus)
		meteors += int(wave_result.meteor_casts)
		softlocks += int(wave_result.softlocks)

		if _verbose:
			print("  run %d | niveau %d | vague %d | %.0fs | portail ennemi %.0f | base %.0f | armee %d" % [
				seed_value, level, wave, elapsed, enemy_base_hp, base_hp, army.size()])
		# Paliers de niveau sur les degats du portail ennemi (33 % / 66 %),
		# meme si la vague se termine sur une victoire.
		var damage_fraction := 1.0 - enemy_base_hp / ENEMY_BASE_HP
		var target_level := 1
		if damage_fraction >= float(_wm.DIVINE_LEVEL_DAMAGE_THRESHOLDS[1]) - float(_wm.DIVINE_THRESHOLD_EPSILON):
			target_level = 3
		elif damage_fraction >= float(_wm.DIVINE_LEVEL_DAMAGE_THRESHOLDS[0]) - float(_wm.DIVINE_THRESHOLD_EPSILON):
			target_level = 2
		level = maxi(level, target_level)
		peak_level = level
		if enemy_base_hp <= 0.0:
			outcome = "victory"
			break
		if base_hp <= 0.0:
			outcome = "defeat"
			break
		if wave_result.timed_out:
			# Sans fin de vague, le siege ne progresse plus : defaite de fait.
			outcome = "defeat"
			stuck = true
			break
		gold += float(_wm.get_wave_clear_reward(level, wave))
		waves_cleared += 1
		peak_wave = maxi(peak_wave, wave)
		wave += 1

	return {
		"outcome": outcome,
		"level": peak_level,
		"waves": waves_cleared,
		"peak_wave": peak_wave,
		"deepest_wave": deepest_wave,
		"seconds": elapsed,
		"meteors": meteors,
		"boss_waves": boss_waves,
		"stuck": stuck,
		"softlocks": softlocks,
	}

func _simulate_wave(level: int, wave: int, composition: Array, boss_only: bool, rng: RandomNumberGenerator, state: Dictionary) -> Dictionary:
	_player_data = _player_rosters[level]
	var p_effects := _roster_effects(_player_data)
	var gold: float = float(state.gold)
	var base_hp: float = float(state.base_hp)
	var enemy_base_hp: float = float(state.enemy_base_hp)
	var army: Array = state.army
	var transit: Array = state.transit
	var elapsed: float = float(state.elapsed)
	var bot_decision_at: float = float(state.bot_decision_at)
	var bot_action_at: float = float(state.bot_action_at)
	var unit_cooldowns: Array = (state.unit_cooldowns as Array).duplicate()
	var affordable_since: Array = (state.affordable_since as Array).duplicate()
	var selected_lane: int = int(state.selected_lane)
	var lane_switch_at: float = float(state.lane_switch_at)
	var meteor_cd: float = float(state.meteor_cd)
	var meteor_reaction_target: float = float(state.meteor_reaction_target)
	var lane_front: Array = (state.lane_front as Array).duplicate()
	var pending: Array = (state.pending as Array).duplicate()
	var last_spawn_time := 0.0
	var income_bonus: int = int(state.get("income_bonus", 0))

	# Meme regle que WaveManager.start_wave : une vague qui contient un boss
	# verse le bonus avant le premier ennemi, pas au spawn du boss.
	if int(composition[2]) > 0:
		gold += float(_wm.get_divine_boss_gold_bonus(wave))
		income_bonus = mini(income_bonus + int(_wm.DIVINE_BOSS_INCOME_STEP), int(_wm.DIVINE_INCOME_BONUS_MAX))

	var spawn_plan := _build_spawn_plan(level, wave, composition, boss_only, rng)
	var e_effects := _plan_effects(spawn_plan, boss_only)
	var base_income_rate: float = float(_economy.get_passive_income_rate(level, DIFFICULTY_INDEX))

	var wave_time := 0.0
	var spawn_index := 0
	var base_destroyed := false
	var timed_out := false
	var cleared := false
	var wave_softlocks := 0
	var meteor_casts := 0
	var lane_check_at := 0.0

	# Delai de reaction humaine en debut de vague.
	bot_decision_at = maxf(bot_decision_at, elapsed + rng.randf_range(1.2, 2.2))
	bot_action_at = maxf(bot_action_at, bot_decision_at)
	meteor_reaction_target = -1.0

	while not cleared and not base_destroyed and timed_out == false:
		if enemy_base_hp <= 0.0 or base_hp <= 0.0:
			break
		elapsed += TICK
		wave_time += TICK
		gold += (base_income_rate + float(income_bonus)) * TICK
		if meteor_cd > 0.0:
			meteor_cd = maxf(0.0, meteor_cd - TICK)
		for i in range(unit_cooldowns.size()):
			if float(unit_cooldowns[i]) > 0.0:
				unit_cooldowns[i] = maxf(0.0, float(unit_cooldowns[i]) - TICK)
		for i in range(_player_data.size()):
			var unit_cost := float(_player_data[i].gold_cost)
			if gold >= unit_cost:
				if float(affordable_since[i]) < 0.0:
					affordable_since[i] = elapsed
			else:
				affordable_since[i] = -1.0

		# --- Discipline de ligne ---
		if lane_switch_at >= 0.0:
			if elapsed >= lane_switch_at:
				var noticed_lane := _most_threatened_lane(pending, army, transit, lane_front)
				if noticed_lane != selected_lane and rng.randf() < _lane_discipline:
					selected_lane = noticed_lane
					lane_switch_at = -1.0
				else:
					lane_switch_at = elapsed + rng.randf_range(LANE_RETRY_MIN, LANE_RETRY_MAX)
		elif wave_time >= lane_check_at:
			lane_check_at = wave_time + LANE_CHECK_INTERVAL
			if _most_threatened_lane(pending, army, transit, lane_front) != selected_lane:
				lane_switch_at = elapsed + rng.randf_range(_lane_reaction_min, _lane_reaction_max)

		# --- Achats du joueur ---
		if elapsed >= bot_decision_at and elapsed >= bot_action_at:
			var base_threatened := false
			for e in pending:
				if _is_engaged(e, army, lane_front):
					base_threatened = true
					break
			if army.is_empty():
				base_threatened = true
			var purchase := _decide_bot_purchase(gold, army.size(), base_threatened, unit_cooldowns, affordable_since, elapsed, rng)
			if not purchase.is_empty():
				var unit_idx: int = int(purchase.index)
				var bought: Dictionary = purchase.unit
				gold -= float(bought.cost)
				# Le renfort marche de la porte joueur jusqu'a la ligne de front.
				var lane_speed := maxf(1.0, float(bought.speed))
				var front_distance := maxf(0.0, float(lane_front[selected_lane]) - PLAYER_SPAWN_X)
				transit.append({
					"hp": float(bought.hp),
					"max_hp": float(bought.hp),
					"dps": float(bought.dps),
					"ready_at": elapsed + maxf(0.5, front_distance / lane_speed),
					"lane": selected_lane,
				})
				unit_cooldowns[unit_idx] = float(bought.cooldown)
				bot_action_at = elapsed + rng.randf_range(0.35, 0.65)
				bot_decision_at = elapsed + (rng.randf_range(0.35, 0.6) if base_threatened else rng.randf_range(0.6, 1.2))
				if gold < float(bought.cost):
					affordable_since[unit_idx] = -1.0
			else:
				bot_decision_at = elapsed + (rng.randf_range(0.35, 0.6) if base_threatened else rng.randf_range(0.6, 1.2))

		# --- Arrivee des unites achetees ---
		var arrived: Array = transit.duplicate()
		for unit in arrived:
			if elapsed >= float(unit.ready_at):
				army.append({"hp": float(unit.hp), "max_hp": float(unit.max_hp), "dps": unit.dps, "lane": int(unit.lane)})
				transit.erase(unit)

		# --- Apparitions ennemies (meme plafond de 9 ennemis vivants) ---
		while spawn_index < spawn_plan.size() and wave_time >= float(spawn_plan[spawn_index].time) and pending.size() < 9:
			var spec: Dictionary = spawn_plan[spawn_index]
			# Comme battle_field._get_strategic_lane_for_enemy : la majorite des
			# ennemis vise la voie joueur la plus avancee.
			var enemy_lane: int = spawn_index % LANE_COUNT
			if rng.randf() < 0.8:
				var focus := _player_front_lane(army, lane_front)
				if focus >= 0:
					enemy_lane = focus
			pending.append({
				"hp": float(spec.hp),
				"max_hp": float(spec.hp),
				"dps": float(spec.dps),
				"bounty": float(spec.bounty),
				"x": ENEMY_SPAWN_X,
				"speed": float(spec.speed),
				"is_boss": bool(spec.is_boss),
				"kind": int(spec.kind),
				"lane": enemy_lane,
			})
			spawn_index += 1
			last_spawn_time = wave_time

		# --- Meteore (meme politique que le simulateur de campagne) ---
		if meteor_cd <= 0.0 and not pending.is_empty():
			var has_boss := false
			var arrived_count := 0
			for e in pending:
				if e.is_boss:
					has_boss = true
				if _is_engaged(e, army, lane_front):
					arrived_count += 1
			var warranted := has_boss or arrived_count >= 2 or pending.size() >= 3 or (arrived_count >= 1 and army.is_empty()) or (arrived_count >= 1 and wave_time >= 8.0)
			if warranted:
				if meteor_reaction_target < 0.0:
					meteor_reaction_target = elapsed + rng.randf_range(0.5, 1.2)
				elif elapsed >= meteor_reaction_target and elapsed >= bot_action_at:
					meteor_cd = float(_wm.get_meteor_cooldown(level, DIFFICULTY_INDEX))
					bot_action_at = elapsed + rng.randf_range(0.3, 0.5)
					meteor_reaction_target = -1.0
					meteor_casts += 1
					var survivors: Array = []
					for enemy in pending:
						var dmg := float(_wm.get_meteor_damage(bool(enemy.is_boss), level, DIFFICULTY_INDEX))
						enemy.hp = float(enemy.hp) - dmg
						if float(enemy.hp) <= 0.0:
							gold += float(enemy.bounty)
						else:
							survivors.append(enemy)
					pending = survivors
			else:
				meteor_reaction_target = -1.0

		# --- Combat par voie (positions reelles sur le champ de bataille) ---
		for lane in range(LANE_COUNT):
			var lane_units: Array = []
			for unit in army:
				if int(unit.lane) == lane:
					lane_units.append(unit)
			var has_units := not lane_units.is_empty()
			# Les ennemis partent du portail ennemi et marchent vers la base
			# joueur. Ils s'arretent a la ligne de front si des unites la tiennent.
			var contact_x: float = float(lane_front[lane]) if has_units else PLAYER_SPAWN_X
			for enemy in pending:
				if int(enemy.lane) != lane:
					continue
				if float(enemy.x) > contact_x:
					enemy.x = maxf(contact_x, float(enemy.x) - float(enemy.speed) * TICK)
			var lane_enemies: Array = []
			for enemy in pending:
				if int(enemy.lane) == lane and float(enemy.x) <= contact_x + 0.5:
					lane_enemies.append(enemy)

			if not lane_units.is_empty() and not lane_enemies.is_empty():
				var front: Dictionary = lane_enemies[0]
				var lane_share := clampf(float(lane_units.size()), 1.0, 4.0)
				var player_dps := (_front_dps(lane_units, 8) + float(p_effects.burn)) * (1.0 - float(e_effects.control) / lane_share)
				front.hp = float(front.hp) - player_dps * TICK
				if float(e_effects.heal) > 0.0 and float(front.hp) > 0.0:
					front.hp = minf(float(front.hp) + float(e_effects.heal) * TICK, float(front.max_hp))
				if float(front.hp) <= 0.0:
					gold += float(front.bounty)
					pending.erase(front)

				var hit_index := 0
				for enemy in lane_enemies:
					if lane_units.is_empty():
						break
					var victim: Dictionary = lane_units[hit_index % lane_units.size()]
					var enemy_share := clampf(float(lane_enemies.size()), 1.0, 4.0)
					var enemy_dps := (float(enemy.dps) + float(e_effects.burn)) * (1.0 - float(p_effects.control) / enemy_share)
					victim.hp = float(victim.hp) - enemy_dps * TICK
					if float(p_effects.heal) > 0.0 and float(victim.hp) > 0.0:
						victim.hp = minf(float(victim.hp) + float(p_effects.heal) * TICK, float(victim.max_hp))
					if float(victim.hp) <= 0.0:
						army.erase(victim)
						lane_units.erase(victim)
					hit_index += 1
			elif lane_units.is_empty() and not lane_enemies.is_empty():
				var lane_base_dps := 0.0
				for enemy in lane_enemies:
					lane_base_dps += float(enemy.dps)
				base_hp -= lane_base_dps * TICK
			if not lane_units.is_empty():
				# Voie tenue : la ligne avance vers l'ennemi le plus proche (elle
				# ne s'arrete pas des qu'un ennemi apparait au loin), puis frappe
				# le portail ennemi une fois arrivee.
				if lane_enemies.is_empty():
					var nearest_enemy_x := ENEMY_SPAWN_X
					for enemy in pending:
						if int(enemy.lane) == lane:
							nearest_enemy_x = minf(nearest_enemy_x, float(enemy.x))
					lane_front[lane] = minf(nearest_enemy_x, float(lane_front[lane]) + 36.0 * TICK)
				if float(lane_front[lane]) >= ENEMY_SPAWN_X - 1.0 and lane_enemies.is_empty():
					# Deux unites tiennent devant la porte : le portail ne prend pas
					# les degats de toute la file.
					enemy_base_hp -= _front_dps(lane_units, 2) * TICK
			else:
				lane_front[lane] = PLAYER_SPAWN_X

		if enemy_base_hp <= 0.0 or base_hp <= 0.0:
			break
		# Meme regle que le jeu : apres la derniere apparition (ou quand le
		# plafond d'ennemis vivants gele les apparitions), la vague suivante
		# part apres DIVINE_WAVE_GRACE meme si des ennemis vivent.
		if spawn_index > 0 and wave_time >= last_spawn_time + float(_wm.DIVINE_WAVE_GRACE):
			cleared = true
		elif spawn_index >= spawn_plan.size() and pending.is_empty():
			cleared = true
		if wave_time >= MAX_WAVE_SECONDS:
			timed_out = true
			wave_softlocks += 1

	if base_hp <= 0.0:
		base_destroyed = true

	return {
		"gold": gold,
		"base_hp": base_hp,
		"enemy_base_hp": enemy_base_hp,
		"army": army,
		"transit": transit,
		"elapsed": elapsed,
		"bot_decision_at": bot_decision_at,
		"bot_action_at": bot_action_at,
		"unit_cooldowns": unit_cooldowns,
		"affordable_since": affordable_since,
		"selected_lane": selected_lane,
		"lane_switch_at": lane_switch_at,
					"meteor_cd": meteor_cd,
			"meteor_reaction_target": meteor_reaction_target,
			"lane_front": lane_front,
		"pending": pending,
		"income_bonus": income_bonus,
		"meteor_casts": meteor_casts,
		"timed_out": timed_out,
		"base_destroyed": base_destroyed,
		"softlocks": wave_softlocks,
	}

## Toutes les unites d'une voie peuvent atteindre la ligne de contact et s'y
## empiler depuis que les allies ne se bloquent plus. Le plafond garde le
## modele conservateur : compter toute la voie surestimait les degats.
func _front_dps(lane_units: Array, max_units: int = 4) -> float:
	var values: Array = []
	for unit in lane_units:
		values.append(float(unit.dps))
	values.sort()
	values.reverse()
	var total := 0.0
	for i in range(mini(max_units, values.size())):
		total += float(values[i])
	return total

func _build_spawn_plan(level: int, wave: int, composition: Array, boss_only: bool, rng: RandomNumberGenerator) -> Array:
	var plan: Array = []
	var interval: float = float(_wm.get_wave_spawn_interval(level, wave))
	var cursor := 2.0
	var rem: Array = [int(composition[0]), int(composition[1]), int(composition[2])]
	var total: int = rem[0] + rem[1] + rem[2]
	var non_boss: int = rem[0] + rem[1]
	var cursor_idx := 0
	var boss_index := 0
	var enemy_data: Array = _enemy_rosters[level]
	var health_mult := float(_wm.get_enemy_stat_multiplier("health", level))
	var damage_mult := float(_wm.get_enemy_stat_multiplier("damage", level))
	var speed_mult := float(_wm.get_enemy_stat_multiplier("speed", level))
	var bounty_mult := float(_wm.get_enemy_stat_multiplier("bounty", level))
	var level_bounty: float = [1.0, 1.05, 1.10][level - 1]

	for step in range(total):
		var kind := 0
		var source: Resource = enemy_data[0]
		if rem[2] > 0 and (non_boss <= 0 or step >= int(total / 3.0)):
			kind = 2
			rem[2] -= 1
			if boss_only and not _boss_pool.is_empty():
				source = _boss_pool[boss_index % _boss_pool.size()]
				boss_index += 1
			else:
				source = enemy_data[2]
		elif rem[0] + rem[1] <= 0:
			kind = 2
			source = enemy_data[2]
			rem[2] = maxi(0, rem[2] - 1)
		else:
			var warrior_thresh := roundi(float(cursor_idx + 1) * float(composition[0]) / maxf(1.0, float(non_boss)))
			var prev_thresh := roundi(float(cursor_idx) * float(composition[0]) / maxf(1.0, float(non_boss)))
			if warrior_thresh > prev_thresh and rem[0] > 0:
				kind = 0
				rem[0] -= 1
			elif rem[1] > 0:
				kind = 1
				rem[1] -= 1
			else:
				kind = 0
				rem[0] -= 1
			cursor_idx += 1
			source = enemy_data[kind]

		plan.append({
			"time": cursor,
			"hp": float(source.max_health) * health_mult,
			"dps": float(source.attack_damage) * damage_mult / maxf(0.1, float(source.attack_cooldown)),
			"speed": float(source.move_speed) * speed_mult,
			"bounty": float(source.gold_bounty) * bounty_mult * level_bounty,
			"is_boss": kind == 2 or "boss" in source.resource_path.to_lower() or "king" in str(source.id).to_lower(),
			"kind": kind,
			"source": source,
		})
		cursor += maxf(MIN_SPAWN_INTERVAL, interval + rng.randf_range(-0.25, 0.25))
	return plan

func _roster_effects(roster: Array) -> Dictionary:
	var control := 0.0
	var burn := 0.0
	var heal := 0.0
	for res in roster:
		control += _control_factor(res)
		burn += _burn_factor(res)
		if res.is_support:
			heal += float(res.heal_amount) / maxf(0.1, float(res.heal_interval))
	var n := maxf(1.0, float(roster.size()))
	return {"control": control / n, "burn": burn / n, "heal": heal / n}

func _plan_effects(plan: Array, _boss_only: bool) -> Dictionary:
	var control := 0.0
	var burn := 0.0
	var heal := 0.0
	for entry in plan:
		var res: Resource = entry.source
		control += _control_factor(res)
		burn += _burn_factor(res)
		if res.is_support:
			heal += float(res.heal_amount) / maxf(0.1, float(res.heal_interval))
	var n := maxf(1.0, float(plan.size()))
	return {"control": control / n, "burn": burn / n, "heal": heal / n}

func _control_factor(res: Resource) -> float:
	var uptime := _status_uptime(res)
	if uptime <= 0.0:
		return 0.0
	if int(res.status_effect) == 3:
		return uptime * 0.9
	if int(res.status_effect) == 2:
		return uptime * float(res.status_power)
	return 0.0

func _burn_factor(res: Resource) -> float:
	if int(res.status_effect) != 1:
		return 0.0
	return _status_uptime(res) * float(res.status_power)

func _status_uptime(res: Resource) -> float:
	if float(res.status_duration) <= 0.0 or float(res.attack_cooldown) <= 0.0:
		return 0.0
	return clampf(float(res.status_duration) / maxf(0.1, float(res.attack_cooldown)), 0.0, 1.0)

## Contact reel d'une voie : le front joueur s'il tient la voie, sinon la porte
## joueur (les ennemis marchent jusqu'a la base).
func _lane_contact_x(lane: int, army: Array, lane_front: Array) -> float:
	for unit in army:
		if int(unit.lane) == lane:
			return float(lane_front[lane])
	return PLAYER_SPAWN_X

func _is_engaged(enemy: Dictionary, army: Array, lane_front: Array) -> bool:
	var lane := int(enemy.lane)
	return float(enemy.x) <= _lane_contact_x(lane, army, lane_front) + 0.5

## Voie ou le joueur a le plus avance, ou -1 s'il ne tient aucune voie.
func _player_front_lane(army: Array, lane_front: Array) -> int:
	var best_lane := -1
	var best_x := -INF
	for lane in range(LANE_COUNT):
		for unit in army:
			if int(unit.lane) == lane:
				if float(lane_front[lane]) > best_x:
					best_x = float(lane_front[lane])
					best_lane = lane
				break
	return best_lane

func _most_threatened_lane(pending: Array, army: Array, transit: Array, lane_front: Array) -> int:
	var best_lane := 0
	var worst := -1
	var best_cover := 1 << 30
	for lane in range(LANE_COUNT):
		var contact_x := _lane_contact_x(lane, army, lane_front)
		var threat := 0
		for e in pending:
			if int(e.lane) == lane and float(e.x) <= contact_x + 0.5:
				threat += 1
		var cover := 0
		for unit in army:
			if int(unit.lane) == lane:
				cover += 1
		for unit in transit:
			if int(unit.lane) == lane:
				cover += 1
		if threat > worst or (threat == worst and cover < best_cover):
			worst = threat
			best_cover = cover
			best_lane = lane
	return best_lane

func _decide_bot_purchase(gold: float, army_size: int, base_threatened: bool, unit_cooldowns: Array, affordable_since: Array, elapsed: float, rng: RandomNumberGenerator) -> Dictionary:
	var min_reaction_time := 0.45
	var available: Array[bool] = [false, false, false]
	for i in range(3):
		if i >= _player_data.size():
			continue
		var cd_ok: bool = float(unit_cooldowns[i]) <= 0.0
		var aff_ok: bool = float(affordable_since[i]) >= 0.0 and (elapsed - float(affordable_since[i])) >= min_reaction_time
		var cost_ok: bool = gold >= float(_player_data[i].gold_cost)
		available[i] = cd_ok and aff_ok and cost_ok

	if base_threatened or army_size == 0:
		if available[1]:
			return {"unit": _unit_dict(_player_data[1]), "index": 1}
		elif available[2]:
			return {"unit": _unit_dict(_player_data[2]), "index": 2}
		elif available[0]:
			return {"unit": _unit_dict(_player_data[0]), "index": 0}
		return {}

	if available[0]:
		return {"unit": _unit_dict(_player_data[0]), "index": 0}
	if gold >= 90.0 and not base_threatened:
		return {}
	if available[1]:
		if rng.randf() < 0.70:
			return {"unit": _unit_dict(_player_data[1]), "index": 1}
	if available[2] and army_size < 3:
		if rng.randf() < 0.40:
			return {"unit": _unit_dict(_player_data[2]), "index": 2}
	return {}

func _unit_dict(res: Resource) -> Dictionary:
	return {
		"cost": float(res.gold_cost),
		"hp": float(res.max_health),
		"dps": float(res.attack_damage) / maxf(0.1, float(res.attack_cooldown)),
		"speed": float(res.move_speed),
		"cooldown": float(res.spawn_cooldown),
	}

func _build_report(rate: float, wins: int, defeats: int, stuck: int, total_waves: int, total_level: float, total_seconds: float, total_meteors: int, level3_runs: int, boss_runs: int, in_band: bool) -> String:
	var runs_f := float(_runs)
	var lines: Array[String] = []
	lines.append("# Mode divin : rapport de simulation")
	lines.append("")
	lines.append("Genere par `test/simulate_divine.gd` (%d runs, graines fixes, tick de %.1fs)." % [_runs, TICK])
	lines.append("")
	lines.append("## Regles simulees")
	lines.append("")
	lines.append("- Aucune limite de vague : la partie s'arrete quand un portail tombe.")
	lines.append("- Anti-blocage : une vague lance la suivante au plus tard %d s apres sa derniere apparition (ou apres que le plafond de %d ennemis vivants a gele les apparitions), meme si des ennemis vivent encore." % [int(_wm.DIVINE_WAVE_GRACE), int(_wm.MAX_LIVE_ENEMIES)])
	lines.append("- Niveau 1 -> 2 a 33 % de degats sur le portail ennemi, 2 -> 3 a 66 %.")
	lines.append("- Les vagues grossissent, puis seuls les boss distincts des trois niveaux apparaissent a partir de la vague %d." % int(_wm.DIVINE_BOSS_ONLY_WAVE))
	lines.append("- Chaque vague qui contient un boss verse %d g + %d g par vague deja passee au debut de la vague, et releve le revenu passif de %d g/s (plafond +%d g/s)." % [int(_wm.DIVINE_BOSS_GOLD_BASE), int(_wm.DIVINE_BOSS_GOLD_PER_WAVE), int(_wm.DIVINE_BOSS_INCOME_STEP), int(_wm.DIVINE_INCOME_BONUS_MAX)])
	lines.append("- Multiplicateurs reels : `WaveManager.DIFFICULTY` (Impossible), PV de base x%.2f propres au mode divin, puis croissance par vague de %.3f (PV) et %.3f (degats)." % [float(_wm.DIVINE_ENEMY_HEALTH_SCALE), float(_wm.DIVINE_HEALTH_GROWTH), float(_wm.DIVINE_DAMAGE_GROWTH)])
	lines.append("- Joueur de reference : 3 voies, achats reels, delai de reaction humain, meteore, discipline de ligne %.2f (%s)." % [_lane_discipline, _lane_telemetry_note])
	lines.append("")
	lines.append("## Resultats")
	lines.append("")
	lines.append("| Metrique | Valeur |")
	lines.append("|---|---:|")
	lines.append("| Runs | %d |" % _runs)
	lines.append("| Victoires | %d (%.1f %%) |" % [wins, rate])
	lines.append("| Defaites | %d |" % defeats)
	lines.append("| Runs bloques / siege sans fin | %d |" % stuck)
	lines.append("| Vagues nettoyees (moyenne) | %.1f |" % (float(total_waves) / runs_f))
	lines.append("| Niveau atteint (moyenne) | %.2f |" % (total_level / runs_f))
	lines.append("| Duree moyenne | %.0f s |" % (total_seconds / runs_f))
	lines.append("| Meteores lances (moyenne) | %.1f |" % (float(total_meteors) / runs_f))
	lines.append("| Runs atteignant le niveau 3 | %d / %d |" % [level3_runs, _runs])
	lines.append("| Runs voyant une vague de boss | %d / %d |" % [boss_runs, _runs])
	lines.append("")
	lines.append("## Verdict")
	lines.append("")
	lines.append("Cible : **30 % ± 7.5 points** de victoires (mode tres dur mais battable).")
	lines.append("")
	lines.append("- Taux mesure : **%.1f %%**" % rate)
	lines.append("- Bande : %s" % ("**OK**" if in_band else "**HORS BANDE**"))
	lines.append("")
	lines.append("Le modele est volontairement abstrait : pas de projectiles, pas de")
	lines.append("pathfinding, pas de collision entre unites. Il sert a comparer des")
	lines.append("reglages entre eux, pas a garantir le ressenti exact en jeu.")
	return "\n".join(lines) + "\n"
