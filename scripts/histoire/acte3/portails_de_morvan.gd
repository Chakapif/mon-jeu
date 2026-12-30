extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## portails_de_morvan.gd — Les portes que Morvan laisse ouvertes dans la cour
## =============================================================================
## Posé par visiteur.gd (quête 12) sous /root/Histoire, à côté de lui ; il reste quand la
## scène est finie, tant que la partie est ouverte. Un seul à la fois : un nouveau remplace
## l'ancien. Chaque porte mène au monde de son vaincu (data/mondes.json) s'il existe déjà ;
## sinon elle reste sombre et ne mène nulle part. Une porte avec « si » (mémoire du monde)
## ne s'ouvre que quand c'est vrai (le ciel ouvert, quête 14). Personne n'oblige à entrer.
## Réglages : « visiteur », data/essai/histoire/acte3/scenes.json.
## Au journal : chaque porte ouverte ou sombre, chaque entrée, chaque refus de voyage.

const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const NOM := "PortailsDeMorvan"

var portails: Array = []  # [{"fiche", "noeud", "ouvert"}]
var _dos := Vector3.FORWARD   # depuis Morvan, à l'opposé du héros
var _centre := Vector3.ZERO    # là où était Morvan
var _dedans := {}  # id -> le héros y était à l'image d'avant
var _guet := 0.0


func _init() -> void:
	nom_scene = "visiteur"


## Pose les portes autour de [param centre], du côté [param dos] ; remplace d'anciennes portes.
static func poser(parent: Node, le_deroulement, centre: Vector3, dos: Vector3) -> Node3D:
	var ancien := parent.get_node_or_null(NOM)
	if ancien != null:
		ancien.name = NOM + "_ancien"
		ancien.queue_free()
	var portes: Node3D = (load("res://scripts/histoire/acte3/portails_de_morvan.gd") as GDScript).new()
	portes.deroulement = le_deroulement
	portes.reglages = lire("visiteur")
	parent.add_child(portes)
	portes.name = NOM
	portes._centre = centre
	portes._dos = dos
	portes.noter("portails de Morvan posés autour de %s%s" % [centre.snappedf(0.1), ", les anciens retirés" if ancien != null else ""])
	portes.ouvrir_ceux_qui_peuvent()
	return portes


## Ouvre ceux dont la condition est vraie et qui ne le sont pas encore. Renvoie combien.
func ouvrir_ceux_qui_peuvent() -> int:
	var mondes := PassageMonde.mondes()
	var memoire = deroulement.memoire() if deroulement != null and is_instance_valid(deroulement.joueur) else null
	var ouverts := 0
	for fiche: Dictionary in reglages.get("portails", []):
		if portails.any(func(p: Dictionary) -> bool: return p["fiche"]["id"] == fiche["id"]):
			continue
		if not fiche.get("si", {}).is_empty() and (memoire == null or not memoire.verifie(fiche["si"])):
			continue
		var direction := _dos.rotated(Vector3.UP, deg_to_rad(float(fiche.get("angle_deg", 0.0))))
		var place := au_sol(_centre + direction * float(fiche.get("distance_m", 9.0)))
		var porte := PortailCrocs.nouveau("vide")
		porte.name = "Portail_" + str(fiche["id"])
		porte.set("largeur", float(reglages["portail_m"][0]))
		porte.set("hauteur", float(reglages["portail_m"][1]))
		add_child(porte)
		porte.global_position = place
		var face := _centre - place
		porte.rotation.y = atan2(face.x, face.z)
		porte.ouvrir()
		var monde: Dictionary = mondes.get(str(fiche.get("monde", "")), {})
		var ouvert := not monde.is_empty() and ResourceLoader.exists(str(monde.get("scene", "")))
		if not ouvert and porte.get("vigueur") != null:
			porte.set("vigueur", float(reglages.get("sombre", 0.3)))
		portails.append({"fiche": fiche, "noeud": porte, "ouvert": ouvert})
		ouverts += 1
		noter("portail de Morvan : %s (%s), %s, %s" % [fiche["id"], fiche.get("nom", ""), place.snappedf(0.1),
			"ouvert vers « %s »" % fiche["monde"] if ouvert else "sombre, monde « %s » pas encore là" % fiche.get("monde", "")])
	return ouverts


func _vivre(delta: float) -> void:
	if not visible:
		return  # une autre carte
	_guet -= delta
	if _guet <= 0.0:
		_guet = 1.0
		if ouvrir_ceux_qui_peuvent() > 0:
			dire(reglages.get("portails_suivants", []), float(reglages.get("entre_phrases_s", 4.5)))
	_surveiller()


func _surveiller() -> void:
	var corps := heros()
	if corps == null:
		return
	var passage := PassageMonde.de(corps)
	if passage != null and passage.ailleurs():
		return  # en voyage : au retour, il est encore dans le portail, ça ne compte pas
	for portail: Dictionary in portails:
		var porte: Node3D = portail["noeud"]
		var ici := porte.to_local(corps.global_position)
		var largeur := float(reglages["portail_m"][0])
		var dedans := absf(ici.x) < largeur * 0.4 and absf(ici.z) < 0.8 and ici.y > -1.0 and ici.y < float(reglages["portail_m"][1])
		var id := str(portail["fiche"]["id"])
		var deja: bool = _dedans.get(id, false)
		_dedans[id] = dedans
		if not dedans or deja:
			continue
		if not portail["ouvert"]:
			noter("portail de %s : sombre, rien derrière pour l'instant" % id)
			dire(reglages.get("portail_sombre", []), 0.5)
			continue
		var retour := RetourSur.de(self)
		if retour != null:
			retour.lever("portail de Morvan vers %s" % id)
		var parti: bool = passage != null and corps is CharacterBody3D and passage.partir(corps, str(portail["fiche"]["monde"]))
		noter("entrée dans le portail de %s : %s" % [id, "vers « %s »" % portail["fiche"]["monde"] if parti else "refusée"])
