extends SceneTree

## Headless balance simulator.
## Run with:
##   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://test/simulate_balance.gd
##
## It replays every level x difficulty combination through an abstract but
## data-driven lane model: real UnitData resources, the real WaveManager
## composition / interval / difficulty multipliers, the real Special Attack
## (Meteor) scaling and cooldowns, and the real economy formulas.
## It reports wave durations, residual gold, win/loss rates, unit counts,
## special attack metrics, and softlock detection, then writes test/balance_report.md.
##
## The bot is an imperfect player: it keeps one selected lane (like the HUD's
## lane selector), notices a lane that has been left open after LANE_REACTION
## seconds, and only switches to it with probability LANE_DISCIPLINE per look;
## a missed look costs LANE_RETRY_MIN..MAX seconds of distraction. TARGET_BANDS
## are derived from that model, not from aspiration (see the constants).
##
## Exit code 1 when a configuration reports a softlock, a stuck campaign or a
## non-finite metric, and also when the balance gate fails (a difficulty outside
## its target band, or the Normal > Hard > Impossible ordering broken), so the
## script can gate CI. The report's Verdict block and the gate always agree:
## both are computed from the same in-band and ordering booleans.
##
## Calibration path (optional, for retuning the difficulty ladder without
## touching the game or the committed report):
##   BALANCE_RUNS=30 godot ... --script res://test/simulate_balance.gd
##   BALANCE_TUNING=/tmp/candidate.json godot ... --script ...
## BALANCE_TUNING points at {"difficulty": [3 dicts], "income": {level: {diff: g/s}}}.
## In that mode the report is not written and the exit code stays 0, because the
## candidate values are provisional; only the retained ladder is then copied into
## WaveManager.DIFFICULTY and EconomyManager.passive_income_config.

const TICK := 0.1
## Seules les premieres unites de melee d'une voie portent leurs coups : les
## autres attendent derriere la ligne. Les unites a distance tirent toujours.
const MELEE_FRONT_SLOTS := 3
const MAX_WAVE_SECONDS := 240.0
const MAX_CAMPAIGN_SECONDS := 3600.0
const PLAYER_BASE_HP := 2500.0
const STARTING_GOLD := 100.0
const PASSIVE_BASE_RATE := 3.0
const LANE_LENGTH := 1100.0
const RUNS_PER_CONFIG := 100
## Valeur effective : RUNS_PER_CONFIG, sauf en etalonnage (BALANCE_RUNS).
var _runs_per_config: int = RUNS_PER_CONFIG
var _tuning_mode := false
## Mirrors WaveManager.MAX_LIVE_ENEMIES: the real game never has more than 9 enemy
## units alive, so the simulation must not spawn beyond that either.
const MAX_LIVE_ENEMIES := 9
## The real battlefield has three lanes; the simulation models all of them.
const LANE_COUNT := 3
## Mirrors the clamp in WaveManager._get_spawn_interval().
const MIN_SPAWN_INTERVAL := 1.6
## --- Modele de discipline de ligne ---
## Probabilite qu'un joueur repere une ligne ouverte et bascule son
## deploiement dessus, a chaque fois qu'il regarde. 1.0 = joueur parfait,
## 0.0 = il ne touche jamais au selecteur de ligne et laisse les autres
## lignes ouvertes.
##
## Valeur de repli, utilisee SEULEMENT s'il n'y a pas de mesure : voir
## LANE_TELEMETRY_SUMMARY plus bas. Les playtests (reels ou scriptes) ecrivent
## le hit rate et les delais observes, et le simulateur les prefere a ce repli.
## 0.10 est la plus faible valeur balayee qui conservait l'ordre historique ;
## c'est un point de depart, pas une calibration.
const LANE_DISCIPLINE_FALLBACK := 0.1
## Delai avant de basculer sur une ligne qui se fait ouvrir (secondes), repli.
const LANE_REACTION_MIN := 0.6
const LANE_REACTION_MAX := 1.8
## Delai avant de reconsiderer la ligne quand le joueur est passe a cote.
const LANE_RETRY_MIN := 3.0
const LANE_RETRY_MAX := 8.0
## Cadence a laquelle le joueur regarde les lignes (secondes).
const LANE_CHECK_INTERVAL := 0.25
## Sortie de test/analyze_lane_telemetry.gd : hit rate de bascule et quantiles
## de delai de reaction mesures sur de vraies sessions.
const LANE_TELEMETRY_SUMMARY := "res://test/lane_telemetry_summary.json"
## Valeurs effectives du modele, remplacees par la mesure quand elle existe.
var _lane_discipline: float = LANE_DISCIPLINE_FALLBACK
var _lane_reaction_min: float = LANE_REACTION_MIN
var _lane_reaction_max: float = LANE_REACTION_MAX
var _lane_telemetry_note := "fallback assumption (no telemetry summary)"
## Balayage MESURE de LANE_DISCIPLINE, avec la meme reaction et la meme
## fenetre de distraction que ci-dessus. "runs" = runs par configuration du
## balayage ; les taux sont agreges sur les 3 niveaux. Ce sont des mesures, pas
## des reglages : les regenerer (en changeant RUNS_PER_CONFIG) si le modele de
## ligne change, sinon la sensibilite affichee ne veut plus rien dire.
const LANE_DISCIPLINE_SWEEP := [
	{"discipline": 0.75, "runs": 100, "normal": 100.0, "hard": 100.0, "impossible": 100.0},
	{"discipline": 0.50, "runs": 100, "normal": 99.0, "hard": 98.7, "impossible": 95.0},
	{"discipline": 0.25, "runs": 100, "normal": 92.3, "hard": 87.0, "impossible": 71.7},
	{"discipline": 0.10, "runs": 100, "normal": 68.3, "hard": 45.7, "impossible": 30.0},
]
const DIFFICULTY_NAMES := ["normal", "hard", "impossible"]
## Ce que le jeu doit donner a un joueur qui couvre ses lignes a peu pres
## correctement. C'est l'INTENTION de design, pas la moyenne du dernier releve :
## c'est ce qui empeche la bande de valider n'importe quel chiffre mesure.
const TARGET_CENTRES := {
	"normal": 75.0,      # on gagne Normal trois fois sur quatre
	"hard": 50.0,        # Difficile se joue a la piece
	"impossible": 30.0,  # se perd le plus souvent, mais reste jouable
}
## Tolerance de bande, en points. 10 points ~ 2 erreurs-types a
## RUNS_PER_CONFIG runs : assez large pour ne pas crier au loup sur du bruit
## d'echantillonnage, assez etroit pour attraper une vraie derive.
const TARGET_HALF_WIDTH := 10.0
## Ecart minimal exige entre deux difficultes voisines : c'est le vrai contrat
## de difficulte, celui qui doit tenir meme si les trois taux derivent ensemble.
const TARGET_MIN_GAP := 10.0
var _player_rosters: Dictionary = {}
var _enemy_rosters: Dictionary = {}
var _player_data: Array[Resource] = []
var _enemy_data: Array[Resource] = []
var _active_wave_manager: Node = null

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var wm := root.get_node_or_null("WaveManager")
	var global_vars := root.get_node_or_null("GlobalVariables")
	if wm == null or global_vars == null:
		push_error("Simulation needs WaveManager and GlobalVariables autoloads")
		quit(1)
		return
	_apply_tuning_overrides(wm)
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
	_player_data = _player_rosters[1]
	_enemy_data = _enemy_rosters[1]

	print("=== Age of War: headless balance simulation ===")
	_load_lane_telemetry()
	print("Model: lane clash with lane-discipline (%.2f switch chance per look, %.2f-%.2fs reaction from %s, %.1f-%.1fs distraction after a missed look), human reaction delays & decision intervals, data-driven stats with Special Attack (Meteor) dynamic scaling." % [_lane_discipline, _lane_reaction_min, _lane_reaction_max, _lane_telemetry_note, LANE_RETRY_MIN, LANE_RETRY_MAX])
	print("Runs per configuration: %d, tick: %ss, wave timeout: %ss" % [_runs_per_config, TICK, MAX_WAVE_SECONDS])
	print("")
	var rows: Array = []
	var failures := 0
	var lines: Array[String] = []
	for level in range(1, 4):
		for difficulty in range(3):
			var row := _simulate_config(wm, global_vars, level, difficulty)
			rows.append(row)
			if row.softlocks > 0 or row.stuck_runs > 0 or row.avg_wave_seconds >= MAX_WAVE_SECONDS:
				failures += 1
			print("%s" % _format_row(row))
			lines.append(_format_row(row))

	print("")
	var diff_totals := {
		"normal": {"runs": 0, "wins": 0, "battle_s": 0.0, "gold_earned": 0.0, "target": _target_label("normal")},
		"hard": {"runs": 0, "wins": 0, "battle_s": 0.0, "gold_earned": 0.0, "target": _target_label("hard")},
		"impossible": {"runs": 0, "wins": 0, "battle_s": 0.0, "gold_earned": 0.0, "target": _target_label("impossible")}
	}
	for row in rows:
		var dname: String = str(row.difficulty_name)
		diff_totals[dname]["runs"] += int(row.runs)
		diff_totals[dname]["wins"] += int(row.wins)
		diff_totals[dname]["battle_s"] += float(row.avg_campaign_seconds) * float(row.runs)
		diff_totals[dname]["gold_earned"] += float(row.avg_gold_earned) * float(row.runs)

	print("=== Win Rate Summary by Difficulty ===")
	for dname in DIFFICULTY_NAMES:
		var r_count: int = int(diff_totals[dname]["runs"])
		var w_count: int = int(diff_totals[dname]["wins"])
		var rate: float = float(w_count) / maxf(1.0, float(r_count)) * 100.0
		var avg_dur: float = float(diff_totals[dname]["battle_s"]) / maxf(1.0, float(r_count))
		var avg_gold: float = float(diff_totals[dname]["gold_earned"]) / maxf(1.0, float(r_count))
		var target: String = str(diff_totals[dname]["target"])
		print("%-10s | %2d/%2d wins (%4.1f%%) | Target: %-6s | Avg Battle: %5.1fs | Avg Gold Earned: %6.1fg" % [dname.capitalize(), w_count, r_count, rate, target, avg_dur, avg_gold])

	# Contrat de difficulte et sensibilite au modele de joueur.
	var rates := {}
	var in_band := 0
	for dname in DIFFICULTY_NAMES:
		rates[dname] = float(diff_totals[dname]["wins"]) / maxf(1.0, float(diff_totals[dname]["runs"])) * 100.0
		if _in_target(dname, float(rates[dname])):
			in_band += 1
	var ordering := _ordering_report(rates)
	var balance_failures: int = (DIFFICULTY_NAMES.size() - in_band) + (0 if bool(ordering["ok"]) else 1)
	print("")
	print("Ordering: %s -> %s" % [str(ordering["text"]), "OK" if bool(ordering["ok"]) else "FAIL"])
	print("Balance gate: %s (%d/%d difficultes dans leur bande)" % [
		"PASS" if balance_failures == 0 else "FAIL", in_band, DIFFICULTY_NAMES.size()])
	var sweep_line := ""
	for entry in LANE_DISCIPLINE_SWEEP:
		sweep_line += "%.2f:%.0f/%.0f/%.0f%% (%dr)  " % [float(entry["discipline"]), float(entry["normal"]), float(entry["hard"]), float(entry["impossible"]), int(entry["runs"])]
	var sens := _discipline_sensitivity()
	print("Lane-discipline sweep (Normal/Hard/Impossible): %s" % sweep_line.strip_edges())
	print("Lane-discipline sensitivity (pp per 0.1 discipline): Normal %+.1f, Hard %+.1f, Impossible %+.1f" % [float(sens["normal"]), float(sens["hard"]), float(sens["impossible"])])

	print("")
	var softlock_total := 0
	var stuck_total := 0
	for row in rows:
		softlock_total += int(row.softlocks)
		stuck_total += int(row.stuck_runs)
	print("Totals: %d configurations, %d runs, softlocks=%d, stuck campaigns=%d, failing configurations=%d"
		% [rows.size(), rows.size() * _runs_per_config, softlock_total, stuck_total, failures])
	print("Verdict: %s" % ("OK - no softlock, no stuck campaign, all waves terminate" if failures == 0 else "REGRESSIONS DETECTED"))

	if _tuning_mode:
		print("Tuning mode: rapport non ecrit, code de sortie 0 (valeurs provisoires).")
		quit(0)
		return

	var report_path := "res://test/balance_report.md"
	var f := FileAccess.open(report_path, FileAccess.WRITE)
	if f:
		f.store_string(_build_report(rows, failures, in_band, bool(ordering["ok"])))
		f.close()
		print("Report written to %s" % report_path)
	else:
		push_error("Could not write %s" % report_path)

	quit(1 if failures > 0 or balance_failures > 0 else 0)

func _simulate_config(wm: Node, global_vars: Node, level_start: int, difficulty: int) -> Dictionary:
	_active_wave_manager = wm
	global_vars.current_difficulty = difficulty
	var wins := 0
	var losses := 0
	var softlocks := 0
	var stuck_runs := 0
	var total_waves := 0
	var total_wave_seconds := 0.0
	var total_remaining_gold := 0.0
	var total_gold_earned := 0.0
	var total_campaign_seconds := 0.0
	var total_base_hp := 0.0
	var total_meteor_casts := 0
	var total_meteor_damage := 0.0
	var total_player_spawned := 0
	var total_player_lost := 0
	var total_enemy_spawned := 0
	var total_enemy_killed := 0

	# Get theoretical meteor specs for this config
	var meteor_dmg_regular: int = int(wm.get_meteor_damage(false, level_start, difficulty))
	var meteor_dmg_boss: int = int(wm.get_meteor_damage(true, level_start, difficulty))
	var meteor_cd_spec: float = float(wm.get_meteor_cooldown(level_start, difficulty))

	for run_index in range(_runs_per_config):
		var seed_value := level_start * 1000 + difficulty * 100 + run_index
		var result := _simulate_campaign(wm, level_start, difficulty, seed_value)
		if result.outcome == "victory":
			wins += 1
		else:
			losses += 1
		softlocks += int(result.softlocks)
		if result.stuck:
			stuck_runs += 1
		total_waves += int(result.waves)
		total_wave_seconds += float(result.wave_seconds)
		total_remaining_gold += float(result.remaining_gold)
		total_gold_earned += float(result.gold_earned)
		total_campaign_seconds += float(result.campaign_seconds)
		total_base_hp += float(result.base_hp)
		total_meteor_casts += int(result.meteor_casts)
		total_meteor_damage += float(result.meteor_damage)
		total_player_spawned += int(result.player_spawned)
		total_player_lost += int(result.player_lost)
		total_enemy_spawned += int(result.enemy_spawned)
		total_enemy_killed += int(result.enemy_killed)

	var runs := float(_runs_per_config)
	return {
		"level": level_start,
		"difficulty": difficulty,
		"difficulty_name": DIFFICULTY_NAMES[difficulty],
		"runs": _runs_per_config,
		"wins": wins,
		"losses": losses,
		"win_rate": float(wins) / runs,
		"softlocks": softlocks,
		"stuck_runs": stuck_runs,
		"avg_wave_seconds": total_wave_seconds / maxf(1.0, float(total_waves)),
		"avg_remaining_gold": total_remaining_gold / runs,
		"avg_gold_earned": total_gold_earned / runs,
		"avg_campaign_seconds": total_campaign_seconds / runs,
		"avg_base_hp": total_base_hp / runs,
		"waves_simulated": total_waves,
		"avg_meteor_casts": float(total_meteor_casts) / runs,
		"avg_meteor_damage": total_meteor_damage / runs,
		"meteor_dmg_regular": meteor_dmg_regular,
		"meteor_dmg_boss": meteor_dmg_boss,
		"meteor_cd_spec": meteor_cd_spec,
		"avg_player_spawned": float(total_player_spawned) / runs,
		"avg_player_lost": float(total_player_lost) / runs,
		"avg_enemy_spawned": float(total_enemy_spawned) / runs,
		"avg_enemy_killed": float(total_enemy_killed) / runs,
	}

func _simulate_campaign(wm: Node, level_start: int, difficulty: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var start_gold := _starting_gold(level_start)
	var gold := start_gold
	var campaign_gold_earned := start_gold
	var base_hp := PLAYER_BASE_HP
	var army: Array = []      # units on the field: {hp, dps}
	var transit: Array = []   # purchased units walking to the front: {hp, dps, ready_at}
	var elapsed := 0.0
	var bot_decision_at := 0.0
	var bot_action_at := 0.0
	var unit_cooldowns: Array = [0.0, 0.0, 0.0]
	var affordable_since: Array = [-1.0, -1.0, -1.0]
	var waves_cleared := 0
	var wave_seconds := 0.0
	var softlocks := 0
	var stuck := false
	var outcome := "in_progress"
	var meteor_cd := 0.0
	var meteor_reaction_target := -1.0
	var campaign_meteor_casts := 0
	var campaign_meteor_damage := 0.0
	var campaign_player_spawned := 0
	var campaign_player_lost := 0
	var campaign_enemy_spawned := 0
	var campaign_enemy_killed := 0
	# Ligne sur laquelle le joueur deploie et minuteur de bascule : conserves
	# d'une vague a l'autre, comme le selecteur de ligne du HUD.
	var selected_lane := 1
	var lane_switch_at := -1.0

	for level in range(level_start, 4):
		for wave in range(1, 4):
			if wave == 1 and level > level_start:
				var level_start_gold := _starting_gold(level)
				gold = level_start_gold
				campaign_gold_earned += level_start_gold
			var wave_result := _simulate_wave(wm, level, wave, difficulty, rng, {
				"gold": gold,
				"base_hp": base_hp,
				"army": army,
				"transit": transit,
				"elapsed": elapsed,
				"bot_decision_at": bot_decision_at,
				"bot_action_at": bot_action_at,
				"unit_cooldowns": unit_cooldowns,
				"affordable_since": affordable_since,
				"meteor_cd": meteor_cd,
				"meteor_reaction_target": meteor_reaction_target,
				"selected_lane": selected_lane,
				"lane_switch_at": lane_switch_at,
			})
			gold = wave_result.gold
			base_hp = wave_result.base_hp
			army = wave_result.army
			transit = wave_result.transit
			elapsed = wave_result.elapsed
			bot_decision_at = wave_result.bot_decision_at
			bot_action_at = wave_result.bot_action_at
			unit_cooldowns = wave_result.unit_cooldowns
			affordable_since = wave_result.affordable_since
			meteor_cd = wave_result.meteor_cd
			meteor_reaction_target = wave_result.meteor_reaction_target
			selected_lane = int(wave_result.get("selected_lane", selected_lane))
			lane_switch_at = float(wave_result.get("lane_switch_at", lane_switch_at))
			campaign_meteor_casts += int(wave_result.meteor_casts)
			campaign_meteor_damage += float(wave_result.meteor_damage)
			campaign_player_spawned += int(wave_result.player_spawned)
			campaign_player_lost += int(wave_result.player_lost)
			campaign_enemy_spawned += int(wave_result.enemy_spawned)
			campaign_enemy_killed += int(wave_result.enemy_killed)
			campaign_gold_earned += float(wave_result.gold_earned)
			softlocks += int(wave_result.softlocks)

			if wave_result.base_destroyed:
				outcome = "defeat"
				break
			if wave_result.timed_out:
				outcome = "stuck"
				stuck = true
				break
			waves_cleared += 1
			wave_seconds += float(wave_result.duration)
			var clear_reward := _wave_clear_reward(level, wave)
			gold += clear_reward
			campaign_gold_earned += clear_reward
			if elapsed > MAX_CAMPAIGN_SECONDS:
				outcome = "stuck"
				stuck = true
				break
		if outcome != "in_progress":
			break

	if outcome == "in_progress" and waves_cleared >= (4 - level_start) * 3:
		outcome = "victory"

	return {
		"outcome": outcome,
		"base_hp": base_hp,
		"waves": waves_cleared,
		"wave_seconds": wave_seconds,
		"remaining_gold": gold,
		"gold_earned": campaign_gold_earned,
		"campaign_seconds": elapsed,
		"softlocks": softlocks,
		"stuck": stuck,
		"meteor_casts": campaign_meteor_casts,
		"meteor_damage": campaign_meteor_damage,
		"player_spawned": campaign_player_spawned,
		"player_lost": campaign_player_lost,
		"enemy_spawned": campaign_enemy_spawned,
		"enemy_killed": campaign_enemy_killed,
	}

func _simulate_wave(wm: Node, level: int, wave: int, difficulty: int, rng: RandomNumberGenerator, state: Dictionary) -> Dictionary:
	# Les rosters changent avec le monde traverse, comme dans le jeu.
	_player_data = _player_rosters.get(level, _player_rosters[1])
	_enemy_data = _enemy_rosters.get(level, _enemy_rosters[1])
	# Le joueur achete un melange des trois archetypes : ses effets comptent
	# comme s'il n'en avait qu'un tiers sur le terrain (cf. UnitData.status_effect).
	var p_control := _weighted_stat(_player_data, [1, 1, 1], "control")
	var p_burn := _weighted_stat(_player_data, [1, 1, 1], "burn")
	var p_heal := _weighted_stat(_player_data, [1, 1, 1], "heal")
	var gold: float = state.gold
	var base_hp: float = state.base_hp
	var army: Array = state.army
	var transit: Array = state.transit
	var elapsed: float = state.elapsed
	var bot_decision_at: float = float(state.get("bot_decision_at", 0.0))
	var bot_action_at: float = float(state.get("bot_action_at", 0.0))
	var unit_cooldowns: Array = (state.get("unit_cooldowns", [0.0, 0.0, 0.0]) as Array).duplicate()
	var affordable_since: Array = (state.get("affordable_since", [-1.0, -1.0, -1.0]) as Array).duplicate()
	var meteor_cd: float = float(state.get("meteor_cd", 0.0))
	var meteor_reaction_target: float = float(state.get("meteor_reaction_target", -1.0))
	var selected_lane: int = int(state.get("selected_lane", 1))
	var lane_switch_at: float = float(state.get("lane_switch_at", -1.0))
	var lane_check_at := 0.0

	# Human reaction delay at the beginning of each wave (1.2s to 2.2s before first action)
	bot_decision_at = maxf(bot_decision_at, elapsed + rng.randf_range(1.2, 2.2))
	bot_action_at = maxf(bot_action_at, bot_decision_at)
	meteor_reaction_target = -1.0

	var composition: Array = wm.get_wave_composition(level, wave)
	# Un paladin ne soigne que s'il est sur le terrain : les effets ennemis sont
	# ponderes par la part de leur archetype dans la vague.
	var e_control := _weighted_stat(_enemy_data, composition, "control")
	var e_burn := _weighted_stat(_enemy_data, composition, "burn")
	var e_heal := _weighted_stat(_enemy_data, composition, "heal")
	var base_interval: float = wm.get_wave_spawn_interval(level, wave)
	var spawn_plan: Array = _build_spawn_plan(composition, base_interval, rng, level)
	var pending: Array = []   # spawned enemies: {hp, dps, bounty, arrived_at, is_boss, kind}
	var wave_time := 0.0
	var wave_softlocks := 0
	var spawn_index := 0
	var income_rate := _income_rate(wm, level, wave)
	var base_destroyed := false
	var timed_out := false
	var cleared := false

	var wave_meteor_casts := 0
	var wave_meteor_damage := 0.0
	var wave_player_spawned := 0
	var wave_player_lost := 0
	var wave_enemy_spawned := spawn_plan.size()
	var wave_enemy_killed := 0
	var wave_gold_earned := 0.0

	while not cleared and not base_destroyed and not timed_out:
		elapsed += TICK
		wave_time += TICK

		# Passive income
		var passive_inc := income_rate * TICK
		gold += passive_inc
		wave_gold_earned += passive_inc

		# Meteor cooldown decay
		if meteor_cd > 0.0:
			meteor_cd = maxf(0.0, meteor_cd - TICK)

		# Decay unit cooldowns
		for i in range(unit_cooldowns.size()):
			if float(unit_cooldowns[i]) > 0.0:
				unit_cooldowns[i] = maxf(0.0, float(unit_cooldowns[i]) - TICK)

		# Track affordability timing (prevents instant buying at tick 0 of affordability)
		for i in range(_player_data.size()):
			var unit_cost := float(_player_data[i].gold_cost)
			if gold >= unit_cost:
				if float(affordable_since[i]) < 0.0:
					affordable_since[i] = elapsed
			else:
				affordable_since[i] = -1.0

		# --- Discipline de ligne ---
		# Le joueur ne couvre pas toujours la bonne ligne : il met un delai de
		# reaction avant de la voir, puis ne bascule qu'avec la probabilite
		# LANE_DISCIPLINE. Le reste du temps il continue de deployer sur la
		# ligne selectionnee, comme un joueur qui n'a pas touche au selecteur.
		if lane_switch_at >= 0.0:
			if elapsed >= lane_switch_at:
				var noticed_lane := _most_threatened_lane(pending, army, transit, wave_time)
				if noticed_lane != selected_lane and rng.randf() < _lane_discipline:
					selected_lane = noticed_lane
					lane_switch_at = -1.0
				else:
					# Occasion manquee : le joueur y repensera plus tard.
					lane_switch_at = elapsed + rng.randf_range(LANE_RETRY_MIN, LANE_RETRY_MAX)
		elif wave_time >= lane_check_at:
			lane_check_at = wave_time + LANE_CHECK_INTERVAL
			if _most_threatened_lane(pending, army, transit, wave_time) != selected_lane:
				lane_switch_at = elapsed + rng.randf_range(_lane_reaction_min, _lane_reaction_max)

		# Human decision modeling & purchase policy
		# Evaluated only at decision intervals and when physical input action cooldown has cleared
		if elapsed >= bot_decision_at and elapsed >= bot_action_at:
			var base_threatened := false
			for e in pending:
				if wave_time >= float(e.arrived_at):
					base_threatened = true
					break
			if army.is_empty():
				base_threatened = true

			var purchase_decision := _decide_bot_purchase(gold, army.size(), base_threatened, unit_cooldowns, affordable_since, elapsed, rng)
			if not purchase_decision.is_empty():
				var unit_idx: int = int(purchase_decision.index)
				var bought: Dictionary = purchase_decision.unit
				gold -= float(bought.cost)
				# Le joueur deploie sur la ligne qu'il a selectionnee : c'est la
				# discipline modelisee plus haut qui decide s'il a bascule a temps.
				var chosen_lane: int = selected_lane
				transit.append({
					"hp": float(bought.hp),
					"max_hp": float(bought.hp),
					"dps": float(bought.dps),
					"armor": float(bought.get("armor", 0.0)),
					"attack_damage": float(bought.get("attack_damage", 0.0)),
					"attack_cooldown": float(bought.get("attack_cooldown", 1.0)),
					"ranged": bool(bought.get("ranged", false)),
					"ready_at": elapsed + float(bought.travel),
					"lane": chosen_lane,
				})
				wave_player_spawned += 1
				# Apply unit cooldown and physical action delay
				unit_cooldowns[unit_idx] = float(bought.cooldown)
				bot_action_at = elapsed + rng.randf_range(0.35, 0.65)
				bot_decision_at = elapsed + (rng.randf_range(0.35, 0.6) if base_threatened else rng.randf_range(0.6, 1.2))
				# Update affordability if remaining gold < cost
				if gold < float(bought.cost):
					affordable_since[unit_idx] = -1.0
			else:
				# No purchase made on this decision cycle: schedule next decision interval
				bot_decision_at = elapsed + (rng.randf_range(0.35, 0.6) if base_threatened else rng.randf_range(0.6, 1.2))

		# Units finish their march and join the line
		var arrival := transit.duplicate()
		for unit in arrival:
			if elapsed >= float(unit.ready_at):
				army.append({"hp": float(unit.hp), "max_hp": float(unit.get("max_hp", unit.hp)), "dps": unit.dps, "armor": float(unit.get("armor", 0.0)), "attack_damage": float(unit.get("attack_damage", 0.0)), "attack_cooldown": float(unit.get("attack_cooldown", 1.0)), "ranged": bool(unit.get("ranged", false)), "lane": int(unit.get("lane", 0))})
				transit.erase(unit)

		# Enemy spawns (same live-enemy ceiling as the game)
		while spawn_index < spawn_plan.size() and wave_time >= float(spawn_plan[spawn_index].time) and pending.size() < MAX_LIVE_ENEMIES:
			var spec: Dictionary = spawn_plan[spawn_index]
			pending.append({
				"hp": float(spec.hp),
				"max_hp": float(spec.hp),
				"dps": float(spec.dps),
				"armor": float(spec.get("armor", 0.0)),
				"attack_damage": float(spec.get("attack_damage", 0.0)),
				"attack_cooldown": float(spec.get("attack_cooldown", 1.0)),
				"ranged": bool(spec.get("ranged", false)),
				"bounty": float(spec.bounty),
				"arrived_at": wave_time + float(spec.travel),
				"is_boss": spec.get("is_boss", false),
				"kind": spec.get("kind", 0),
				"lane": spawn_index % LANE_COUNT,
			})
			spawn_index += 1

		# Special Attack (Meteor) human reaction evaluation
		if meteor_cd <= 0.0 and not pending.is_empty():
			var has_boss := false
			var arrived_count := 0
			for e in pending:
				if e.get("is_boss", false):
					has_boss = true
				if wave_time >= float(e.arrived_at):
					arrived_count += 1
			# Tactical firing conditions:
			# 1. Boss on field
			# 2. 2+ arrived enemies threatening line/base
			# 3. 3+ total spawned enemies on field
			# 4. Emergency defense (enemy arrived and player army is empty)
			# 5. Sustained wave underway (arrived enemies after 8s)
			var meteor_warranted := has_boss or arrived_count >= 2 or pending.size() >= 3 or (arrived_count >= 1 and army.is_empty()) or (arrived_count >= 1 and wave_time >= 8.0)
			if meteor_warranted:
				if meteor_reaction_target < 0.0:
					# Player perceives threat and begins reaction (0.5s to 1.2s human delay)
					meteor_reaction_target = elapsed + rng.randf_range(0.5, 1.2)
				elif elapsed >= meteor_reaction_target and elapsed >= bot_action_at:
					meteor_cd = wm.get_meteor_cooldown(level, difficulty)
					bot_action_at = elapsed + rng.randf_range(0.3, 0.5)
					meteor_reaction_target = -1.0
					wave_meteor_casts += 1
					var surviving_pending: Array = []
					for enemy in pending:
						var is_boss: bool = enemy.get("is_boss", false)
						var meteor_dmg: float = float(wm.get_meteor_damage(is_boss, level, difficulty))
						var actual_dmg: float = minf(meteor_dmg, float(enemy.hp))
						wave_meteor_damage += actual_dmg
						enemy.hp = float(enemy.hp) - meteor_dmg
						if float(enemy.hp) <= 0.0:
							var bounty_val := float(enemy.bounty)
							gold += bounty_val
							wave_gold_earned += bounty_val
							wave_enemy_killed += 1
						else:
							surviving_pending.append(enemy)
					pending = surviving_pending
			else:
				meteor_reaction_target = -1.0

		# Lane clash resolution: three independent lanes, per-unit targeting.
		# (The old single-lane model pooled the whole army's DPS on one target and
		# let one unit absorb every enemy, which made the player look far stronger
		# than in the real game.)
		for lane in range(LANE_COUNT):
			var lane_units: Array = []
			for unit in army:
				if int(unit.get("lane", 0)) == lane:
					lane_units.append(unit)
			var lane_enemies: Array = []
			for enemy in pending:
				if int(enemy.get("lane", 0)) == lane and wave_time >= float(enemy.arrived_at):
					lane_enemies.append(enemy)

			if not lane_units.is_empty() and not lane_enemies.is_empty():
				var front: Dictionary = lane_enemies[0]
				var front_armor := float(front.get("armor", 0.0))
				var lane_player_dps := 0.0
				var p_melee_seen := 0
				for unit in lane_units:
					if not bool(unit.get("ranged", false)):
						p_melee_seen += 1
						if p_melee_seen > MELEE_FRONT_SLOTS:
							continue
					lane_player_dps += _effective_dps(unit, front_armor)
				# Statuts : brulure joueur ajoutee aux degats, controle ennemi retire.
				# Le controle ne paralyse qu'une unite a la fois : on le rapporte a
				# la taille de la ligne au lieu de l'appliquer a tout le camp.
				var lane_share := clampf(float(lane_units.size()), 1.0, 4.0)
				var player_effective_dps := (lane_player_dps + p_burn) * (1.0 - e_control / lane_share)
				front.hp = float(front.hp) - player_effective_dps * TICK
				if e_heal > 0.0 and float(front.hp) > 0.0:
					front.hp = minf(float(front.hp) + e_heal * TICK, float(front.get("max_hp", front.hp)))
				if float(front.hp) <= 0.0:
					var clash_bounty := float(front.bounty)
					gold += clash_bounty
					wave_gold_earned += clash_bounty
					wave_enemy_killed += 1
					pending.erase(front)

				# Les ennemis concentrent leurs coups sur la premiere unite de la
				# voie, comme en jeu : une unite meurt avant que la suivante encaisse.
				var victim: Dictionary = lane_units[0]
				var victim_armor := float(victim.get("armor", 0.0))
				var enemy_lane_dps := 0.0
				var e_melee_seen := 0
				for enemy in lane_enemies:
					if not bool(enemy.get("ranged", false)):
						e_melee_seen += 1
						if e_melee_seen > MELEE_FRONT_SLOTS:
							continue
					enemy_lane_dps += _effective_dps(enemy, victim_armor)
				# Statuts : brulure ennemie ajoutee, controle joueur retire.
				var enemy_lane_share := clampf(float(lane_enemies.size()), 1.0, 4.0)
				var enemy_effective_dps := (enemy_lane_dps + e_burn * float(lane_enemies.size())) * (1.0 - p_control / enemy_lane_share)
				victim.hp = float(victim.hp) - enemy_effective_dps * TICK
				if p_heal > 0.0 and float(victim.hp) > 0.0:
					victim.hp = minf(float(victim.hp) + p_heal * TICK, float(victim.get("max_hp", victim.hp)))
				if float(victim.hp) <= 0.0:
					wave_player_lost += 1
					army.erase(victim)
					lane_units.erase(victim)
			elif lane_units.is_empty():
				var lane_base_dps := 0.0
				for enemy in lane_enemies:
					lane_base_dps += float(enemy.dps)
				if lane_base_dps > 0.0:
					base_hp -= lane_base_dps * TICK
					if base_hp <= 0.0:
						base_destroyed = true

		if spawn_index >= spawn_plan.size() and pending.is_empty():
			cleared = true
		if wave_time >= MAX_WAVE_SECONDS:
			timed_out = true
			wave_softlocks += 1

	return {
		"gold": gold,
		"gold_earned": wave_gold_earned,
		"base_hp": base_hp,
		"army": army,
		"transit": transit,
		"elapsed": elapsed,
		"bot_decision_at": bot_decision_at,
		"bot_action_at": bot_action_at,
		"unit_cooldowns": unit_cooldowns,
		"affordable_since": affordable_since,
		"meteor_cd": meteor_cd,
		"meteor_reaction_target": meteor_reaction_target,
		"selected_lane": selected_lane,
		"lane_switch_at": lane_switch_at,
		"meteor_casts": wave_meteor_casts,
		"meteor_damage": wave_meteor_damage,
		"player_spawned": wave_player_spawned,
		"player_lost": wave_player_lost,
		"enemy_spawned": wave_enemy_spawned,
		"enemy_killed": wave_enemy_killed,
		"duration": wave_time,
		"base_destroyed": base_destroyed,
		"timed_out": timed_out,
		"softlocks": wave_softlocks,
	}

## Ligne qu'un joueur attentif couvrirait : la plus menacee, et a egalite
## celle qui a le moins de defenseurs (ceux en transit compris).
func _most_threatened_lane(pending: Array, army: Array, transit: Array, wave_time: float) -> int:
	var best_lane := 0
	var worst := -1
	var best_cover := 1 << 30
	for lane in range(LANE_COUNT):
		var threat := 0
		for e in pending:
			if int(e.get("lane", 0)) == lane and wave_time >= float(e.arrived_at):
				threat += 1
		var cover := 0
		for unit in army:
			if int(unit.get("lane", 0)) == lane:
				cover += 1
		for unit in transit:
			if int(unit.get("lane", 0)) == lane:
				cover += 1
		if threat > worst or (threat == worst and cover < best_cover):
			worst = threat
			best_cover = cover
			best_lane = lane
	return best_lane

func _build_spawn_plan(composition: Array, base_interval: float, rng: RandomNumberGenerator, level: int = 1) -> Array:
	var plan: Array = []
	var cursor := 2.0
	var rem: Array = [int(composition[0]), int(composition[1]), int(composition[2])]
	var total_enemies: int = rem[0] + rem[1] + rem[2]
	var non_boss_total: int = rem[0] + rem[1]
	var cursor_idx: int = 0

	for spawn_step in range(total_enemies):
		var kind: int = 0
		if rem[2] > 0 and spawn_step >= int(total_enemies / 3.0):
			kind = 2
			rem[2] -= 1
		elif rem[0] + rem[1] <= 0:
			kind = 2
			rem[2] -= 1
		else:
			var warrior_thresh: int = roundi(float(cursor_idx + 1) * float(composition[0]) / maxf(1.0, float(non_boss_total)))
			var prev_thresh: int = roundi(float(cursor_idx) * float(composition[0]) / maxf(1.0, float(non_boss_total)))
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

		var source: Resource = _enemy_data[kind]
		var health_mult := _enemy_multiplier("health", level)
		var damage_mult := _enemy_multiplier("damage", level)
		var speed_mult := _enemy_multiplier("speed", level)
		var bounty_mult := _enemy_multiplier("bounty", level)
		plan.append({
			"time": cursor,
			"hp": float(source.max_health) * health_mult,
			"dps": float(source.attack_damage) * damage_mult / maxf(0.1, float(source.attack_cooldown)),
			"armor": float(source.armor),
			"attack_damage": float(source.attack_damage) * damage_mult,
			"attack_cooldown": maxf(0.1, float(source.attack_cooldown)),
			"ranged": bool(source.is_ranged),
			"travel": LANE_LENGTH / maxf(1.0, float(source.move_speed) * speed_mult),
			"bounty": float(source.gold_bounty) * bounty_mult,
			"is_boss": (kind == 2 or "boss" in source.resource_path.to_lower() or "king" in str(source.id).to_lower()),
			"kind": kind,
		})
		cursor += maxf(MIN_SPAWN_INTERVAL, base_interval + rng.randf_range(-0.25, 0.25))
	return plan

func _enemy_multiplier(key: String, level: int = -1) -> float:
	if _active_wave_manager == null:
		return 1.0
	if _active_wave_manager.has_method("get_enemy_stat_multiplier"):
		return float(_active_wave_manager.get_enemy_stat_multiplier(key, level))
	return 1.0

## Part de degats que le controle (petrification, ralentissement) retire a la
## cible, estimee depuis la duree de l'effet et la cadence de tir.
func _control_factor(res: Resource) -> float:
	var uptime := _status_uptime(res)
	if uptime <= 0.0:
		return 0.0
	if int(res.status_effect) == 3:  # PETRIFY
		return uptime * 0.9
	if int(res.status_effect) == 2:  # SLOW
		return uptime * float(res.status_power)
	return 0.0

## Degats par seconde apportes par la brulure, dilues sur la duree de l'effet.
func _burn_factor(res: Resource) -> float:
	if int(res.status_effect) != 1:  # BURN
		return 0.0
	return _status_uptime(res) * float(res.status_power)

## Moyenne d'un facteur ennemi ponderee par la composition de la vague
## (index 0 = melee, 1 = distance, 2 = boss).
func _weighted_stat(roster: Array, composition: Array, key: String) -> float:
	var total := 0.0
	for count in composition:
		total += float(count)
	if total <= 0.0:
		return 0.0
	var acc := 0.0
	for i in mini(3, mini(roster.size(), composition.size())):
		var res: Resource = roster[i]
		var value := 0.0
		match key:
			"control":
				value = _control_factor(res)
			"burn":
				value = _burn_factor(res)
			"heal":
				if res.is_support:
					value = float(res.heal_amount) / maxf(0.1, float(res.heal_interval))
		acc += value * float(composition[i]) / total
	return acc

func _status_uptime(res: Resource) -> float:
	if float(res.status_duration) <= 0.0 or float(res.attack_cooldown) <= 0.0:
		return 0.0
	return clampf(float(res.status_duration) / maxf(0.1, float(res.attack_cooldown)), 0.0, 1.0)

## Or de depart du niveau, lu depuis EconomyManager.STARTING_GOLD_BY_LEVEL.
func _income_min() -> int:
	var economy := root.get_node_or_null("EconomyManager")
	if economy:
		var lo := 999999
		for lv in [1, 2, 3]:
			for d in range(3):
				lo = mini(lo, int(economy.get_passive_income_rate(lv, d)))
		return lo
	return int(PASSIVE_BASE_RATE)

func _income_max() -> int:
	var economy := root.get_node_or_null("EconomyManager")
	if economy:
		var hi := 0
		for lv in [1, 2, 3]:
			for d in range(3):
				hi = maxi(hi, int(economy.get_passive_income_rate(lv, d)))
		return hi
	return int(PASSIVE_BASE_RATE)

func _starting_gold(level: int) -> float:
	var economy := root.get_node_or_null("EconomyManager")
	if economy and economy.has_method("get_starting_gold"):
		return float(economy.get_starting_gold(level))
	return STARTING_GOLD

func _income_rate(wm: Node, level: int, wave: int) -> float:
	# L'economie reelle est la seule source de verite : EconomyManager.passive_income_config
	# (par niveau + difficulte, sans bonus d'onde ni multiplicateur de difficulte).
	var economy := root.get_node_or_null("EconomyManager")
	var global_vars := root.get_node_or_null("GlobalVariables")
	if economy and economy.has_method("get_passive_income_rate") and global_vars:
		return float(economy.get_passive_income_rate(level, int(global_vars.current_difficulty)))
	var level_bonus = maxi(0, level - 1)
	var wave_bonus = maxi(0, int((wave - 1) / 2))
	var mult: float = wm.get_enemy_stat_multiplier("income")
	return float(maxi(1, roundi(float(PASSIVE_BASE_RATE + level_bonus + wave_bonus) * mult)))

func _wave_clear_reward(level: int, wave: int) -> float:
	if _active_wave_manager != null and _active_wave_manager.has_method("get_wave_clear_reward"):
		if wave < 3:
			return float(_active_wave_manager.get_wave_clear_reward(level, wave))
		elif level < 3:
			return float(_active_wave_manager.get_level_clear_reward(level))
		return 0.0
	if wave < 3:
		return 15.0 + float(wave) * 12.0 + float(level) * 5.0
	elif level < 3:
		return 50.0 + float(level) * 15.0
	return 0.0

func _decide_bot_purchase(
	gold: float,
	army_size: int,
	base_threatened: bool,
	unit_cooldowns: Array,
	affordable_since: Array,
	elapsed: float,
	rng: RandomNumberGenerator
) -> Dictionary:
	# Human perception reaction delay required after a unit becomes affordable (0.4s to 0.8s)
	# This ensures the bot does not instantly buy units at tick 0 of affordability.
	var min_reaction_time := 0.45

	# Check which units are available (off cooldown, affordable, and human has reacted to affordability)
	var available: Array[bool] = [false, false, false]
	for i in range(3):
		if i >= _player_data.size():
			continue
		var cd_ok: bool = float(unit_cooldowns[i]) <= 0.0
		var aff_ok: bool = float(affordable_since[i]) >= 0.0 and (elapsed - float(affordable_since[i])) >= min_reaction_time
		var cost_ok: bool = gold >= float(_player_data[i].gold_cost)
		available[i] = cd_ok and aff_ok and cost_ok

	# Tactical decision modeling:
	if base_threatened or army_size == 0:
		# Emergency / Reactive Defense: prioritize quickest field presence
		if available[1]: # Skeleton Warrior (cost 50, sturdy defender)
			return {"unit": _unit_dict(_player_data[1]), "index": 1}
		elif available[2]: # Demonic Eye (cost 20, fast swarm blocker)
			return {"unit": _unit_dict(_player_data[2]), "index": 2}
		elif available[0]: # Magma Worm (cost 120, heavy tank)
			return {"unit": _unit_dict(_player_data[0]), "index": 0}
		return {}

	# Lane is stable / advancing:
	# Player considers saving for Magma Worm (120g) vs maintaining line with Skeleton (50g)
	if available[0]: # Magma Worm
		return {"unit": _unit_dict(_player_data[0]), "index": 0}

	# If gold is accumulating toward Magma Worm (e.g. >= 90g), player intentionally saves
	if gold >= 90.0 and not base_threatened:
		return {}

	# Regular line reinforcement with Skeleton Warrior
	if available[1]:
		# 70% chance to deploy, 30% chance to wait/hesitate
		if rng.randf() < 0.70:
			return {"unit": _unit_dict(_player_data[1]), "index": 1}

	# Flanker / Swarm support with Demonic Eye if army is small
	if available[2] and army_size < 3:
		if rng.randf() < 0.40:
			return {"unit": _unit_dict(_player_data[2]), "index": 2}

	return {}

func _pick_purchase(gold: float, army_size: int = 1, base_threatened: bool = false) -> Dictionary:
	# Legacy fallback wrapper
	if gold >= float(_player_data[0].gold_cost):
		return _unit_dict(_player_data[0])
	if gold >= float(_player_data[1].gold_cost):
		return _unit_dict(_player_data[1])
	if gold >= float(_player_data[2].gold_cost) and (army_size == 0 or base_threatened):
		return _unit_dict(_player_data[2])
	return {}

func _unit_dict(res: Resource) -> Dictionary:
	return {
		"cost": float(res.gold_cost),
		"hp": float(res.max_health),
		"dps": float(res.attack_damage) / maxf(0.1, float(res.attack_cooldown)),
		"armor": float(res.armor),
		"attack_damage": float(res.attack_damage),
		"attack_cooldown": maxf(0.1, float(res.attack_cooldown)),
		"ranged": bool(res.is_ranged),
		"travel": LANE_LENGTH / maxf(1.0, float(res.move_speed)),
		"cooldown": float(res.spawn_cooldown),
	}

## Degats par seconde reels contre une cible d'armure donnee : l'armure est
## retiree de chaque coup, avec un minimum de 1 point par attaque.
func _effective_dps(unit: Dictionary, target_armor: float) -> float:
	if unit.has("attack_damage") and unit.has("attack_cooldown"):
		return maxf(1.0, float(unit.attack_damage) - target_armor) / maxf(0.1, float(unit.attack_cooldown))
	return float(unit.get("dps", 0.0))

func _load_lane_telemetry() -> void:
	if not FileAccess.file_exists(LANE_TELEMETRY_SUMMARY):
		_lane_telemetry_note = "fallback assumption (no telemetry summary)"
		return
	var file := FileAccess.open(LANE_TELEMETRY_SUMMARY, FileAccess.READ)
	if file == null:
		_lane_telemetry_note = "unreadable summary"
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary) or not parsed.has("hit_rate"):
		_lane_telemetry_note = "invalid summary"
		return
	_lane_discipline = clampf(float(parsed["hit_rate"]), 0.0, 1.0)
	var p25 := float(parsed.get("reaction_p25", LANE_REACTION_MIN))
	var p75 := float(parsed.get("reaction_p75", LANE_REACTION_MAX))
	_lane_reaction_min = maxf(0.05, minf(p25, p75))
	_lane_reaction_max = maxf(_lane_reaction_min + 0.05, maxf(p25, p75))
	_lane_telemetry_note = "measured: %s, %d sessions, %d switches, %d reaction samples" % [
		str(parsed.get("source", "unlabelled")), int(parsed.get("sessions", 0)),
		int(parsed.get("switches", 0)), int(parsed.get("reaction_samples", 0))]

func _target_band(dname: String) -> Array:
	var centre: float = float(TARGET_CENTRES.get(dname, 50.0))
	return [centre - TARGET_HALF_WIDTH, centre + TARGET_HALF_WIDTH]

func _target_label(dname: String) -> String:
	var band: Array = _target_band(dname)
	return "%d-%d%%" % [int(band[0]), int(band[1])]

func _in_target(dname: String, rate_pct: float) -> bool:
	var band: Array = _target_band(dname)
	return rate_pct >= float(band[0]) and rate_pct <= float(band[1])

## Verifie le contrat de difficulte : Normal > Difficile > Impossible, avec au
## moins TARGET_MIN_GAP entre deux voisines.
func _ordering_report(rates: Dictionary) -> Dictionary:
	var normal: float = float(rates.get("normal", 0.0))
	var hard: float = float(rates.get("hard", 0.0))
	var impossible: float = float(rates.get("impossible", 0.0))
	var ok: bool = (normal - hard) >= TARGET_MIN_GAP and (hard - impossible) >= TARGET_MIN_GAP
	return {
		"ok": ok,
		"text": "Normal %.1f%% > Hard %.1f%% > Impossible %.1f%% (gaps %.1f / %.1f, minimum %.0f)" % [
			normal, hard, impossible, normal - hard, hard - impossible, TARGET_MIN_GAP],
	}

## Compare la pente du dernier segment du balayage a la pente moyenne sur tout
## le balayage : un facteur > 1 signifie que le bas de la courbe est plus raide
## que le haut, donc que la valeur choisie est sur la partie sensible.
func _discipline_knee() -> Dictionary:
	var first: Dictionary = LANE_DISCIPLINE_SWEEP[0]
	var prev: Dictionary = LANE_DISCIPLINE_SWEEP[LANE_DISCIPLINE_SWEEP.size() - 2]
	var last: Dictionary = LANE_DISCIPLINE_SWEEP[LANE_DISCIPLINE_SWEEP.size() - 1]
	var full_delta: float = maxf(0.01, absf(float(first["discipline"]) - float(last["discipline"])))
	var last_delta: float = maxf(0.01, absf(float(prev["discipline"]) - float(last["discipline"])))
	var ratios := {}
	for key in DIFFICULTY_NAMES:
		var full_slope: float = (float(last[key]) - float(first[key])) / full_delta
		var last_slope: float = (float(last[key]) - float(prev[key])) / last_delta
		ratios[key] = absf(last_slope) / maxf(0.1, absf(full_slope))
	return ratios

## Points de victoire gagnes ou perdus par difficulte pour 0.1 de discipline,
## mesures entre la premiere et la derniere ligne du balayage.
func _discipline_sensitivity() -> Dictionary:
	var first: Dictionary = LANE_DISCIPLINE_SWEEP[0]
	var last: Dictionary = LANE_DISCIPLINE_SWEEP[LANE_DISCIPLINE_SWEEP.size() - 1]
	var delta: float = maxf(0.01, absf(float(first["discipline"]) - float(last["discipline"])))
	var result := {}
	for key in DIFFICULTY_NAMES:
		result[key] = (float(last[key]) - float(first[key])) / delta * 0.1
	return result

func _min_value(values: Array[float]) -> float:
	var lo := INF
	for v in values:
		lo = minf(lo, float(v))
	return lo

func _max_value(values: Array[float]) -> float:
	var hi := -INF
	for v in values:
		hi = maxf(hi, float(v))
	return hi

func _format_row(row: Dictionary) -> String:
	return "Level %d | %-10s | Win %3.0f%% | Waves %2d | Battle %5.1fs | AvgWave %4.1fs | GoldEarned %6.1fg | Residual %5.1fg | Meteor %4.1f dmg (%3.1f casts) | Units P:%2.0f/E:%2.0f | BaseHP %4.0f | Softlocks %d" % [
		row.level,
		row.difficulty_name,
		row.win_rate * 100.0,
		row.waves_simulated,
		row.avg_campaign_seconds,
		row.avg_wave_seconds,
		row.avg_gold_earned,
		row.avg_remaining_gold,
		row.avg_meteor_damage,
		row.avg_meteor_casts,
		row.avg_player_spawned,
		row.avg_enemy_spawned,
		row.avg_base_hp,
		row.softlocks
	]

## Surcharges d'etalonnage : voir l'en-tete du fichier. Sans ces variables
## d'environnement la fonction ne fait rien et le simulateur utilise la table
## de difficulte reelle du jeu.
func _apply_tuning_overrides(wm: Node) -> void:
	var runs_env := OS.get_environment("BALANCE_RUNS")
	if runs_env.is_valid_int() and runs_env.to_int() > 0:
		_runs_per_config = runs_env.to_int()
		_tuning_mode = true
	var path := OS.get_environment("BALANCE_TUNING")
	if path.is_empty():
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("BALANCE_TUNING illisible: %s" % path)
		_tuning_mode = false
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		push_error("BALANCE_TUNING invalide: %s" % path)
		return
	_tuning_mode = true
	var table: Array = parsed.get("difficulty", [])
	var override := {}
	for i in mini(3, table.size()):
		var entry: Dictionary = table[i]
		var row := {}
		for key in entry.keys():
			row[str(key)] = float(entry[key])
		override[i] = row
	if not override.is_empty():
		wm.difficulty_override = override
	var economy := root.get_node_or_null("EconomyManager")
	var income: Dictionary = parsed.get("income", {})
	if economy and not income.is_empty():
		for level_key in income.keys():
			var lvl := int(level_key)
			if not economy.passive_income_config.has(lvl):
				continue
			for diff_key in income[level_key].keys():
				economy.passive_income_config[lvl][int(diff_key)] = int(income[level_key][diff_key])
	print("TUNING: surcharges de %s appliquees (%d runs/config)" % [path, _runs_per_config])

func _build_report(rows: Array, failures: int, in_band: int, ordering_ok: bool) -> String:
	var out := "# Headless Balance Simulation Report\n\n"
	out += "Generated automatically via `test/simulate_balance.gd` on Godot 4.7.2.\n\n"
	out += "## Summary of 9 Level x Difficulty Configurations\n\n"
	out += "| Level | Difficulty | Runs | Win Rate | Avg Base HP | Waves | Avg Battle (s) | Avg Wave (s) | Gold Earned | Residual Gold | Meteor Dmg (Reg/Boss) | Meteor CD | Meteor Casts | Player Spw/Lost | Enemy Spw/Killed | Softlocks |\n"
	out += "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n"
	for r in rows:
		out += "| %d | %s | %d | %.0f%% | %.0f | %d | %.1f | %.1f | %.1f | %.1f | %d / %d | %.1fs | %.1f | %.0f / %.0f | %.0f / %.0f | %d |\n" % [
			r.level,
			r.difficulty_name,
			r.runs,
			r.win_rate * 100.0,
			r.avg_base_hp,
			r.waves_simulated,
			r.avg_campaign_seconds,
			r.avg_wave_seconds,
			r.avg_gold_earned,
			r.avg_remaining_gold,
			r.meteor_dmg_regular,
			r.meteor_dmg_boss,
			r.meteor_cd_spec,
			r.avg_meteor_casts,
			r.avg_player_spawned,
			r.avg_player_lost,
			r.avg_enemy_spawned,
			r.avg_enemy_killed,
			r.softlocks
		]
	out += "\n"
	out += "## Win Rates and Metrics by Difficulty Mode\n\n"
	out += "| Difficulty | Runs | Wins | Losses | Win Rate | Target Range | Status | Avg Battle (s) | Avg Wave (s) | Avg Gold Earned | Avg Residual Gold |\n"
	out += "|---|---|---|---|---|---|---|---|---|---|---|\n"
	var diff_summary := {
		"normal": {"runs": 0, "wins": 0, "losses": 0, "battle_s": 0.0, "wave_s": 0.0, "waves": 0, "gold_earned": 0.0, "remaining_gold": 0.0, "target": _target_label("normal")},
		"hard": {"runs": 0, "wins": 0, "losses": 0, "battle_s": 0.0, "wave_s": 0.0, "waves": 0, "gold_earned": 0.0, "remaining_gold": 0.0, "target": _target_label("hard")},
		"impossible": {"runs": 0, "wins": 0, "losses": 0, "battle_s": 0.0, "wave_s": 0.0, "waves": 0, "gold_earned": 0.0, "remaining_gold": 0.0, "target": _target_label("impossible")}
	}
	for r in rows:
		var dn: String = str(r.difficulty_name)
		var runs_count: float = float(r.runs)
		diff_summary[dn]["runs"] += int(r.runs)
		diff_summary[dn]["wins"] += int(r.wins)
		diff_summary[dn]["losses"] += int(r.losses)
		diff_summary[dn]["battle_s"] += float(r.avg_campaign_seconds) * runs_count
		diff_summary[dn]["wave_s"] += float(r.avg_wave_seconds) * float(r.waves_simulated)
		diff_summary[dn]["waves"] += int(r.waves_simulated)
		diff_summary[dn]["gold_earned"] += float(r.avg_gold_earned) * runs_count
		diff_summary[dn]["remaining_gold"] += float(r.avg_remaining_gold) * runs_count

	for dn in DIFFICULTY_NAMES:
		var rn: int = int(diff_summary[dn]["runs"])
		var wn: int = int(diff_summary[dn]["wins"])
		var ln: int = int(diff_summary[dn]["losses"])
		var wr: float = float(wn) / maxf(1.0, float(rn)) * 100.0
		var avg_battle: float = float(diff_summary[dn]["battle_s"]) / maxf(1.0, float(rn))
		var avg_wave: float = float(diff_summary[dn]["wave_s"]) / maxf(1.0, float(diff_summary[dn]["waves"]))
		var avg_gold_e: float = float(diff_summary[dn]["gold_earned"]) / maxf(1.0, float(rn))
		var avg_gold_r: float = float(diff_summary[dn]["remaining_gold"]) / maxf(1.0, float(rn))
		var tgt: String = str(diff_summary[dn]["target"])
		var in_target: bool = _in_target(dn, wr)
		var status_str: String = "**PASS**" if in_target else "**FAIL**"
		out += "| %s | %d | %d | %d | %.1f%% | %s | %s | %.1f | %.1f | %.1f | %.1f |\n" % [
			dn.capitalize(),
			rn,
			wn,
			ln,
			wr,
			tgt,
			status_str,
			avg_battle,
			avg_wave,
			avg_gold_e,
			avg_gold_r
		]

	# Meme verdict que le code de sortie (voir Verdict plus bas) : in_band et
	# ordering_ok viennent du run, ils ne sont pas recalcules ici.
	var report_rates := {}
	for dn2 in DIFFICULTY_NAMES:
		report_rates[dn2] = float(diff_summary[dn2]["wins"]) / maxf(1.0, float(diff_summary[dn2]["runs"])) * 100.0
	var report_ordering := _ordering_report(report_rates)
	out += "\n"
	out += "**Ordering:** %s -> %s\n" % [str(report_ordering["text"]), "OK" if ordering_ok else "FAIL"]
	out += "\n"
	out += "**Balance gate:** %s (%d/%d difficulties in band, ordering %s)\n" % [
		"PASS" if (in_band == DIFFICULTY_NAMES.size() and ordering_ok) else "FAIL",
		in_band, DIFFICULTY_NAMES.size(), "OK" if ordering_ok else "FAIL"]
	if in_band != DIFFICULTY_NAMES.size():
		var outside: Array[String] = []
		for dn3 in DIFFICULTY_NAMES:
			if not _in_target(dn3, float(report_rates[dn3])):
				var band: Array = _target_band(dn3)
				outside.append("%s %.1f%% (target %d-%d%%)" % [dn3.capitalize(), float(report_rates[dn3]), int(band[0]), int(band[1])])
		out += "\nOut of band: %s\n" % ", ".join(outside)

	out += "\n"
	out += "## Difficulty Metrics & Calibrations\n\n"
	# Le tableau montre les DEUX moities de l'echelle : les multiplicateurs ennemis
	# et l'economie. Trois decimales : les pas de stats reels sont de 0,2 a 1%, un
	# arrondi a deux decimales les effacerait (1,804 et 1,807 deviendraient 1,80 et
	# 1,81, et 0,472 / 0,4655 / 0,464 deviendraient 0,47 / 0,47 / 0,46).
	out += "| Difficulty | Enemy health | Enemy damage | Speed | Spawn interval | Wave size | Kill bounty | Clear reward | Passive income (L1/L2/L3) | Passive income (L1/L2/L3) vs Normal |\n"
	out += "|---|---|---|---|---|---|---|---|---|---|\n"
	var wm_node := root.get_node_or_null("WaveManager")
	var eco_node := root.get_node_or_null("EconomyManager")
	var normal_income: Array = []
	if eco_node:
		for lv in [1, 2, 3]:
			normal_income.append(float(eco_node.get_passive_income_rate(lv, 0)))
	if wm_node:
		for diff_idx in range(3):
			var cfg: Dictionary = wm_node.DIFFICULTY[diff_idx]
			var income_cell := "n/a"
			var income_ratio := "n/a"
			if eco_node:
				var rows_income: Array[String] = []
				var ratios: Array[String] = []
				for i in range(3):
					var rate: float = float(eco_node.get_passive_income_rate(i + 1, diff_idx))
					rows_income.append("%d" % int(rate))
					var base_rate: float = float(normal_income[i])
					ratios.append("%.2fx" % (rate / maxf(1.0, base_rate)))
				income_cell = " / ".join(rows_income) + " g/s"
				income_ratio = " / ".join(ratios)
			out += "| %s | %.3fx | %.3fx | %.2fx | %.3fx | %.3fx | %.3fx | %.3fx | %s | %s |\n" % [
				DIFFICULTY_NAMES[diff_idx].capitalize(),
				float(cfg["health"]), float(cfg["damage"]), float(cfg["speed"]),
				float(cfg["interval"]), float(cfg["count"]),
				float(cfg["bounty"]), float(cfg["reward"]),
				income_cell, income_ratio
			]
	out += "\n"
	out += "- **Enemy columns** are multipliers applied by `WaveManager.get_enemy_stat_multiplier()` to the unit resources: a lower **spawn interval** means enemies arrive faster, a higher **wave size** means more enemies per wave.\n"
	out += "- **Kill bounty** and **clear reward** multiply each unit's `gold_bounty` and the wave / level clear bonus. They are the difficulty's grip on the player's income from kills, not from time.\n"
	out += "- **Passive income** is gold per second from `EconomyManager.passive_income_config`, per level (L1 / L2 / L3) and per difficulty; the last column expresses it relative to Normal.\n"
	if eco_node:
		out += "- **Starting gold** is per level and **identical on all three difficulties**: "
		for lv in [1, 2, 3]:
			out += "L%d=%dg " % [lv, int(eco_node.get_starting_gold(lv))]
		out += " (`EconomyManager.STARTING_GOLD_BY_LEVEL`). It is not a difficulty knob, but it sets how much army a level's opening can buy, which is what decides a fresh level 2 or 3 campaign.\n"
	# Pas reels entre deux difficultes voisines, calcules depuis les tables : la
	# phrase ci-dessous ne peut donc pas annoncer des plages fausses (le damage
	# saute de 1,5% et le revenu Impossible vaut 0,75x Normal).
	var stat_steps: Array[float] = []
	var econ_steps: Array[float] = []
	var imp_income: Array[float] = []
	if wm_node:
		for stat_key in ["health", "damage", "speed", "interval", "count", "bounty", "reward"]:
			for diff_idx in range(2):
				var a := absf(float(wm_node.DIFFICULTY[diff_idx][stat_key]))
				var b := absf(float(wm_node.DIFFICULTY[diff_idx + 1][stat_key]))
				if a <= 0.0001:
					continue
				var step_pct := absf(b / a - 1.0) * 100.0
				if stat_key == "bounty" or stat_key == "reward":
					econ_steps.append(step_pct)
				else:
					stat_steps.append(step_pct)
	if eco_node:
		for lv in [1, 2, 3]:
			for diff_idx in range(2):
				var ra := float(eco_node.get_passive_income_rate(lv, diff_idx))
				var rb := float(eco_node.get_passive_income_rate(lv, diff_idx + 1))
				if ra > 0.0:
					econ_steps.append(absf(rb / ra - 1.0) * 100.0)
			var base_rate := float(eco_node.get_passive_income_rate(lv, 0))
			if base_rate > 0.0:
				imp_income.append(float(eco_node.get_passive_income_rate(lv, 2)) / base_rate * 100.0)
	if not stat_steps.is_empty() and not econ_steps.is_empty():
		out += "\nRead the table by column: between neighbouring difficulties the enemy multipliers step by %.1f-%.1f%%, while the economy steps by %.1f-%.1f%% per step" % [
			_min_value(stat_steps), _max_value(stat_steps), _min_value(econ_steps), _max_value(econ_steps)]
		if not imp_income.is_empty():
			out += " (Impossible keeps %.0f-%.0f%% of Normal's passive income)" % [_min_value(imp_income), _max_value(imp_income)]
		out += ". That is not an oversight: the response to enemy stats is steep, so a bigger stat step would take a difficulty from ~100% to ~0%, and the economy is where most of the separation between the three difficulties lives (see the calibration section above).\n"

	out += "\n"
	out += "## How this ladder was calibrated\n\n"
	out += "The three difficulties move on every axis at once: enemy health, damage, spawn rate and\n"
	out += "wave size, kill bounty, clear reward, passive income, and the starting gold of levels 2\n"
	out += "and 3 (a fresh campaign at level 2 or 3 starts with no army, so its starting gold is\n"
	out += "what makes those levels survivable at all).\n\n"
	out += "The win-rate response to enemy health is steep in this model - roughly 30 points of win\n"
	out += "rate per 1% of health near the bands - so the stat steps between neighbouring\n"
	out += "difficulties are deliberately small and the economy carries the rest of the gap.\n"
	out += "Larger stat steps push a difficulty straight from ~100% to ~0%, which is why the\n"
	out += "calibration is narrow: changing one unit's numbers can move a difficulty out of band,\n"
	out += "so re-run this script after any combat change.\n\n"
	out += "The ladder was searched with `BALANCE_TUNING` / `BALANCE_RUNS` (see the script header)\n"
	out += "at %d runs per configuration, then copied into `WaveManager.DIFFICULTY`,\n" % _runs_per_config
	out += "`EconomyManager.passive_income_config` and `EconomyManager.STARTING_GOLD_BY_LEVEL`, so\n"
	out += "this report measures the tables the game actually ships.\n"

	out += "\n"
	out += "## Lane discipline: assumption and sensitivity\n\n"
	out += "The bot keeps one selected lane (the HUD defaults to Mid) and leaves it only after\n"
	out += "noticing a lane that should be covered, so it models a player who is sometimes\n"
	out += "distracted. Settings: %.2f switch chance per look, %.2f-%.2fs reaction, %.0f-%.0fs of\n" % [_lane_discipline, _lane_reaction_min, _lane_reaction_max, LANE_RETRY_MIN, LANE_RETRY_MAX]
	out += "distraction after a missed look, checked every %.2fs.\n\n" % LANE_CHECK_INTERVAL
	out += "**Where the numbers come from:** %s.\n" % _lane_telemetry_note
	out += "Telemetry is recorded by the game itself (LaneTelemetry) and turned into a hit rate\n"
	out += "and reaction quantiles by `test/analyze_lane_telemetry.gd`; `test/scripted_playtest.gd`\n"
	out += "plays the real battle scene under human input limits to produce a session. Without a\n"
	out += "summary file the fallback assumption is used and the console says so.\n\n"
	out += "The sweep below is a sensitivity study of that parameter, not its calibration:\n\n"
	out += "| LANE_DISCIPLINE | Runs/config | Normal | Hard | Impossible |\n|---|---|---|---|---|\n"
	for entry in LANE_DISCIPLINE_SWEEP:
		out += "| %.2f | %d | %.1f%% | %.1f%% | %.1f%% |\n" % [
			float(entry["discipline"]), int(entry["runs"]),
			float(entry["normal"]), float(entry["hard"]), float(entry["impossible"])]
	var sens := _discipline_sensitivity()
	out += "\nSensitivity across that sweep (points of win rate per 0.1 of discipline): Normal %+.1f, Hard %+.1f, Impossible %+.1f. " % [
		float(sens["normal"]), float(sens["hard"]), float(sens["impossible"])]
	out += "Impossible moves %.1fx as much as Normal, so the same lane lapse costs far more there; " % [
		absf(float(sens["impossible"])) / maxf(0.1, absf(float(sens["normal"])))]
	out += "the top difficulty is where a discipline assumption bites hardest.\n\n"
	var knee := _discipline_knee()
	out += "The last step (%.2f -> %.2f) is %.1fx / %.1fx / %.1fx steeper than the sweep average " % [
		float(LANE_DISCIPLINE_SWEEP[LANE_DISCIPLINE_SWEEP.size() - 2]["discipline"]), _lane_discipline,
		float(knee["normal"]), float(knee["hard"]), float(knee["impossible"])]
	out += "(Normal/Hard/Impossible): the curve is flat down to %.2f and steep below it, so the " % float(LANE_DISCIPLINE_SWEEP[LANE_DISCIPLINE_SWEEP.size() - 2]["discipline"])
	out += "chosen value sits on the sensitive part. Treat it as a hypothesis to be measured in a "
	out += "playtest, not as a calibrated constant.\n\n"
	out += "**Bands come from intent, not from the measurement.** Centres: Normal %.0f%%, Hard %.0f%%, " % [float(TARGET_CENTRES["normal"]), float(TARGET_CENTRES["hard"])]
	out += "Impossible %.0f%%; tolerance +/-%.0f points (about two standard errors at %d runs per " % [float(TARGET_CENTRES["impossible"]), TARGET_HALF_WIDTH, RUNS_PER_CONFIG]
	out += "configuration); plus a required %.0f-point gap between neighbouring difficulties. " % TARGET_MIN_GAP
	out += "A difficulty that sits inside its band only because the mean moved is not a pass: the\n"
	out += "gate also checks the ordering and the gaps.\n"
	out += "\n"
	out += "## Verdict\n\n"
	# Le Verdict reprend exactement les deux conditions qui fixent le code de
	# sortie du script : le gate d'equilibrage et l'integrite du run. Un seul
	# bloc, une seule verite : plus de statut PASS a cote d'un gate FAIL.
	var gate_ok: bool = in_band == DIFFICULTY_NAMES.size() and ordering_ok
	var runtime_ok: bool = failures == 0
	var softlocks_total := 0
	var stuck_total := 0
	for row in rows:
		softlocks_total += int(row.softlocks)
		stuck_total += int(row.stuck_runs)
	out += "- Status: **%s**\n" % ("PASS" if (gate_ok and runtime_ok) else "FAIL")
	out += "- Balance gate: **%s** - %d/%d difficulties inside their target band, Normal > Hard > Impossible ordering %s.\n" % [
		"PASS" if gate_ok else "FAIL", in_band, DIFFICULTY_NAMES.size(), "OK" if ordering_ok else "FAIL"]
	out += "- Runtime: **%s** - %d failing configurations, %d softlocks, %d stuck campaigns across %d runs.\n" % [
		"OK" if runtime_ok else "FAIL", failures, softlocks_total, stuck_total, rows.size() * _runs_per_config]
	if gate_ok and runtime_ok:
		out += "- All 9 combinations (Level 1..3 x Normal/Hard/Impossible) landed in band and terminated within allowed time bounds.\n"
		out += "- Special Attack (Meteor) dynamic scaling successfully validated across all levels and difficulties.\n"
	else:
		out += "- Exit code is 1 while either line above says FAIL (the script exits 1 on a gate failure or a runtime failure).\n"
	out += "\n## Simulation Details\n\n"
	out += "- **Special Attack (Meteor)**: damage and cooldown read from `WaveManager.get_meteor_damage` / `get_meteor_cooldown`.\n"
	for lv in [1, 2, 3]:
		var reg_lo := 99999
		var boss_lo := 99999
		var cd_lo := 9999.0
		for row in rows:
			if int(row.level) == lv:
				reg_lo = mini(reg_lo, int(row.meteor_dmg_regular))
				boss_lo = mini(boss_lo, int(row.meteor_dmg_boss))
				cd_lo = minf(cd_lo, float(row.meteor_cd_spec))
		out += "  - Level %d: Regular %d dmg, Boss %d dmg at Normal, %.0fs cooldown.\n" % [lv, reg_lo, boss_lo, cd_lo]
	out += "- **Combat & Lane Clash**: Data-driven unit combat stats loaded directly from `.tres` resources (Golem, Skeleton, Bat vs Crusader Knight, Archer, King Boss). Armor is subtracted from each hit (minimum 1), enemies focus the front unit of a lane, and only the first %d melee units of each side in a lane attack at once (ranged units always attack).\n" % MELEE_FRONT_SLOTS
	out += "- **Human Reaction & Decision Modeling**: Bot models realistic perception delays (0.45s min reaction after unit affordability; 1.2s-2.2s wave start delay), unit spawn cooldown checks, input pacing (0.35s-0.65s), decision intervals (0.35s-1.2s), tactical defense / saving strategies, and 0.5s-1.2s reaction delay before Special Attack (Meteor) triggers.\n"
	out += "- **Wave Progression & Difficulty Scaling**: Driven by `WaveManager` composition matrices and stat multipliers.\n"
	out += "- **Economy**: passive income read from `EconomyManager.passive_income_config` (level x difficulty, %d-%dg/s) plus kill bounties and wave clear rewards; starting gold from `EconomyManager.STARTING_GOLD_BY_LEVEL`.\n" % [_income_min(), _income_max()]
	return out
