extends RefCounted
## =============================================================================
## effets_dragons.gd — Donne à chaque attaque de dragon son effet
## =============================================================================
##     var zone := EffetsDragons.annoncer(self, "souffle", "cethiel", tour, global_position, 3.0)
## Rend null si le système « effets_dragons » est coupé : l'attaque garde alors ses dessins
## d'avant. Réglages : bdd/data/effets_dragons.json.

const SYSTEME := "effets_dragons"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/effets_dragons.json"
## Les couleurs du bord, les mêmes chez tous les ennemis : « gestes ».
const CHEMIN_COMMUN := "res://scripts/bdd/data/effets_zone.json"
## Chargées seulement si le système est actif : les autres cartes n'en portent pas le poids.
const ZONES := {
	"souffle": "res://scripts/effets_dragons/souffle.gd",
	"coup_de_pied": "res://scripts/effets_dragons/coup_de_pied.gd",
	"charge": "res://scripts/effets_dragons/charge.gd",
	"pique": "res://scripts/effets_dragons/pique.gd",
	"meteore": "res://scripts/effets_dragons/meteore.gd",
	"griffes": "res://scripts/effets_dragons/griffes_zone.gd",
}

static var _reglages := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
		_reglages["bords"] = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_COMMUN))["gestes"]
	return _reglages


## Au chargement de la carte, par chaque dragon : tout se compile avant le premier coup.
static func prechauffer(dragon: Node3D) -> void:
	if actif() and dragon.get_tree().get_nodes_in_group("prechauffage_dragons").is_empty():
		dragon.add_child((load("res://scripts/effets_dragons/prechauffage_dragons.gd") as GDScript).new())


static func annoncer(dragon: Node3D, attaque: String, matiere: String, tour: PackedVector3Array,
		depuis: Vector3, annonce_s: float, en_plus := {}) -> Node3D:
	if not actif():
		return null
	var fiche: Dictionary = reglages()["attaques"][attaque].duplicate(true)
	fiche["bord"] = reglages()["bords"][fiche["geste"]]
	var zone: Node3D = (load(ZONES[fiche["scene"]]) as GDScript).new()
	zone.name = "Zone_" + attaque
	zone.fiche = fiche
	zone.matiere = matiere_de(matiere)
	zone.dragon = dragon
	var siens: Variant = dragon.get("reglages")
	if siens is Dictionary and siens.has("niveau_eau"):
		zone.eau = siens["niveau_eau"]
	for nom: String in en_plus:  # ce que cette attaque sait de plus : où est la gueule, sa vitesse…
		if nom == "depart_m":
			fiche["sol"][nom] = en_plus[nom]
		else:
			zone.set(nom, en_plus[nom])
	dragon.add_child(zone)
	zone.annoncer(tour, depuis, annonce_s)
	return zone


## La matière d'un dragon : ses couleurs, sa roche.
static func matiere_de(nom: String) -> Dictionary:
	return reglages()["matieres"][nom]


## Une boule de feu, à ajouter à ce qui vole ; [param sens] nul : la gueule qui rougeoie.
static func boule(matiere: String, rayon: float, sens: Vector3) -> Node3D:
	var feu: Node3D = (load("res://scripts/effets_dragons/boule.gd") as GDScript).new()
	feu.bruler(matiere_de(matiere), rayon, sens)
	return feu


## L'éclat d'une boule qui touche, en un point du monde.
static func eclater(parent: Node, matiere: String, ou: Vector3, rayon: float) -> void:
	var feu: Node3D = (load("res://scripts/effets_dragons/boule.gd") as GDScript).new()
	feu.top_level = true
	parent.add_child(feu)
	feu.global_position = ou
	feu.eclater(matiere_de(matiere), rayon)


## Un rocher en feu qui monte de la gueule de Cethiel.
static func rocher(parent: Node, ou: Vector3) -> Node3D:
	var pierre: Node3D = (load(ZONES["meteore"]) as GDScript).rocher(parent, 0.42)
	pierre.global_position = ou
	return pierre


## Le feu craché en vol, de la gueule au sol. Rend le jet, à couper s'il s'arrête.
static func jet(parent: Node3D, gueules: PackedVector3Array, sols: PackedVector3Array, duree: float) -> Node3D:
	var feu: Node3D = (load("res://scripts/effets_dragons/jet.gd") as GDScript).new()
	parent.add_child(feu)
	feu.cracher(matiere_de("vorndrak"), int(reglages()["attaques"]["mur"]["jet"]), reglages()["attaques"]["mur"]["rayon"], gueules, sols, duree)
	return feu


## Le couloir d'une charge en vol, de [param depart] dans le sens [param sens] : voir couloir.gd.
static func couloir(parent: Node, depart: Vector3, sens: Vector3, longueur: float, rayon: float, vitesse: float) -> Node3D:
	if not actif():
		return null
	var zone: Node3D = (load("res://scripts/effets_dragons/couloir.gd") as GDScript).new()
	parent.add_child(zone)
	zone.preparer(depart, sens, longueur, rayon, vitesse, reglages()["attaques"]["charge_en_vol"], matiere_de("vorndrak"), reglages()["bords"]["esquiver"])
	return zone


## Le coup de griffe sans annonce, au moment où il touche : [param main] vaut 1 ou -1. Avec une
## annonce, annoncer("griffes") fait tout.
static func griffer(dragon: Node3D, but: Vector3, main: float) -> void:
	if not actif():
		return
	var coup: Node3D = (load("res://scripts/effets_dragons/griffes.gd") as GDScript).new()
	coup.fiche = reglages()["attaques"]["griffes"]
	coup.matiere = reglages()["matieres"]["cethiel"]
	dragon.add_child(coup)
	coup.frapper(dragon.global_position, but, main)


## Une plaie qui brûle sur un corps, [param duree] secondes. [param ou] : dans le repère du
## corps ; [param matiere] : celle du feu, donc du dragon qui a blessé.
static func plaie(corps: Node3D, matiere: String, ou: Vector3, duree: float, rayon := 1.2) -> Node3D:
	if not actif():
		return null
	var feu: Node3D = (load("res://scripts/effets_dragons/plaie.gd") as GDScript).new()
	corps.add_child(feu)
	feu.bruler(corps, matiere_de(matiere), ou, rayon, duree)
	return feu


## La roche d'un dragon s'ouvre [param duree] secondes, braise à nu. Déjà ouverte : prolongée.
static func ouvrir_la_roche(corps: Node3D, matiere: String, duree: float) -> Node:
	if not actif():
		return null
	var deja := corps.get_node_or_null("RocheOuverte")
	if deja != null and not deja.is_queued_for_deletion():
		deja.prolonger(duree)
		return deja
	var roche: Node = (load("res://scripts/effets_dragons/roche_ouverte.gd") as GDScript).new()
	roche.name = "RocheOuverte"
	corps.add_child(roche)
	roche.ouvrir(corps, matiere_de(matiere), duree)
	return roche


## Les fissures de braise dans le dos de [param corps], une par moment passé : voir dos_fendu.gd. Rend
## null si ce corps n'a pas les os qu'il faut.
static func dos_fendu(corps: Node3D, devant: Vector3) -> Node:
	if not actif():
		return null
	var dos: Node = (load("res://scripts/effets_dragons/dos_fendu.gd") as GDScript).new()
	corps.add_child(dos)
	if dos.preparer(corps, devant, reglages()["fissures"], matiere_de("cethiel")):
		return dos
	dos.queue_free()
	return null


## Le tour d'un secteur compté depuis le dragon, arrêté par les murs comme celui qui tue.
static func tour_du_souffle(dragon: Node3D, devant: Vector3, portee: float, demi_angle: float) -> PackedVector3Array:
	var exclus: Array[RID] = []
	for joueur in dragon.get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	var haut := dragon.global_position + Vector3.UP * 2.0
	var monde := dragon.get_world_3d().direct_space_state
	var tour := PackedVector3Array([dragon.global_position])
	for i in 31:
		var sens := devant.rotated(Vector3.UP, deg_to_rad(lerpf(-demi_angle, demi_angle, i / 30.0)))
		var mur := monde.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + sens * portee, 1, exclus))
		var loin := portee
		if not mur.is_empty():
			loin = Vector2(mur.position.x - haut.x, mur.position.z - haut.z).length()
		tour.append(dragon.global_position + sens * loin)
	return tour


## Un rond, en points du monde.
static func tour_rond(centre: Vector3, rayon: float) -> PackedVector3Array:
	var tour := PackedVector3Array()
	for i in 48:
		tour.append(centre + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 48.0) * rayon)
	return tour
