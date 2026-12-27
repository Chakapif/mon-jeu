extends Node3D
## =============================================================================
## magie.gd — Ce que partagent les trois magies du Sorcier
## =============================================================================
## Une magie a une attaque rouge (à esquiver), une jaune (à parer) et parfois un
## grand sort. Le Sorcier (sorcier_neant.gd) décide quand ; la magie sait comment :
##     annoncer(sorte) → suivre(sorte, part, delta) à chaque image → frapper(sorte)
## Changer un geste, c'est changer ces trois fonctions dans sa magie, ou ses nombres
## dans sorcier.json.

const Dalle := preload("res://scripts/gestes/dalle.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const AU_SOL := 0.08

## Le Sorcier (sorcier_neant.gd).
var sorcier: Node3D
var reglages: Dictionary

var _dessins: Array = []


# --- À écrire dans chaque magie ------------------------------------------------

## Faux : cette attaque n'est pas disponible, le Sorcier en prendra une autre.
func prete(_sorte: String) -> bool:
	return true


func annoncer(_sorte: String) -> void:
	pass


## Pendant l'annonce. [param part] : de 0 à 1.
func suivre(_sorte: String, _part: float, _delta: float) -> void:
	pass


func frapper(_sorte: String) -> void:
	pass


## Le temps qu'il faut sans bascule pour lancer le grand sort.
func duree_du_grand() -> float:
	return 0.0


## Faux si ce n'est pas possible maintenant.
func lancer_le_grand() -> bool:
	return false


## Vrai si le Sorcier ne peut rien faire d'autre pendant ce grand sort.
func l_occupe() -> bool:
	return false


## Arrête tout et retire ce qui est dessiné.
func couper() -> void:
	effacer_les_dessins()


# --- Outils --------------------------------------------------------------------

func cible() -> CharacterBody3D:
	return OutilsJoueur.plus_proche(sorcier.joueurs, sorcier.global_position)


func vivants() -> Array:
	return sorcier.joueurs.filter(OutilsJoueur.vivant)


func pare(joueur: Node3D) -> bool:
	return OutilsJoueur.combat(joueur).bloque_le_coup()


## [param erreur] : [l'esprit concerné, le nom de l'erreur], tel que dans les réglages.
func punir(joueur: Node3D, erreur: Array) -> void:
	if sorcier.punitions.appliquer(joueur, erreur[0], erreur[1]):
		sorcier.noter("joueur puni : %s, %s" % erreur)


func sonner(cle: String, point: Vector3) -> void:
	sorcier.sonner(cle, point)


func couleur(nom: String) -> Color:
	return Color(sorcier.reglages["couleurs"][nom])


## Une zone peinte sur le sol qui existe.
func peindre(zone: Array[Plane], teinte: Color) -> MeshInstance3D:
	var dalle: Dalle = sorcier.terrain.bas
	var image := dessiner(Dalle.nappe(dalle.dans_la_zone(zone), AU_SOL), teinte)
	image.global_transform = dalle.global_transform
	return image


func rond(rayon: float, teinte: Color) -> MeshInstance3D:
	var disque := CylinderMesh.new()
	disque.top_radius = rayon
	disque.bottom_radius = rayon
	disque.height = 0.02
	return dessiner(disque, teinte)


## Une forme sans ombre ni lumière, retirée par effacer_les_dessins().
func dessiner(forme: Mesh, teinte: Color) -> MeshInstance3D:
	var image := MeshInstance3D.new()
	image.mesh = forme
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.material_override = lueur(teinte)
	image.top_level = true
	add_child(image)
	_dessins.append(image)
	return image


static func lueur(teinte: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = teinte
	if teinte.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return matiere


func effacer_les_dessins() -> void:
	for image in _dessins:
		if is_instance_valid(image):
			image.queue_free()
	_dessins.clear()


## Le sol sous ce joueur, même s'il saute.
func sous(joueur: Node3D) -> Vector3:
	return Vector3(joueur.global_position.x, sorcier.terrain.global_position.y + AU_SOL, joueur.global_position.z)
