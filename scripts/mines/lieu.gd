extends Node3D
## =============================================================================
## lieu.gd — Le tombeau, sa porte, la salle des colonnes, les galeries et les torches
## =============================================================================
## La roche et le sol viennent du relief (outils/mines/relief.py), les places de lieux.json.
## Ce qui est bâti dessus : lieu_tombeau.gd, lieu_salle.gd et lieu_galeries.gd. Le vide sous
## le pont rend le héros : lieu_vide.gd.
##
## Pas de plafond solide, jamais : les vagues cherchent le sol par le haut, et tout ce qui
## bloque au-dessus d'une route serait pris pour lui. Le haut se perd dans le noir (la brume
## en hauteur de scenes/mondes/mines.tscn).

const Monde := preload("res://scripts/monde/monde.gd")
const Macon := preload("res://scripts/mines/lieu_macon.gd")
const Tombeau := preload("res://scripts/mines/lieu_tombeau.gd")
const Salle := preload("res://scripts/mines/lieu_salle.gd")
const Galeries := preload("res://scripts/mines/lieu_galeries.gd")
const Vide := preload("res://scripts/mines/lieu_vide.gd")
const FLAMME := preload("res://scenes/effets/flamme_torche.tscn")
const TORCHE := preload("res://assets/kaykit/dungeon/Assets/gltf/torch_mounted.gltf.glb")
const NOM := "mines"
const PORTE := Vector2(4.0, 5.0)  # largeur et hauteur : les mêmes que « ouverture » (herse.json)
const PORTEE_M := 26.0   # d'une torche
const FORCE := 8.0
const S_ETEINT_S := 0.4  # le temps qu'une flamme met à mourir
const RAFALE_UNE_SUR := 5  # une torche soufflée sur tant s'entend : elles sont trop nombreuses

## Celles qui s'éteignent pour le démon, de la plus loin de la porte à la plus proche. Celles
## du tombeau n'y sont pas : elles restent allumées.
var torches: Array[OmniLight3D] = []
## Les pierres et le bois des trois parties : nom -> matière.
var matieres := {}

var _changement: Tween


## La place d'un lieu de lieux.json, au sol.
static func place(id: String) -> Vector3:
	var fiche := Monde.lieu(NOM, id)
	return Vector3(fiche["x"], Monde.hauteur(NOM, fiche["x"], fiche["z"]), fiche["z"])


## Vers où il regarde, en radians. 0 : le sud.
static func cap(id: String) -> float:
	return deg_to_rad(Monde.lieu(NOM, id).get("cap_deg", 0.0))


func _ready() -> void:
	matieres = {
		"mur": Macon.pierre(preload("res://assets/chateau_nord/moellon.webp"), preload("res://assets/chateau_nord/moellon_relief.webp"), 4.0, Color(0.86, 0.85, 0.86)),
		"taille": Macon.pierre(preload("res://assets/matieres/mur.webp"), preload("res://assets/matieres/mur_relief.webp"), 5.0, Color(0.74, 0.74, 0.8)),
		"pale": Macon.pierre(preload("res://assets/matieres/mur.webp"), preload("res://assets/matieres/mur_relief.webp"), 3.0, Color(1.0, 1.03, 1.1)),
		"bois": Macon.pierre(preload("res://assets/chateau_nord/bois.webp"), preload("res://assets/chateau_nord/bois_relief.webp"), 2.0, Color(1.0, 0.9, 0.8)),
	}
	var runes := StandardMaterial3D.new()
	runes.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	runes.albedo_color = Color(0.55, 0.85, 1.0)
	matieres["runes"] = runes
	for partie: GDScript in [Tombeau, Salle, Galeries]:
		var macon := Macon.new(partie.NOM)
		partie.batir(self, macon)
		macon.finir()
		add_child(macon)
	torches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.length() > b.global_position.length())
	add_child(Vide.new())


## Les torches de la salle et des galeries s'éteignent une par une, en [param duree_s] secondes.
func eteindre_les_torches(duree_s: float) -> void:
	_changer_les_torches(false, duree_s)


func rallumer_les_torches(duree_s: float) -> void:
	_changer_les_torches(true, duree_s)


func _changer_les_torches(allumees: bool, duree_s: float) -> void:
	if _changement != null:
		_changement.kill()
	_changement = create_tween().set_parallel()
	for i in torches.size():
		var quand := duree_s * i / torches.size()
		var torche := torches[i]
		if allumees:
			_changement.tween_callback(torche.show).set_delay(quand)
		else:
			_changement.tween_callback(torche.hide).set_delay(quand + S_ETEINT_S)
			if i % RAFALE_UNE_SUR == 0:
				_changement.tween_callback(get_node("/root/Sons").jouer.bind("torche_eteinte", torche.global_position)).set_delay(quand)
		_changement.tween_property(torche, "light_energy", FORCE if allumees else 0.0, S_ETEINT_S).set_delay(quand)


## Une torche au mur : [param ou], là où elle est fixée, [param vers], le côté qu'elle éclaire.
func torche(ou: Vector3, vers: Vector3, s_eteint := true) -> void:
	var bras: Node3D = TORCHE.instantiate()
	bras.position = ou
	bras.rotation.y = atan2(vers.x, vers.z)
	bras.scale = Vector3.ONE * 1.5
	add_child(bras)
	var feu: OmniLight3D = FLAMME.instantiate()
	feu.position = ou + vers * 0.75 + Vector3.UP * 0.9
	add_child(feu)
	_allumer(feu, s_eteint)


## Une vasque ou un brasero (scenes/mines/decor/) posé en [param ou].
func brasero(scene: PackedScene, ou: Vector3, s_eteint := true) -> void:
	var noeud: Node3D = scene.instantiate()
	noeud.position = ou
	add_child(noeud)
	_allumer(noeud.get_node("Feu"), s_eteint)


func _allumer(feu: OmniLight3D, s_eteint: bool) -> void:
	feu.omni_range = PORTEE_M
	feu.light_energy = FORCE
	feu.distance_fade_begin = 95.0
	feu.distance_fade_length = 20.0
	var flamme: CPUParticles3D = feu.get_node("Flamme")
	flamme.scale = Vector3.ONE * 1.8
	flamme.visibility_range_end = 120.0
	if s_eteint:
		torches.append(feu)
