extends Node3D
## Un objet jeté, posé au sol : son modèle couché, ou son icône s'il n'en a pas. Sur la
## carte d'essai, tous ont un modèle, et un reflet de la couleur de leur rareté.
## Créé par objets_au_sol.gd, qui le ramasse comme un corps : mêmes fonctions
## que coffre.gd. Il n'a pas de collision et ne gêne donc personne.

const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const HaloDivin := preload("res://scripts/halo_divin.gd")

const HAUTEUR_JET := 0.8   # de l'arc, au-dessus de la ligne droite
const DUREE_JET := 0.45
const TAILLE_ICONE := 0.6
const HAUTEUR_SIGNE := 0.9

## Ce que la sauvegarde retient : {"cle", "quantite", "position"}.
var fiche: Dictionary
var rayon_corps := 0.0
## Faux juste après le jet : F ne le reprend pas aussitôt.
var pret := false

var _visuel: Node3D
var _halo: HaloDivin  # sous un objet divin seulement


## [param apparence] : nom, icône et couleur, comme dans le sac. [param action] : ce que
## fait F, écrit à portée.
func _init(sa_fiche: Dictionary, apparence: Dictionary, action := "ramasser") -> void:
	fiche = sa_fiche
	add_to_group("objets_jetes")
	var objet := Catalogue.obtenir_objet(fiche["cle"])
	_visuel = Node3D.new()
	add_child(_visuel)
	var pose := ObjetsRealistes.au_sol(objet)
	var chemin := str(pose.get("modele", objet.get("modele", "")))
	if chemin != "":
		var modele := (load(chemin) as PackedScene).instantiate() as Node3D
		if not pose.is_empty():
			var tourne: Array = pose.get("tourne", [0, 0, 0])
			modele.rotation_degrees = Vector3(tourne[0], tourne[1], tourne[2])
		elif ObjetsRealistes.actif() and (str(objet.get("emplacement", "")) != "" or objet["type"] == "outil"):
			ObjetsRealistes.coucher(modele)
		elif str(objet.get("emplacement", "")) != "":
			modele.rotation.x = PI / 2.0  # une arme ou un bouclier se couche
		_visuel.add_child(modele)
		modele.position.y = 0.02 - _bas(modele, Transform3D(modele.basis))
		ObjetsRealistes.refleter(_visuel, Color(Catalogue.obtenir_rarete(objet["rarete"])["couleur"]))
	else:
		var icone := Sprite3D.new()
		icone.texture = load(apparence["icone"])
		icone.pixel_size = TAILLE_ICONE / icone.texture.get_height()
		icone.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icone.modulate = Color(apparence["couleur"])
		icone.position.y = TAILLE_ICONE / 2.0
		_visuel.add_child(icone)
	var nombre: int = fiche["quantite"]
	SigneButin.poser(self, objet["rarete"], "%s\n%s%s" % [
		ToucheFouiller.invite(action),
		apparence["nom"], "  x%d" % nombre if nombre > 1 else ""], HAUTEUR_SIGNE)
	$SigneButin.visible = false
	if Catalogue.rarete_a_part(objet["rarete"]) and Catalogue.reglage("halo_divin") > 0.0:
		_halo = HaloDivin.new()
		_halo.visible = false
		add_child(_halo)


## Il part de [param depart] et retombe à sa place. Seule l'image voyage :
## l'objet est déjà là où il se posera.
func lancer(depart: Vector3, attente: float) -> void:
	var ecart := to_local(depart)
	var suivre := func(t: float) -> void:
		_visuel.position = ecart * (1.0 - t) + Vector3.UP * HAUTEUR_JET * 4.0 * t * (1.0 - t)
		_visuel.rotation.y = TAU * (1.0 - t)
	var jet := create_tween()
	jet.tween_method(suivre, 0.0, 1.0, DUREE_JET)
	jet.tween_interval(maxf(attente - DUREE_JET, 0.0))
	jet.tween_callback(poser)


func poser() -> void:
	pret = true
	$SigneButin.visible = true
	if _halo != null:
		_halo.poser()


## --- Comme un corps (butin_joueur.gd) ---------------------------------------

## En hauteur aussi : d'en bas, on ne ramasse pas ce qui est sur une île.
func distance_bord(point: Vector3) -> float:
	return global_position.distance_to(point)


func signaler_butin(a_portee: bool) -> void:
	SigneButin.montrer_portee(self, a_portee)


# Le point le plus bas des maillages, pour poser le modèle sur le sol.
static func _bas(noeud: Node3D, repere: Transform3D) -> float:
	var bas := INF
	if noeud is MeshInstance3D:
		bas = (repere * (noeud as MeshInstance3D).get_aabb()).position.y
	for enfant in noeud.get_children():
		if enfant is Node3D:
			bas = minf(bas, _bas(enfant, repere * (enfant as Node3D).transform))
	return bas
