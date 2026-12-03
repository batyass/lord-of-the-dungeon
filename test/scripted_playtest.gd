extends SceneTree

## Playtest scripte : joue la VRAIE scene de bataille (HUD, unites, vagues,
## economie) avec un agent dont les seules limites sont celles d'un joueur
## devant l'ecran :
##   - il ne lit le plateau que toutes les LOOK_INTERVAL secondes ;
##   - il met CLICK_LATENCY secondes a cliquer sur le selecteur de ligne ;
##   - il achete a cadence BUY_INTERVAL, en respectant les cooldowns du jeu.
## On ne lui donne AUCUNE probabilite de "bien viser" : le hit rate et les
## delais mesures par test/analyze_lane_telemetry.gd sortent de ces limites.
##
## Les autoloads sont lus via /root (comme simulate_balance.gd) : les
## identifiants d'autoload ne se resolvent pas en mode --script.
##
## Usage :
##   godot --headless --path . --script res://test/scripted_playtest.gd

const LOOK_INTERVAL := 0.45
const CLICK_LATENCY := 0.18
const BUY_INTERVAL := 0.6
const MAX_SECONDS := 180.0
const TIME_SCALE := 2.0
const STATE_PLAYING := 1
const TEAM_PLAYER := 0

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	Engine.time_scale = TIME_SCALE
	var packed: PackedScene = load("res://scenes/battle/battle_field.tscn")
	if packed == null:
		push_error("Scene de bataille introuvable")
		quit(1)
		return
	var battle := packed.instantiate()
	root.add_child(battle)
	current_scene = battle
	var agent := Agent.new()
	agent.battle = battle
	root.add_child(agent)

class Agent extends Node:
	var battle: Node
	var hud: Node
	var gm: Node
	var eco: Node
	var events: Node
	var elapsed := 0.0
	var next_look := 0.0
	var next_buy := 0.0
	var pending_lane := -1
	var pending_at := 0.0
	var cooldowns := {}
	var roster: Array[Resource] = []
	var finished := false

	func _ready() -> void:
		hud = battle.get_node_or_null("HUD")
		gm = get_node_or_null("/root/GameManager")
		eco = get_node_or_null("/root/EconomyManager")
		events = get_node_or_null("/root/Events")
		var wm := get_node_or_null("/root/WaveManager")
		if wm:
			roster = UnitRosters.load_units(UnitRosters.PLAYER_BY_LEVEL.get(int(wm.current_level), []))
		print("Playtest: %d unites au roster | look %.2fs | clic %.2fs | %.0fs max | time_scale %.1f" % [
			roster.size(), LOOK_INTERVAL, CLICK_LATENCY, MAX_SECONDS, TIME_SCALE])

	func _process(delta: float) -> void:
		if finished:
			return
		elapsed += delta
		for key in cooldowns.keys():
			cooldowns[key] = maxf(0.0, float(cooldowns[key]) - delta)

		if elapsed >= MAX_SECONDS:
			_finish("duree atteinte")
			return
		if gm == null or int(gm.current_state) != STATE_PLAYING:
			_finish("partie terminee")
			return
		if hud == null or battle == null or not is_instance_valid(battle):
			return

		# Le clic part avec du retard : c'est la limite qu'on mesure.
		if pending_lane >= 0 and elapsed >= pending_at:
			hud.select_lane(pending_lane)
			pending_lane = -1

		# Lecture du plateau a cadence humaine.
		if elapsed >= next_look:
			next_look = elapsed + LOOK_INTERVAL
			var threat: int = battle._get_highest_threat_lane_for_player()
			if threat != int(hud.get_selected_lane()) and pending_lane < 0:
				pending_lane = threat
				pending_at = elapsed + CLICK_LATENCY

		if elapsed >= next_buy:
			next_buy = elapsed + BUY_INTERVAL
			_try_buy()

	## Sous pression, un joueur sort son unite lourde ; sinon il remplit la ligne
	## avec du pas cher. Sans ca l'agent meurt en 40 s et n'a pas le temps de
	## basculer assez de fois pour qu'une mesure existe.
	func _try_buy() -> void:
		if eco == null or events == null:
			return
		var enemy_total := 0
		for count in battle._lane_enemy_counts():
			enemy_total += int(count)
		var under_pressure: bool = enemy_total >= 3 or battle._player_base_hp() < 1800.0
		var best: Resource = null
		for unit in roster:
			if float(cooldowns.get(unit.id, 0.0)) > 0.0:
				continue
			if not eco.can_afford(TEAM_PLAYER, int(unit.gold_cost)):
				continue
			if best == null:
				best = unit
			elif under_pressure and int(unit.gold_cost) > int(best.gold_cost):
				best = unit
			elif not under_pressure and int(unit.gold_cost) < int(best.gold_cost):
				best = unit
		if best == null:
			return
		eco.spend_gold(TEAM_PLAYER, int(best.gold_cost))
		events.unit_spawn_requested.emit(best, TEAM_PLAYER)
		cooldowns[best.id] = maxf(0.1, float(best.spawn_cooldown))

	func _finish(reason: String) -> void:
		finished = true
		print("Playtest termine: %s apres %.1fs de jeu" % [reason, elapsed])
		Engine.time_scale = 1.0
		get_tree().quit(0)
