extends Node2D
## One small meteor of the barrage: falls in from the upper right so the
## sprite's baked flame trail streams behind it, then bursts into a small
## explosion at the landing point.

@onready var sprite: Sprite2D = $Sprite2D

## World position where the rock lands. Set this before adding the node.
var target_position: Vector2 = Vector2.ZERO
## Where the meteor appears, relative to the landing point.
var start_offset: Vector2 = Vector2(200.0, -480.0)
var fall_duration: float = 0.6
var sprite_scale: float = 1.3
var impact_scale: float = 0.45
## Lane the meteor falls into: the damage is dealt around that lane.
var lane_index: int = 1
## Called with (target_position, lane_index) at the exact moment of impact, so
## the battlefield can apply the blast damage where the rock actually lands.
var impact_callback: Callable = Callable()
## Node that hosts the impact explosion, so it outlives the barrage. Falls back
## to this meteor's parent when unset.
var effect_parent: Node = null


func _ready() -> void:
	sprite.scale = Vector2.ONE * sprite_scale
	global_position = target_position + start_offset
	var tween := create_tween()
	tween.tween_property(self, "global_position", target_position, fall_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_impact)


func _impact() -> void:
	sprite.hide()
	var explosion: Node2D = load("res://effects/explosion_effect.tscn").instantiate()
	var host: Node = effect_parent if is_instance_valid(effect_parent) else get_parent()
	host.add_child(explosion)
	explosion.global_position = target_position + Vector2(0.0, -26.0)
	explosion.scale = Vector2.ONE * impact_scale
	var audio := explosion.get_node_or_null("AudioStreamPlayer2D")
	if audio:
		audio.volume_db = -16.0
	if impact_callback.is_valid():
		impact_callback.call(target_position, lane_index)
	queue_free()
