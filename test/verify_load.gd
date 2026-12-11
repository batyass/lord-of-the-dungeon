extends SceneTree

func _init():
	var errors = []

	var files_to_check = [
		"res://scripts/units/unit_base.gd",
		"res://scripts/battle/battle_field.gd",
		"res://scripts/autoload/wave_manager.gd",
		"res://scripts/autoload/game_manager.gd",
		"res://scripts/autoload/economy_manager.gd",
		"res://scripts/autoload/events.gd",
		"res://globals/global_variables.gd",
		"res://globals/music_manager.gd",
		"res://scenes/ui/menu_backdrop.tscn",
	]

	for path in files_to_check:
		var file = FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("Fichier introuvable: " + path)
		else:
			file.close()

	var audio_files = [
		"res://age_of_war_sprites/audio/sfx/die_01.mp3",
		"res://age_of_war_sprites/audio/sfx/die_02.mp3",
		"res://age_of_war_sprites/audio/sfx/die_03.mp3",
		"res://age_of_war_sprites/audio/sfx/die_04.mp3",
		"res://age_of_war_sprites/audio/sfx/die_05.mp3",
		"res://age_of_war_sprites/audio/sfx/sword_clash_01.mp3",
		"res://age_of_war_sprites/audio/sfx/sword_clash_02.mp3",
		"res://age_of_war_sprites/audio/sfx/stab_01.mp3",
		"res://age_of_war_sprites/audio/sfx/stab_02.mp3",
		"res://assets/audio/music/menu_intro.ogg",
	]

	for path in audio_files:
		var file = FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("Audio introuvable: " + path)
		else:
			file.close()

	var backgrounds = [
		"res://assets/backgrounds/level_1_hell_screen.png",
		"res://assets/backgrounds/level_2_earth_screen.png",
		"res://assets/backgrounds/level_3_sky_screen.png",
		"res://assets/backgrounds/menu_three_realms.webp",
	]

	for path in backgrounds:
		var file = FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("Fond introuvable: " + path)
		else:
			file.close()

	if errors.size() > 0:
		for e in errors:
			print("ERROR: " + e)
		print("FAILED: " + str(errors.size()))
		quit(1)
	else:
		print("SUCCESS: Tous les fichiers sont valides")
		quit(0)
