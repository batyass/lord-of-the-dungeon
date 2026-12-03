extends Node2D
class_name StatusVfx

## Effets PVFX Foundry (CC0) joues en surimpression d'une unite.
## Les planches sont des grilles fixes de 8 colonnes, une cellule par image.
## Les effets "loop" restent accroches tant que le statut est actif.
##
## La taille demandee est une hauteur MONDE (celle du corps de l'unite), pas un
## facteur arbitraire : l'art de l'effet est mesure puis redimensionne pour faire
## environ la taille du personnage, et recentre sur son propre dessin.
## Avant, le facteur venait de sprite_scale (un rapport de cellule) : un demon a
## 3.04x recevait une flamme de ~280 px pour un corps de 67 px, centree sur les
## pieds, donc a moitie sous la route.

const COLUMNS := 8

## weight : poids visuel de l'effet par rapport au corps (1.0 = meme hauteur).
const SHEETS := {
	"petrify": {"path": "res://assets/sprites/vfx/status_petrified.png", "frames": 17, "fps": 14.0, "weight": 1.05},
	"burn": {"path": "res://assets/sprites/vfx/status_burn.png", "frames": 12, "fps": 13.0, "weight": 1.00},
	"slow": {"path": "res://assets/sprites/vfx/status_slow.png", "frames": 16, "fps": 12.0, "weight": 1.00},
	"heal": {"path": "res://assets/sprites/vfx/heal_glow.png", "frames": 21, "fps": 13.0, "weight": 0.85},
	"fire": {"path": "res://assets/sprites/vfx/fire_impact.png", "frames": 13, "fps": 14.0, "weight": 0.90},
}

static var _textures: Dictionary = {}
## Bbox de l'art par feuille, en pixels de cellule centree (une mesure par feuille).
static var _bboxes: Dictionary = {}

var _frames := 1
var _fps := 12.0
var _loop := false
var _timer := 0.0
var _frame := 0
var _sprite: Sprite2D = null
var _texture_key := ""
var _art_scale := 1.0
var _art_center := Vector2.ZERO

## target_height_px : hauteur du corps de l'unite en pixels monde.
static func play_once(parent: Node, key: String, pos: Vector2, target_height_px: float) -> Node2D:
	return _spawn(parent, key, pos, target_height_px, false)

static func play_loop(parent: Node, key: String, pos: Vector2, target_height_px: float) -> Node2D:
	return _spawn(parent, key, pos, target_height_px, true)

static func _spawn(parent: Node, key: String, pos: Vector2, target_height_px: float, loop: bool) -> Node2D:
	if parent == null or not SHEETS.has(key) or not is_instance_valid(parent):
		return null
	var spec: Dictionary = SHEETS[key]
	var node := StatusVfx.new()
	node._frames = int(spec.frames)
	node._fps = float(spec.fps)
	node._texture_key = key
	node._loop = loop
	var bbox := _cell_bbox(key)
	node._art_center = bbox.position + bbox.size * 0.5
	var art_h := maxf(1.0, bbox.size.y)
	node._art_scale = clampf(maxf(8.0, target_height_px) * float(spec.weight) / art_h, 0.05, 8.0)
	node.position = pos
	parent.add_child(node)
	return node

static func _texture(key: String) -> Texture2D:
	if _textures.has(key):
		return _textures[key]
	var path := str(SHEETS[key].path)
	var tex := load(path) as Texture2D
	if tex == null:
		push_warning("StatusVfx: texture introuvable: %s" % path)
	_textures[key] = tex
	return tex

## Union des pixels opaques de toutes les frames, exprimee dans l'espace d'une
## cellule centree sur elle-meme (0,0 = centre de la cellule).
static func _cell_bbox(key: String) -> Rect2:
	var tex := _texture(key)
	var frames: int = int(SHEETS[key].frames)
	var rows: int = maxi(1, ceili(float(frames) / float(COLUMNS)))
	if tex == null:
		return Rect2(Vector2(-8.0, -8.0), Vector2(16.0, 16.0))
	var cache_key := "%s#%d" % [str(SHEETS[key].path), frames]
	if _bboxes.has(cache_key):
		return _bboxes[cache_key]
	var cell_w := float(tex.get_width()) / float(COLUMNS)
	var cell_h := float(tex.get_height()) / float(rows)
	var half := Vector2(cell_w, cell_h) * 0.5
	var img: Image = tex.get_image()
	var union := Rect2()
	var first := true
	if img != null:
		if img.is_compressed():
			img.decompress()
		for f in frames:
			var col := f % COLUMNS
			var row := int(float(f) / float(COLUMNS))
			var region := img.get_region(Rect2i(int(cell_w * col), int(cell_h * row), int(cell_w), int(cell_h)))
			var used := region.get_used_rect()
			if used.size == Vector2i.ZERO:
				continue
			var used_centred := Rect2(Vector2(used.position) - half, Vector2(used.size))
			union = used_centred if first else union.merge(used_centred)
			first = false
	if first:
		union = Rect2(-half, Vector2(cell_w, cell_h))
	_bboxes[cache_key] = union
	return union

func _ready() -> void:
	var tex := _texture(_texture_key)
	if tex == null:
		queue_free()
		return
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.hframes = COLUMNS
	_sprite.vframes = maxi(1, ceili(float(_frames) / float(COLUMNS)))
	_sprite.frame = 0
	_sprite.scale = Vector2.ONE * _art_scale
	# Recentre le dessin de l'effet sur le point demande, pas la cellule brute.
	_sprite.position = -_art_center * _art_scale
	# Au-dessus du sprite de l'unite (qui occupe z_index +1 dans un parent).
	_sprite.z_index = 2
	add_child(_sprite)

func _process(delta: float) -> void:
	if _sprite == null:
		return
	if _frames <= 1:
		return
	_timer += delta
	var step := 1.0 / maxf(1.0, _fps)
	while _timer >= step:
		_timer -= step
		_frame += 1
		if _frame >= _frames:
			if _loop:
				_frame = 0
			else:
				queue_free()
				return
		_sprite.frame = _frame
