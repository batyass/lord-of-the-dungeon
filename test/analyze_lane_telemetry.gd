extends SceneTree

## Analyse des sessions de telemetrie de ligne (voir scripts/autoload/lane_telemetry.gd).
##
## Mesure ce que le simulateur suppose aujourd'hui :
##  - hit rate : part des bascules qui visaient effectivement la ligne a couvrir
##    a l'instant du clic ;
##  - delai de reaction : temps entre le moment ou la ligne selectionnee n'etait
##    plus la bonne et la bascule qui la corrige.
##
## Ecrit res://test/lane_telemetry_summary.json, lu par test/simulate_balance.gd
## pour fixer LANE_DISCIPLINE et la fenetre de reaction.
##
## Usage :
##   godot --headless --path . --script res://test/analyze_lane_telemetry.gd

const SUMMARY_PATH := "res://test/lane_telemetry_summary.json"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var files := _session_files()
	if files.is_empty():
		print("Aucune session de telemetrie dans user://.")
		print("Joue une session, ou lance test/scripted_playtest.gd, puis relance cette analyse.")
		quit(1)
		return

	var total_switches := 0
	var total_hits := 0
	var delays: Array[float] = []
	var span := 0.0
	for path in files:
		var session := _load_session(path)
		if session.switches.size() == 0:
			continue
		span += float(session.span)
		total_switches += session.switches.size()
		total_hits += int(session.hits)
		delays.append_array(session.delays)

	if total_switches == 0:
		print("Les sessions ne contiennent aucune bascule de ligne.")
		quit(1)
		return

	delays.sort()
	var hit_rate := float(total_hits) / float(total_switches)
	var p25 := _percentile(delays, 0.25)
	var median := _percentile(delays, 0.5)
	var p75 := _percentile(delays, 0.75)
	var per_minute := float(total_switches) / maxf(0.01, span / 60.0)
	var source := OS.get_environment("LANE_TELEMETRY_SOURCE")
	if source == "":
		source = "unlabelled"

	print("=== Lane telemetry ===")
	print("Sessions: %d | switches: %d | hit rate: %.1f%% | switches/min: %.1f" % [
		files.size(), total_switches, hit_rate * 100.0, per_minute])
	print("Reaction delay (s, measured to the switch): p25 %.2f | median %.2f | p75 %.2f  (n=%d)" % [
		p25, median, p75, delays.size()])
	print("Source: %s" % source)

	var summary := {
		"source": source,
		"sessions": files.size(),
		"switches": total_switches,
		"switches_per_minute": per_minute,
		"hit_rate": hit_rate,
		"reaction_p25": p25,
		"reaction_median": median,
		"reaction_p75": p75,
		"reaction_samples": delays.size(),
	}
	var file := FileAccess.open(SUMMARY_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Impossible d'ecrire %s" % SUMMARY_PATH)
		quit(1)
		return
	file.store_string(JSON.stringify(summary, "  "))
	file.close()
	print("Summary written to %s" % SUMMARY_PATH)
	quit(0)

func _session_files() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open("user://")
	if dir == null:
		return result
	for name in dir.get_files():
		if name.begins_with("lane_telemetry_") and name.ends_with(".jsonl"):
			result.append("user://" + name)
	result.sort()
	return result

## Chaque bascule : "etait-ce la bonne ligne ?" et "combien de temps pour y aller ?".
func _load_session(path: String) -> Dictionary:
	var samples: Array = []
	var switches: Array = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"switches": [], "hits": 0, "delays": [], "span": 0.0}
	var first_t := INF
	var last_t := -INF
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line.is_empty():
			continue
		var parsed = JSON.parse_string(line)
		if not (parsed is Dictionary):
			continue
		var t := float(parsed.get("t", 0.0))
		first_t = minf(first_t, t)
		last_t = maxf(last_t, t)
		if str(parsed.get("k", "")) == "s":
			samples.append(parsed)
		elif str(parsed.get("k", "")) == "w":
			switches.append(parsed)
	file.close()

	samples.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	var hits := 0
	var delays: Array[float] = []
	for sw in switches:
		var to_lane := int(sw.get("to", -1))
		var threat := int(sw.get("threat", -1))
		if to_lane == threat:
			hits += 1
		var sw_t := float(sw.get("t", 0.0))
		var leak_start := _leak_start(samples, sw_t)
		if leak_start >= 0.0:
			delays.append(maxf(0.0, sw_t - leak_start))
	var session_span := 0.0 if switches.is_empty() else maxf(0.0, last_t - first_t)
	return {"switches": switches, "hits": hits, "delays": delays, "span": session_span}

## Debut du dernier intervalle continu ou la ligne selectionnee n'etait pas la
## bonne, juste avant la bascule. -1 si le joueur a bascule sans qu'il y ait eu
## besoin (initiative personnelle).
func _leak_start(samples: Array, switch_time: float) -> float:
	var index := -1
	for i in range(samples.size()):
		if float(samples[i].get("t", 0.0)) <= switch_time:
			index = i
		else:
			break
	if index < 0:
		return -1.0
	var start := -1.0
	while index >= 0:
		var sample: Dictionary = samples[index]
		if int(sample.get("sel", -1)) != int(sample.get("threat", -1)):
			start = float(sample.get("t", 0.0))
			index -= 1
		else:
			break
	return start

func _percentile(sorted_values: Array[float], fraction: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx := clampi(int(round(float(sorted_values.size() - 1) * fraction)), 0, sorted_values.size() - 1)
	return sorted_values[idx]
