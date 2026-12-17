extends Node2D
## Aura de couloir : des particules douces des Kenney Particle Pack flottent
## lentement le long de chaque voie, de la base du joueur vers le portail ennemi.
##
## Assets : Kenney Particle Pack (CC0, voir CREDITS.md).
##  - "circle_05" : orbes de lueur douce, le corps de l'aura.
##  - "light_03"  : voiles de lumiere, la brume de l'aura.
##  - "star_06"   : etincelles discretes qui scintillent.
##
## La route est un trapeze vu de trois quarts : plus large devant (bas) que
## derriere (haut). Chaque particule est placee entre _left_x(y) et
## _right_x(y) : l'aura s'arrete donc avant les portails, parallelement a
## leur bord, et garde la forme mesuree sur chaque fond.
##
## Couleur par voie : or pour la voie choisie, rouge pulsant pour une voie
## avec des ennemis, bleu pale sinon.

const GLOW_TEXTURE: Texture2D = preload("res://assets/sprites/vfx/kenney_circle_05.png")
const AURA_TEXTURE: Texture2D = preload("res://assets/sprites/vfx/kenney_light_03.png")
const STAR_TEXTURE: Texture2D = preload("res://assets/sprites/vfx/kenney_star_06.png")
const PARTICLE_SHADER: Shader = preload("res://effects/lane_particle.gdshader")

const KIND_AURA := 0
const KIND_GLOW := 1
const KIND_MOTE := 2
const KIND_STAR := 3

## Nombre de particules de chaque sorte, par voie.
const AURA_COUNT := 5
const GLOW_COUNT := 18
const MOTE_COUNT := 32
const STAR_COUNT := 15

## Tailles des textures Kenney (512 px) une fois posees sur la voie.
## La taille est ensuite reduite dans les voies plus etroites (niveau 3).
const AURA_SIZE_MIN := 0.045
const AURA_SIZE_MAX := 0.065
const GLOW_SIZE_MIN := 0.055
const GLOW_SIZE_MAX := 0.085
const MOTE_SIZE_MIN := 0.026
const MOTE_SIZE_MAX := 0.044
const STAR_SIZE_MIN := 0.024
const STAR_SIZE_MAX := 0.042

## Vitesse lente : fraction de la voie parcourue par seconde. Une particule
## met 25 a 80 secondes pour traverser la voie : l'aura glisse doucement.
const AURA_RATE_MIN := 0.010
const AURA_RATE_MAX := 0.016
const GLOW_RATE_MIN := 0.012
const GLOW_RATE_MAX := 0.019
const MOTE_RATE_MIN := 0.020
const MOTE_RATE_MAX := 0.032
const STAR_RATE_MIN := 0.014
const STAR_RATE_MAX := 0.024

## Marge entre le bord de la voie et le flux, pour ne pas toucher les portails.
const EDGE_PAD := 8.0
## Fondu au debut et a la fin de la voie, en pixels : le flux reste visible
## presque jusqu'aux portails, avec un petit vide propre devant eux.
const FADE_PX := 16.0

## Geometrie de la route, mesuree sur les fonds 1280x720 (captures d'ecran).
## La route est vue de trois quarts : ses bords sont donc souvent diagonaux.
## Chaque niveau a ses propres bords, decrits par des points [y, x] mesures
## sur le fond : la coupe suit le bord, donc elle lui est parallele.
##   left_top / left_bottom   : x du cote gauche au bord arriere / avant
##   right_top / right_bottom : x du cote droit au bord arriere / avant
##   cut_left / cut_right     : coupe verticale d'entree / de sortie
##   left_poly                : bord gauche diagonal, points [y, x]
##   right_poly               : bord droit diagonal, points [y, x]
##   portal                   : bord gauche du portail ovale (niveau 1),
##                              points [y, x] et marge
##   left_portal              : bord droit du portail pourpre du niveau 3
##                              (points [y, x]) et marge
##   ramp                     : bord diagonal cote droit (escalier du niveau 3),
##                              droite x = x_top + dx_per_y * (y - y_top)
const LEVEL_ROAD := {
	1: {
		# Sol horizontal : la coupe d'entree est verticale (barreaux de la
		# porte), le portail bleu a droite est un grand ovale vertical.
		"left_top": 240.0, "left_bottom": 186.0,
		"right_top": 1200.0, "right_bottom": 1200.0,
		"cut_left": 256.0,
		"cut_right": 1200.0,
		"portal": {
			"gap": 8.0,
			"points": [
				[402.0, 1158.0], [416.0, 1161.0], [430.0, 1165.0], [442.0, 1167.0],
				[452.0, 1173.0], [462.0, 1175.0], [470.0, 1182.0], [477.0, 1192.0],
				[481.0, 1200.0],
			],
		},
	},
	2: {
		# Perspective : la rampe en bois descend vers la gauche (bord gauche
		# diagonal, pente -1.62 x/y) et le mur de droite a une base en
		# escalier qui descend vers la droite jusqu'a x=1168.
		"cut_left": 80.0,
		"cut_right": 1180.0,
		"left_poly": [[423.0, 202.0], [489.0, 95.0]],
		"right_poly": [
			[419.0, 1050.0], [429.0, 1062.0], [432.0, 1104.0],
			[436.0, 1128.0], [451.0, 1168.0], [500.0, 1168.0],
		],
	},
	3: {
		# Pont en trapeze : portail pourpre diagonal a gauche, rampe a
		# grec diagonale a droite (x = 1002 + 1.70 * (y - 400)).
		"cut_left": 0.0,
		"left_portal": {
			"gap": 8.0,
			"points": [
				[404.0, 345.0], [408.0, 343.0], [412.0, 340.0], [416.0, 337.0],
				[420.0, 330.0], [422.0, 323.0], [425.0, 312.0], [428.0, 303.0],
				[431.0, 298.0], [434.0, 293.0], [438.0, 288.0], [442.0, 281.0],
				[446.0, 275.0], [450.0, 270.0], [454.0, 266.0], [462.0, 260.0],
			],
		},
		"ramp": {"x_top": 1002.0, "y_top": 400.0, "dx_per_y": 1.70, "x_max": 1110.0},
	},
}
## Petit vide entre deux voies, pour que la lumiere ne se melange pas.
const LANE_GAP_PX := 1.5

const COLOR_GOLD := Color(1.0, 0.72, 0.20)
const COLOR_RED := Color(1.0, 0.26, 0.18)
const COLOR_CYAN := Color(0.50, 0.80, 1.0)

const ALPHA_PLAYER := 1.0
const ALPHA_ENEMY := 1.0
const ALPHA_IDLE := 1.0

## Niveau courant (1, 2 ou 3) : choisit la geometrie de LEVEL_ROAD.
var level := 1
## Ordonnees des trois voies pour le niveau courant, centrees sur la route.
var lane_ys: Array = [430.0, 452.0, 474.0]
## Voie choisie par le joueur : 0 = haut, 1 = milieu, 2 = bas.
var selected_lane := 1
## Voies qui contiennent au moins un ennemi vivant.
var enemy_lanes: Array = [false, false, false]

var _particles: Array = []
var _lane_states: Array = []
var _time := 0.0
var _glow_half: Vector2
var _aura_half: Vector2
var _star_half: Vector2


func _ready() -> void:
	_glow_half = GLOW_TEXTURE.get_size() * 0.5
	_aura_half = AURA_TEXTURE.get_size() * 0.5
	_star_half = STAR_TEXTURE.get_size() * 0.5

	var material := ShaderMaterial.new()
	material.shader = PARTICLE_SHADER
	self.material = material

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217
	# Les voiles et les orbes sont dessines d'abord, les etincelles au-dessus.
	for kind in [KIND_AURA, KIND_GLOW, KIND_MOTE, KIND_STAR]:
		for lane in 3:
			var count := _kind_count(kind)
			for i in count:
				var p := (float(i) + rng.randf()) / float(count)
				_particles.append(_make_particle(rng, lane, kind, p))

	_sync()


func _kind_count(kind: int) -> int:
	match kind:
		KIND_AURA:
			return AURA_COUNT
		KIND_GLOW:
			return GLOW_COUNT
		KIND_MOTE:
			return MOTE_COUNT
	return STAR_COUNT


func _make_particle(rng: RandomNumberGenerator, lane: int, kind: int, p: float) -> Dictionary:
	var particle := {
		"lane": lane,
		"kind": kind,
		"p": p,
		"u": rng.randf_range(-1.0, 1.0),
		"phase": rng.randf_range(0.0, TAU),
		"alpha": 0.5,
		"rot": 0.0,
		"size": 0.05,
		"rate": 0.05,
		"twinkle": 1.0,
	}
	match kind:
		KIND_AURA:
			particle["rate"] = rng.randf_range(AURA_RATE_MIN, AURA_RATE_MAX)
			particle["size"] = rng.randf_range(AURA_SIZE_MIN, AURA_SIZE_MAX)
			particle["alpha"] = rng.randf_range(0.10, 0.16)
			particle["twinkle"] = rng.randf_range(0.4, 0.8)
			particle["rot"] = rng.randf_range(0.0, TAU)
		KIND_GLOW:
			particle["rate"] = rng.randf_range(GLOW_RATE_MIN, GLOW_RATE_MAX)
			particle["size"] = rng.randf_range(GLOW_SIZE_MIN, GLOW_SIZE_MAX)
			particle["alpha"] = rng.randf_range(0.40, 0.55)
			particle["twinkle"] = rng.randf_range(0.5, 1.0)
		KIND_STAR:
			particle["rate"] = rng.randf_range(STAR_RATE_MIN, STAR_RATE_MAX)
			particle["size"] = rng.randf_range(STAR_SIZE_MIN, STAR_SIZE_MAX)
			particle["alpha"] = rng.randf_range(0.65, 0.95)
			particle["twinkle"] = rng.randf_range(1.0, 2.0)
			particle["rot"] = rng.randf_range(0.0, TAU)
		_:
			particle["rate"] = rng.randf_range(MOTE_RATE_MIN, MOTE_RATE_MAX)
			particle["size"] = rng.randf_range(MOTE_SIZE_MIN, MOTE_SIZE_MAX)
			particle["alpha"] = rng.randf_range(0.75, 1.0)
			particle["twinkle"] = rng.randf_range(0.8, 1.6)
	return particle


func _process(delta: float) -> void:
	_time += delta
	for particle in _particles:
		particle["p"] = fposmod(float(particle["p"]) + float(particle["rate"]) * delta, 1.0)
	_sync()
	queue_redraw()


## Recalcule la couleur et l'intensite de chaque voie.
func _sync() -> void:
	_lane_states.clear()
	for lane in 3:
		_lane_states.append(_lane_state(lane))


func _draw() -> void:
	var road := _road_def()
	var bands := _band_bounds()
	var road_top: float = bands[0].x
	var road_bottom: float = bands[2].y

	for particle in _particles:
		var lane: int = particle["lane"]
		var state: Dictionary = _lane_states[lane]
		var tint: Color = state["tint"]
		var kind: int = particle["kind"]

		var top: float = bands[lane].x
		var bottom: float = bands[lane].y
		var center_y := (top + bottom) * 0.5
		var half_h := (bottom - top) * 0.5
		var lateral := 0.32
		if kind == KIND_GLOW or kind == KIND_AURA:
			lateral = 0.34
		var bob := sin(_time * float(particle["twinkle"]) * 0.7 + float(particle["phase"])) * 1.1
		var y := center_y + float(particle["u"]) * half_h * lateral + bob
		var left := _left_x(road, road_top, road_bottom, y) + EDGE_PAD
		var right := _right_x(road, road_top, road_bottom, y) - EDGE_PAD
		if right <= left:
			continue

		var p: float = particle["p"]
		var x := lerpf(left, right, p)
		var fade := smoothstep(0.0, FADE_PX, x - left) * smoothstep(0.0, FADE_PX, right - x)
		var twinkle_amp := 0.16
		if kind == KIND_STAR:
			twinkle_amp = 0.3
		elif kind == KIND_MOTE:
			twinkle_amp = 0.25
		var twinkle := 1.0 - twinkle_amp * 0.5 + twinkle_amp * 0.5 * sin(_time * float(particle["twinkle"]) + float(particle["phase"]))
		var alpha := clampf(float(state["alpha"]) * float(particle["alpha"]) * fade * twinkle, 0.0, 1.0)
		if alpha <= 0.002:
			continue
		var color := Color(tint.r, tint.g, tint.b, alpha)

		# Les voies plus etroites (niveau 3) gardent des particules plus fines.
		var size_scale := clampf(half_h / 10.5, 0.8, 1.0)
		var sprite_scale: float = particle["size"] * size_scale
		match kind:
			KIND_AURA:
				draw_set_transform(Vector2(x, y), float(particle["rot"]) + _time * 0.05, Vector2(sprite_scale, sprite_scale))
				draw_texture(AURA_TEXTURE, -_aura_half, color)
			KIND_GLOW, KIND_MOTE:
				draw_set_transform(Vector2(x, y), 0.0, Vector2(sprite_scale, sprite_scale))
				draw_texture(GLOW_TEXTURE, -_glow_half, color)
			KIND_STAR:
				draw_set_transform(Vector2(x, y), float(particle["rot"]) + _time * 0.12, Vector2(sprite_scale, sprite_scale))
				draw_texture(STAR_TEXTURE, -_star_half, color)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Hauteurs des trois bandes, avec un petit vide entre elles.
func _band_bounds() -> Array:
	var y0: float = float(lane_ys[0])
	var y1: float = float(lane_ys[1])
	var y2: float = float(lane_ys[2])
	var mid01 := (y0 + y1) * 0.5
	var mid12 := (y1 + y2) * 0.5
	return [
		Vector2(y0 - (mid01 - y0), mid01 - LANE_GAP_PX),
		Vector2(mid01 + LANE_GAP_PX, mid12 - LANE_GAP_PX),
		Vector2(mid12 + LANE_GAP_PX, y2 + (y2 - mid12)),
	]


## Geometrie du niveau courant.
func _road_def() -> Dictionary:
	return LEVEL_ROAD.get(clampi(level, 1, 3), LEVEL_ROAD[1])


## Bornes verticales de la route (haut, bas) deduites des trois voies.
static func road_vertical_bounds(lane_ys: Array) -> Vector2:
	var y0: float = float(lane_ys[0])
	var y1: float = float(lane_ys[1])
	var y2: float = float(lane_ys[2])
	var mid01 := (y0 + y1) * 0.5
	var mid12 := (y1 + y2) * 0.5
	return Vector2(y0 - (mid01 - y0), y2 + (y2 - mid12))

## x de la limite gauche (cote base du joueur) a la hauteur y. Sert aussi aux
## unites : elles s'arretent sur cette ligne, donc en biais devant le portail.
static func left_limit_x(level_num: int, y: float, lane_ys: Array) -> float:
	var road: Dictionary = LEVEL_ROAD.get(clampi(level_num, 1, 3), LEVEL_ROAD[1])
	var bounds := road_vertical_bounds(lane_ys)
	return _left_x(road, bounds.x, bounds.y, y)

## x de la limite droite (cote portail ennemi) a la hauteur y.
static func right_limit_x(level_num: int, y: float, lane_ys: Array) -> float:
	var road: Dictionary = LEVEL_ROAD.get(clampi(level_num, 1, 3), LEVEL_ROAD[1])
	var bounds := road_vertical_bounds(lane_ys)
	return _right_x(road, bounds.x, bounds.y, y)

## x du bord gauche a la hauteur y : cote diagonal, coupe verticale, bord
## gauche diagonal mesure (left_poly), ou bord droit du portail pourpre.
static func _left_x(road: Dictionary, road_top: float, road_bottom: float, y: float) -> float:
	var t := clampf((y - road_top) / maxf(1.0, road_bottom - road_top), 0.0, 1.0)
	var x := 0.0
	if road.has("left_top"):
		x = maxf(lerpf(float(road["left_top"]), float(road["left_bottom"]), t), float(road.get("cut_left", 0.0)))
	elif road.has("cut_left"):
		x = float(road["cut_left"])
	if road.has("left_poly"):
		x = maxf(x, _polyline_x(road["left_poly"], y))
	if road.has("left_portal"):
		var left_portal: Dictionary = road["left_portal"]
		x = maxf(x, _polyline_x(left_portal["points"], y) + float(left_portal["gap"]))
	return x


## x d'une polyligne [y, x] a la hauteur y (interpolation lineaire).
static func _polyline_x(points: Array, y: float) -> float:
	if y <= float(points[0][0]):
		return float(points[0][1])
	for i in range(1, points.size()):
		var y1: float = float(points[i][0])
		if y <= y1:
			var y0: float = float(points[i - 1][0])
			var x0: float = float(points[i - 1][1])
			var x1: float = float(points[i][1])
			return lerpf(x0, x1, (y - y0) / maxf(0.001, y1 - y0))
	return float(points[points.size() - 1][1])


## x du bord droit a la hauteur y : cote diagonal, coupe verticale, bord du
## portail ovale (polyline), bord droit diagonal mesure (right_poly) ou rampe.
static func _right_x(road: Dictionary, road_top: float, road_bottom: float, y: float) -> float:
	var t := clampf((y - road_top) / maxf(1.0, road_bottom - road_top), 0.0, 1.0)
	var x := 100000.0
	if road.has("right_top"):
		x = minf(lerpf(float(road["right_top"]), float(road["right_bottom"]), t), float(road.get("cut_right", x)))
	elif road.has("cut_right"):
		x = float(road["cut_right"])
	if road.has("portal"):
		var portal: Dictionary = road["portal"]
		x = minf(x, _polyline_x(portal["points"], y) - float(portal["gap"]))
	if road.has("right_poly"):
		x = minf(x, _polyline_x(road["right_poly"], y))
	if road.has("ramp"):
		var ramp: Dictionary = road["ramp"]
		var ramp_x := float(ramp["x_top"]) + float(ramp["dx_per_y"]) * (y - float(ramp["y_top"]))
		x = minf(x, minf(ramp_x, float(ramp["x_max"])))
	return x


## Couleur et intensite d'une voie.
func _lane_state(lane: int) -> Dictionary:
	var has_enemies := lane < enemy_lanes.size() and bool(enemy_lanes[lane])
	var is_selected := lane == selected_lane
	var pulse := 0.75 + 0.25 * sin(_time * 2.0)

	if is_selected and has_enemies:
		# Voie choisie avec des ennemis : la couleur oscille entre or et rouge.
		var blend := 0.5 + 0.5 * sin(_time * 2.0)
		return {"tint": COLOR_GOLD.lerp(COLOR_RED, blend), "alpha": ALPHA_PLAYER}
	if is_selected:
		return {"tint": COLOR_GOLD, "alpha": ALPHA_PLAYER}
	if has_enemies:
		return {"tint": COLOR_RED, "alpha": ALPHA_ENEMY * pulse}
	return {"tint": COLOR_CYAN, "alpha": ALPHA_IDLE}
