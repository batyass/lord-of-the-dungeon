extends Resource
class_name UnitData

## Effets de statut disponibles pour les attaques.
enum Status { NONE, BURN, SLOW, PETRIFY }

@export var id: StringName = &"skeleton"
@export var display_name: String = "Squelette Guerrier"
@export var gold_cost: int = 50
@export var gold_bounty: int = 25
@export var spawn_cooldown: float = 3.0

@export_group("Combat Stats")
@export var max_health: int = 80
@export var armor: int = 2
@export var move_speed: float = 80.0
@export var attack_damage: int = 20
@export var attack_range: float = 40.0
@export var attack_cooldown: float = 1.0
@export var is_ranged: bool = false
@export var projectile_speed: float = 300.0

@export_group("Status & Support")
## Effet applique a la cible a chaque attaque.
@export var status_effect: Status = Status.NONE
## Duree de l'effet en secondes (0 = aucun effet).
@export var status_duration: float = 0.0
## BURN : degats par seconde ignores par l'armure. SLOW : fraction de vitesse retiree (0-1).
@export var status_power: float = 0.0
## Unite de soutien : soigne ses allies au lieu d'attaquer.
@export var is_support: bool = false
@export var heal_amount: int = 0
@export var heal_radius: float = 130.0
@export var heal_interval: float = 2.0

@export_group("Sprites & Animations")
@export var texture_walk: Texture2D
@export var walk_frames: int = 4
@export var texture_attack: Texture2D
@export var attack_frames: int = 8
@export var texture_death: Texture2D
@export var death_frames: int = 4
@export var sprite_scale: Vector2 = Vector2(1.2, 1.2)
## Decalage horizontal du sprite par rapport a l'origine de l'unite, pour
## recentrer les planches dont le personnage n'est pas centre dans sa cellule.
@export var sprite_offset_x: float = 0.0
@export var sprite_offset_y: float = -30.0
## Teinte du projectile des unites a distance (blanc = couleur d'equipe).
@export var projectile_color: Color = Color.WHITE
@export var unit_color: Color = Color.WHITE
@export var size_radius: float = 18.0
