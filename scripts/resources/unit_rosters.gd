extends RefCounted
class_name UnitRosters

## Rosters par niveau, seule source de verite pour le HUD, le WaveManager et
## le simulateur d'equilibrage.
## Joueur : cartes 1, 2 et 3 du HUD. Ennemi : [melee, ranged, boss].

const PLAYER_BY_LEVEL := {
	1: [
		"res://resources/units/bat.tres",
		"res://resources/units/skeleton.tres",
		"res://resources/units/golem.tres",
	],
	2: [
		# Une seule espece au niveau 2 : trois meutes de loups-garous, chacune
		# teintee differemment (gris, givre, sang). Les statistiques des deux
		# variantes reprennent celles des unites remplacees (orc brute, monstre
		# de sang) a l'identique : l'equilibrage ne bouge pas.
		"res://resources/units/werewolf.tres",
		"res://resources/units/frost_werewolf.tres",
		"res://resources/units/blood_werewolf.tres",
	],
	3: [
		# Demon Overlord (pack itch.io "Demon Overlord 2D Pixel Art", licence
		# libre d'usage en jeu) : remplace le demon cendré chibi. Animations
		# 8 frames de 160 px, pieds alignes sur y = 151 de la cellule.
		"res://resources/units/demon_overlord.tres",
		"res://resources/units/gorgon_seer.tres",
		"res://resources/units/gorgon_sentinel.tres",
	],
}

const ENEMY_BY_LEVEL := {
	# Niveau 1 : les aventuriers humains (chevalier heros, chasseresse, roi),
	# pas les chevaliers ennemis des niveaux suivants.
	1: [
		"res://resources/units/enemy_warrior.tres",
		"res://resources/units/enemy_archer.tres",
		"res://resources/units/enemy_boss.tres",
	],
	2: [
		"res://resources/units/knight_sun.tres",
		"res://resources/units/pyromancer.tres",
		"res://resources/units/enemy_boss.tres",
	],
	3: [
		"res://resources/units/knight_celestial.tres",
		"res://resources/units/storm_oracle.tres",
		"res://resources/units/medusa.tres",
	],
}

## Roster de secours si un niveau est incomplet : on prefere une vague
## jouable a une vague qui n'avance plus.
const FALLBACK_ENEMY := [
	"res://resources/units/enemy_warrior.tres",
	"res://resources/units/enemy_archer.tres",
	"res://resources/units/enemy_boss.tres",
]

## Charge les ressources existantes d'une liste de chemins, en ignorant les
## fichiers absents (avertissement) au lieu de propager des null.
static func load_units(paths: Array) -> Array[Resource]:
	var units: Array[Resource] = []
	for path in paths:
		var unit := load(str(path)) as Resource
		if unit == null:
			push_warning("UnitRosters: ressource introuvable: %s" % str(path))
			continue
		units.append(unit)
	return units
