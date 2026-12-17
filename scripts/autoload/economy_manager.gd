extends Node

const DEFAULT_STARTING_GOLD: int = 100
const DEFAULT_ENEMY_STARTING_GOLD: int = 0
## Or de depart par niveau. Les niveaux tardifs ouvrent sur des vagues plus
## grosses : demarrer le niveau 3 avec 100 g rendait sa premiere vague
## quasi impossible a tenir (voir test/balance_report.md).
const STARTING_GOLD_BY_LEVEL: Dictionary = {1: 100, 2: 190, 3: 280}

var player_gold: int = DEFAULT_STARTING_GOLD
var enemy_gold: int = DEFAULT_ENEMY_STARTING_GOLD
var passive_income_rate: int = 20 # Starting gold per second
var income_accumulator: float = 0.0
var previous_income_rate: int = 0
var income_game_state: int = 0

# Configuration passive income (modifiable par le joueur via menu)
# Structure: {level: {difficulty: gold_per_second}}
# Source de vérité unique : ne pas dupliquer ces valeurs ailleurs.
# La difficulte resserre ce revenu, mais chaque palier a ete releve (~+50%)
# pour que le joueur puisse reconstruire une armee entre deux vagues.
# En Impossible, le revenu passif reste celui de Difficile : les PV, degats,
# vitesse et primes plus basses separent deja les deux difficultes.
# Niveau 1: Normal=12, Difficile=10, Impossible=10
# Niveau 2: Normal=15, Difficile=13, Impossible=13
# Niveau 3: Normal=18, Difficile=16, Impossible=16
var passive_income_config: Dictionary = {
	1: {0: 12, 1: 10, 2: 10},
	2: {0: 15, 1: 13, 2: 13},
	3: {0: 18, 1: 16, 2: 16}
}

# Différentes difficultés
var current_game_difficulty: int = 0 # 0=Normal, 1=Difficile, 2=Impossible

# Helper pour obtenir le taux de revenu passif pour un niveau + difficulté
func get_passive_income_rate(level: int, difficulty: int = 0) -> int:
	var lvl: int = clampi(level, 1, 3)
	var diff: int = clampi(difficulty, 0, 2)
	if passive_income_config.has(lvl) and passive_income_config[lvl].has(diff):
		return passive_income_config[lvl][diff]
	return 20

# Helper pour changer la difficulté
func set_difficulty(diff: int) -> void:
	current_game_difficulty = diff

# La difficulté est lue à chaque appel depuis GlobalVariables : le choix fait
# dans difficulty_selection.gd est donc toujours celui utilisé, même si aucun
# set_difficulty() n'a été appelé (ou si l'ordre d'initialisation change).
func get_current_difficulty() -> int:
	var global_vars = get_node_or_null("/root/GlobalVariables")
	if global_vars:
		var selected = global_vars.get("current_difficulty")
		if selected != null:
			return clampi(int(selected), 0, 2)
	return clampi(current_game_difficulty, 0, 2)

func get_current_passive_income_rate() -> int:
	var diff: int = get_current_difficulty()
	var level: int = WaveManager.current_level
	var base_income: int = get_passive_income_rate(level, diff)
	# Mode divin : chaque boss apparu releve le revenu passif.
	# Les autres modes gardent la table passive_income_config telle quelle.
	base_income += WaveManager.get_divine_income_bonus()
	return maxi(1, base_income)

func _ready() -> void:
	Events.unit_died.connect(_on_unit_died)
	# Initialiser la difficulté depuis GlobalVariables
	var global_vars = get_node_or_null("/root/GlobalVariables")
	if global_vars:
		var diff_map = {
			"normal": 0,
			"hard": 1,
			"impossible": 2
		}
		if global_vars.current_difficulty in diff_map:
			current_game_difficulty = diff_map[global_vars.current_difficulty]
		reset_economy()

func reset_economy(starting_gold: int = DEFAULT_STARTING_GOLD) -> void:
	player_gold = starting_gold
	enemy_gold = DEFAULT_ENEMY_STARTING_GOLD
	income_accumulator = 0.0
	previous_income_rate = -5
	income_game_state = GameManager.current_state
	Events.gold_changed.emit(GameManager.Team.PLAYER, player_gold, 0)
	Events.gold_changed.emit(GameManager.Team.ENEMY, enemy_gold, 0)

func get_starting_gold(level: int) -> int:
	return int(STARTING_GOLD_BY_LEVEL.get(clampi(level, 1, 3), DEFAULT_STARTING_GOLD))

## starting_gold < 0 : utilise STARTING_GOLD_BY_LEVEL pour le niveau courant.
func reset_for_level(starting_gold: int = -1) -> void:
	if starting_gold < 0:
		starting_gold = get_starting_gold(WaveManager.current_level)
	reset_economy(starting_gold)

func _process(delta: float) -> void:
	var current_rate = get_current_passive_income_rate()
	if current_rate != previous_income_rate:
		previous_income_rate = current_rate
		Events.gold_changed.emit(GameManager.Team.PLAYER, player_gold, 0)
	if GameManager.current_state != income_game_state:
		income_game_state = GameManager.current_state
		income_accumulator = 0.0
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	
	income_accumulator += delta
	while income_accumulator >= 1.0:
		income_accumulator -= 1.0
		add_gold(GameManager.Team.PLAYER, current_rate)

func can_afford(team: int, amount: int) -> bool:
	if team == GameManager.Team.PLAYER:
		return player_gold >= amount
	return enemy_gold >= amount

func spend_gold(team: int, amount: int) -> bool:
	if not can_afford(team, amount):
		return false
	if team == GameManager.Team.PLAYER:
		player_gold -= amount
		Events.gold_changed.emit(team, player_gold, -amount)
	else:
		enemy_gold -= amount
		Events.gold_changed.emit(team, enemy_gold, -amount)
	return true

func add_gold(team: int, amount: int) -> void:
	if team == GameManager.Team.PLAYER:
		player_gold += amount
		GameManager.total_gold_earned += amount
		Events.gold_changed.emit(team, player_gold, amount)
	else:
		enemy_gold += amount
		Events.gold_changed.emit(team, enemy_gold, amount)

func _on_unit_died(_unit: Node2D, team: int, gold_bounty: int) -> void:
	if gold_bounty <= 0:
		return
	# When enemy dies, player receives bounty
	if team == GameManager.Team.ENEMY:
		add_gold(GameManager.Team.PLAYER, gold_bounty)
	else:
		add_gold(GameManager.Team.ENEMY, gold_bounty)
