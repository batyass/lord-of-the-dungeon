extends Node

## Telemetrie du selecteur de ligne.
##
## Enregistre ce qu'un joueur voit et ce qu'il fait pendant une vraie session,
## pour MESURER la discipline de ligne au lieu de la supposer : combien de fois
## il bascule, vers quelle ligne, et combien de temps il met a reagir a une
## ligne qui se fait ouvrir.
##
## Une ligne JSON par evenement dans user://lane_telemetry_<session>.jsonl :
##   {"k":"s","t":12.5,"sel":1,"threat":2,"lanes":[0,1,0],"hp":2410}   echantillon
##   {"k":"w","t":13.1,"from":1,"to":2,"threat":2,"lanes":[0,1,0],"hp":2410}  bascule
##
## Analyse : test/analyze_lane_telemetry.gd
##   -> test/lane_telemetry_summary.json, lu par test/simulate_balance.gd.

var enabled := true
var _file: FileAccess = null
var _lines := 0

func _ready() -> void:
	if not enabled:
		return
	var path := "user://lane_telemetry_%d.jsonl" % int(Time.get_unix_time_from_system())
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("LaneTelemetry: impossible d'ouvrir %s" % path)

## Etat du plateau tel que le joueur peut le lire (pas un etat interne du jeu).
func record_sample(selected_lane: int, threat_lane: int, lanes: Array, base_hp: float) -> void:
	_write({"k": "s", "t": _now(), "sel": selected_lane, "threat": threat_lane, "lanes": lanes, "hp": base_hp})

func record_switch(from_lane: int, to_lane: int, threat_lane: int, lanes: Array, base_hp: float) -> void:
	_write({"k": "w", "t": _now(), "from": from_lane, "to": to_lane, "threat": threat_lane, "lanes": lanes, "hp": base_hp})

func _write(payload: Dictionary) -> void:
	if _file == null:
		return
	_file.store_line(JSON.stringify(payload))
	_lines += 1
	if _lines % 40 == 0:
		_file.flush()

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _exit_tree() -> void:
	if _file:
		_file.flush()
		_file.close()
		_file = null
