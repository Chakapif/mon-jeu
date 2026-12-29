extends Node3D
## =============================================================================
## chateau_cassable.gd — Les murs et les portes du château se cassent, se réparent
## =============================================================================
## Système « chateau_cassable » (data/systemes.json), éteint par défaut ; réglages dans
## data/chateau_cassable.json. Il pose :
##   - un mur cassable sur chaque pan nommé (mur_cassable.gd) ;
##   - les portes : la grande dans l'arche de l'entrée, et une à gauche et à droite, dans
##     une arche percée dans le mur (porte_du_chateau.gd, arche_chateau.gd) ;
##   - une place à réparer sur chaque moitié de pan, sur sa tour et sur chaque porte
##     (a_reparer.gd) ;
##   - un mur de la grande tour qui s'ouvre (mur_de_tour.gd), quand on peut y entrer ;
##   - la cloche de la cour, qui sonne quand un mur ou une porte tombe (cloche.gd).
## Les dégâts sont dans la partie (Sauvegarde.chateau) : ils restent en quittant le jeu,
## et la mort qui fait tout perdre refait le château.
##
## Aucune place n'est écrite ici : un autre château ne change que les données.
##
## /mur et /mur reparer (murs_cassables.gd) valent aussi pour ces murs ; /porte frappe la
## porte la plus proche, /porte reparer les relève toutes.

const MurCassable := preload("res://scripts/mur_cassable.gd")
const MurDeTour := preload("res://scripts/mur_de_tour.gd")
const PorteDuChateau := preload("res://scripts/porte_du_chateau.gd")
const AReparer := preload("res://scripts/a_reparer.gd")
const Cloche := preload("res://scripts/cloche.gd")
const Siege := preload("res://scripts/siege.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const SYSTEME := "chateau_cassable"
const DONNEES := "res://scripts/bdd/data/chateau_cassable.json"
const SCENE_PORTE := preload("res://scenes/porte_du_chateau.tscn")
const PORTE := "porte"  # métadonnée d'un pan : les cotes de sa porte, propres à ce modèle
const MARGE := 0.2  # m : la zone de clic dépasse la pierre

var reglages: Dictionary
var murs := {}  # nom du pan -> son mur cassable
var portes := {}  # nom dans les données -> sa porte
var tour: Node3D  # null : la grande tour ne s'ouvre pas, ou pas encore
var cloche: Cloche
var siege: Siege  # null : le système « siege » est éteint


func _ready() -> void:
	name = "ChateauCassable"
	add_to_group(SYSTEME)
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	var chateau := get_parent().get_node("Chateau")
	for nom: String in reglages["pans"]:
		var pan := chateau.get_node_or_null(nom) as StaticBody3D
		var mur := MurCassable.de(pan)  # murs_cassables.gd l'a peut-être déjà fait
		if mur == null and pan != null:
			mur = MurCassable.rendre_cassable(pan, Catalogue.reglages_murs())
		if mur == null:
			push_warning("chateau_cassable.json : aucun pan droit « %s »" % nom)
		else:
			murs[nom] = mur
	for nom: String in reglages["portes"]:
		_poser_une_porte(nom, reglages["portes"][nom], chateau)
	for mur: Node in murs.values():
		_rendre_reparable(mur)
	cloche = Cloche.new()
	cloche.reglages = reglages["cloche"]
	add_child(cloche)
	_relire()
	# Après la relecture : ce qui est déjà tombé ne sonne pas.
	for piece: Node in murs.values() + portes.values():
		piece.perce.connect(cloche.sonner)
		piece.change.connect(enregistrer)
	if Catalogue.systeme_actif("siege"):
		siege = Siege.new(self)
		add_child(siege)
	_ouvrir_la_tour(chateau)
	Commandes.ajouter("tour", "frappe le mur de la grande tour (reparer : le refait)", _commande_de_la_tour)
	Commandes.ajouter("porte", "frappe la porte du château la plus proche (reparer : les relève toutes)", commande)


# Une place par moitié, et une pour la tour : on répare ce devant quoi on est.
func _rendre_reparable(mur: Node) -> void:
	var taille: Vector3 = mur.taille_courtine()
	for cote: int in [-1, 1]:
		if not mur.casse_ici(mur.milieu(cote)):
			continue
		AReparer.poser(mur, mur.to_local(mur.milieu(cote)) + Vector3.UP * taille.y / 2.0,
			Vector3(float(mur.reglages["largeur_m"]), taille.y, taille.z + MARGE), {
				"nom": "le mur",
				"objet": reglages["mur"]["objet"],
				"son": "coup_de_pioche",
				"combien": func() -> int: return mur.coups_a_refaire(cote) * int(reglages["mur"]["par_coup"]),
				"reparer": mur.reparer.bind(cote),
			})
	var tour: Vector3 = mur.taille_de_la_tour()
	AReparer.poser(mur, Vector3.UP * taille.y / 2.0, Vector3(tour.x, taille.y, tour.z + MARGE), {
		"nom": "la tour du mur",
		"objet": reglages["mur"]["objet"],
		"son": "coup_de_pioche",
		"combien": func() -> int: return mur.coups_a_refaire(MurCassable.MILIEU) * int(reglages["mur"]["par_coup"]),
		"reparer": mur.reparer.bind(MurCassable.MILIEU),
	})


# Au milieu de l'arche, la rue vers +Z : les battants s'ouvrent dans la cour.
func _poser_une_porte(nom: String, fiche: Dictionary, chateau: Node) -> void:
	var pan := chateau.get_node_or_null(fiche["pan"]) as Node3D
	if pan == null or fiche.has("arche_m") and not murs.has(fiche["pan"]):
		push_warning("chateau_cassable.json : pas de mur « %s » pour %s" % [fiche["pan"], fiche["nom"]])
		return
	fiche = fiche.merged(pan.get_meta(PORTE, {}), true)
	var le_long := float(fiche.get("arche_m", 0.0))
	var porte: PorteDuChateau = SCENE_PORTE.instantiate()
	porte.name = nom
	porte.reglages = fiche
	if fiche.has("arche_m"):
		murs[fiche["pan"]].ouvrir_une_arche(le_long,
			Vector2(fiche["ouverture_m"][0], fiche["ouverture_m"][1]), fiche.get("arche_faite", false))
		porte.mur_autour = murs[fiche["pan"]]
	else:
		porte.demi_pan = _demi_largeur(pan)
	var repere := pan.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(le_long, 0.0, 0.0))
	var dehors := repere.origin - Vector3(reglages["centre"][0], 0.0, reglages["centre"][1])
	if repere.basis.z.dot(dehors) < 0.0:
		repere.basis = repere.basis.rotated(Vector3.UP, PI)
	add_child(porte)
	porte.global_transform = repere
	porte.mur_a_ouvrir = porte.mur_autour if porte.mur_autour != null else _le_mur_le_plus_proche(repere.origin)
	porte.ouvrir_les_chemins()
	portes[nom] = porte
	AReparer.poser(porte, Vector3(0.0, porte.ouverture.y / 2.0, -float(fiche["recul_m"])),
		Vector3(porte.ouverture.x, porte.ouverture.y, 1.0), {
			"nom": fiche["nom"],
			"objet": fiche["objet"],
			"son": "coupe_bois",
			"combien": func() -> int: return int(fiche["reparer"]) if porte.est_perce() else 0,
			"reparer": porte.reparer,
		})


# Son intérieur se pose en même temps que nous et se creuse à l'image suivante : on l'attend.
func _ouvrir_la_tour(chateau: Node) -> void:
	var fiche: Dictionary = reglages.get("tour", {})
	var batiment := chateau.get_node_or_null(fiche.get("batiment", "-"))
	if batiment == null:
		return
	var interieur: Node3D = null
	for i in 120:
		for enfant: Node in batiment.get_children():
			if enfant.is_in_group("batiments_ouverts"):
				interieur = enfant
		if interieur != null and interieur.ouvert:
			break
		await get_tree().process_frame
	if interieur == null or not interieur.ouvert:
		return  # sans le système « donjon_ouvert », elle est pleine
	tour = MurDeTour.ouvrir_a(interieur, fiche)
	var taille: Vector3 = tour.taille_courtine()
	AReparer.poser(tour, Vector3.UP * taille.y / 2.0, Vector3(float(tour.reglages["largeur_m"]), taille.y, taille.z + MARGE), {
		"nom": fiche["nom"],
		"objet": reglages["mur"]["objet"],
		"son": "coup_de_pioche",
		"combien": func() -> int: return tour.etat()[1] * int(reglages["mur"]["par_coup"]),
		"reparer": tour.reparer,
	})
	tour.remettre([0, int(get_node("/root/Sauvegarde").chateau.get("tour", 0))])
	tour.perce.connect(cloche.sonner)
	tour.change.connect(enregistrer)


func _le_mur_le_plus_proche(point: Vector3) -> Node3D:
	var choisi: Node3D = null
	for mur: Node3D in murs.values():
		if choisi == null or mur.pan.global_position.distance_to(point) < choisi.pan.global_position.distance_to(point):
			choisi = mur
	return choisi


# Du milieu d'un pan à son bout, d'après ce qui y arrête un corps.
func _demi_largeur(pan: Node3D) -> float:
	var demi := 0.0
	for forme: CollisionShape3D in pan.find_children("*", "CollisionShape3D", true, false):
		var boite := pan.global_transform.affine_inverse() * forme.global_transform * forme.shape.get_debug_mesh().get_aabb()
		demi = maxf(demi, maxf(-boite.position.x, boite.end.x))
	return demi


# --- La sauvegarde -------------------------------------------------------------------

func _relire() -> void:
	var lu: Dictionary = get_node("/root/Sauvegarde").chateau
	if lu.is_empty():
		return
	for nom: String in lu.get("murs", {}):
		if murs.has(nom):
			murs[nom].remettre(lu["murs"][nom])
	for nom: String in lu.get("portes", {}):
		if portes.has(nom):
			portes[nom].remettre(lu["portes"][nom])


func enregistrer() -> void:
	var abimes := {}
	for nom: String in murs:
		var coups: Array = murs[nom].etat()
		if coups != [0, 0]:
			abimes[nom] = coups
	var sauvegarde := get_node("/root/Sauvegarde")
	sauvegarde.chateau["murs"] = abimes
	if tour != null:
		sauvegarde.chateau["tour"] = tour.etat()[1]
	sauvegarde.chateau["portes"] = {}
	for nom: String in portes:
		sauvegarde.chateau["portes"][nom] = portes[nom].etat()
	sauvegarde.demander_sauvegarde()


# --- Au terminal ------------------------------------------------------------------------

## Réponse à /tour.
func _commande_de_la_tour(arguments: PackedStringArray) -> String:
	if tour == null:
		return "La grande tour ne s'ouvre pas ici."
	if not arguments.is_empty():
		tour.reparer()
		return "Grande tour réparée."
	if tour.est_perce():
		return "La grande tour est déjà ouverte."
	return "La grande tour est ouverte." if tour.encaisser(1, tour.milieu(1), -tour.pan.global_basis.z) else "Le mur de la grande tour est fissuré."


## Réponse à /porte.
func commande(arguments: PackedStringArray) -> String:
	if not arguments.is_empty():
		if arguments[0].to_lower() != "reparer":
			return "Usage : /porte, /porte reparer"
		for porte: PorteDuChateau in portes.values():
			porte.reparer()
		return "Portes réparées."
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	var proches := portes.values()
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(joueur.global_position) \
			< b.global_position.distance_squared_to(joueur.global_position))
	var porte: PorteDuChateau = proches[0]
	var nom: String = porte.reglages["nom"]
	if porte.ouverte:
		return "Ferme d'abord %s." % nom
	if porte.est_perce():
		return "Déjà enfoncée : %s." % nom
	return "Enfoncée : %s." % nom if porte.encaisser(1, porte.global_position, Vector3.ZERO) else "Abîmée : %s." % nom
