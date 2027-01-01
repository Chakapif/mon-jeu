extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## portails_de_morvan.gd — Les portes que Morvan laisse ouvertes dans la cour
## =============================================================================
## Posé par visiteur.gd (quête 12) sur la carte, à côté de lui ; il reste quand la
## scène est finie, tant que la carte est ouverte. Un seul à la fois : un nouveau remplace
## l'ancien. Chaque porte mène au monde de son vaincu (data/mondes.json) s'il existe déjà ;
## sinon elle reste sombre et ne mène nulle part. Personne n'oblige à entrer.
## « allume » : {"depuis", "avant"}, une quête ou « quête/étape ». La porte n'est allumée qu'entre
## les deux, d'après la quête et l'étape en cours, rien d'autre : une quête recommencée remet les
## portes comme à son début. Hors de là elle s'éteint et s'en va. L'histoire finie : toutes.
## « de_morvan » : celles qu'il ouvre lui-même, pendant sa scène.
## « eteint » : elle ne s'ouvre pas du tout, son monde n'est pas dans cette version.
## Réglages : « visiteur », data/essai/histoire/acte3/scenes.json.
## Au journal : chaque porte ouverte ou sombre, chaque entrée, chaque refus de voyage.

const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const NOM := "PortailsDeMorvan"
const SA_SCENE := "12_le_visiteur/visiteur"

var portails: Array = []  # [{"fiche", "noeud", "ouvert"}]
var _dos := Vector3.FORWARD   # depuis Morvan, à l'opposé du héros
var _centre := Vector3.ZERO    # là où était Morvan
var _dedans := {}  # id -> le héros y était à l'image d'avant
var _eteintes := {}  # id -> dit une fois au journal
var _guet := 0.0
var _depuis := Vector3.INF     # où était le héros : chaque porte s'y rejoint à pied et le regarde
var _par_morvan := false       # sa scène les a ouvertes


func _init() -> void:
	nom_scene = "visiteur"


## Pose les portes autour de [param centre], du côté [param dos] ; remplace d'anciennes portes.
## [param depuis] : d'où on y va à pied, si le héros est encore loin. [param par_morvan] : sa scène.
static func poser(parent: Node, le_deroulement, centre: Vector3, dos: Vector3, depuis := Vector3.INF, par_morvan := false) -> Node3D:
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
	portes._par_morvan = par_morvan
	var corps: Node3D = portes.heros()
	portes._depuis = corps.global_position if corps != null and depuis == Vector3.INF else depuis
	if le_deroulement != null:
		le_deroulement.change.connect(portes._regarder)
	portes.noter("portails de Morvan posés autour de %s%s" % [centre.snappedf(0.1), ", les anciens retirés" if ancien != null else ""])
	portes.ouvrir_ceux_qui_peuvent()
	return portes


# L'histoire avance, ou recommence : les portes suivent dans l'image.
func _regarder() -> void:
	_guet = 0.0


## Vrai si [param fiche] est allumée à la quête et à l'étape en cours.
func allumee(fiche: Dictionary) -> bool:
	var ici: Variant = _ou_en_est_l_histoire()
	if ici == null or _par_morvan:
		return fiche.get("de_morvan", false)
	var regle: Dictionary = fiche.get("allume", {})
	return str(ici) == FINIE or (not regle.has("depuis") or ici >= _place_de(str(regle["depuis"]))) \
		and (not regle.has("avant") or ici < _place_de(str(regle["avant"])))


const FINIE := "finie"  # après tous les rangs, qui sont des chiffres

# « 014/02 » : le rang de la quête en cours, puis celui de son étape ; « 014/ » : pas encore commencée.
# null sans histoire. Une partie d'avant peut avoir sauté une quête ajoutée depuis (la 10 bis) : seules
# comptent celle en cours, sinon celle qui suit la dernière finie.
func _ou_en_est_l_histoire() -> Variant:
	if deroulement == null or not is_instance_valid(deroulement.joueur):
		return null
	var cle: String = deroulement.cle_de_l_etape()
	if cle != "":
		return _place_de(cle)
	var suivante := FINIE
	var quetes := Recit.quetes(deroulement.dossier)
	for i in range(quetes.size() - 1, -1, -1):
		if deroulement.situation(quetes[i]) == "finie":
			break
		suivante = str(quetes[i]["rang"]) + "/"
	return suivante


# « 14_vorndrak/livre », ou « 14_vorndrak » : sa première étape.
func _place_de(cle: String) -> String:
	var fiche := Recit.quete(cle.get_slice("/", 0), deroulement.dossier)
	var ids: Array = fiche["etapes"].map(func(e: Dictionary) -> String: return str(e.get("id", "")))
	return "%s/%02d" % [fiche["rang"], maxi(ids.find(cle.get_slice("/", 1)), 0)]


# Éteinte : elle se ferme, ses pierres rentrent, et on n'y passe plus.
func _eteindre_les_autres() -> void:
	for portail: Dictionary in portails.duplicate():
		if allumee(portail["fiche"]):
			continue
		portails.erase(portail)
		var porte: Node3D = portail["noeud"]
		porte.ferme.connect(porte.queue_free)
		porte.fermer()
		noter("portail de %s : éteint (%s)" % [portail["fiche"]["id"], deroulement.cle_de_l_etape()])


## Éteint celles dont ce n'est pas le moment, allume les autres. Renvoie combien s'annoncent
## (« annonce »), sans celles qui ont leurs propres phrases (« dit »).
func ouvrir_ceux_qui_peuvent() -> int:
	var mondes := PassageMonde.mondes()
	var ouverts := 0
	if _par_morvan and deroulement != null and deroulement.cle_de_l_etape() != SA_SCENE:
		_par_morvan = false  # sa scène est passée, ou à refaire : l'étape décide
	_eteindre_les_autres()
	for fiche: Dictionary in reglages.get("portails", []):
		if portails.any(func(p: Dictionary) -> bool: return p["fiche"]["id"] == fiche["id"]):
			continue
		if fiche.get("eteint", false):
			if not _eteintes.has(fiche["id"]):
				_eteintes[fiche["id"]] = true
				noter("portail de %s : éteint, « %s » n'est pas dans cette version" % [fiche["id"], fiche.get("monde", "")])
			continue
		if not allumee(fiche):
			continue
		var direction := _dos.rotated(Vector3.UP, deg_to_rad(float(fiche.get("angle_deg", 0.0))))
		var voulu := _centre + direction * float(fiche.get("distance_m", 9.0))
		if fiche.has("place"):  # un endroit de la cour, d'où que Morvan ait parlé : le repère de l'étape y mène
			voulu = au_sol(Vector3(fiche["place"][0], _centre.y, fiche["place"][1]), _centre.y)
		var place := placer(voulu, str(fiche["id"]))
		var porte := PortailCrocs.nouveau("vide")
		porte.name = "Portail_" + str(fiche["id"])
		porte.set("largeur", float(reglages["portail_m"][0]))
		porte.set("hauteur", float(reglages["portail_m"][1]))
		add_child(porte)
		porte.global_position = place
		var face := (_depuis if _depuis != Vector3.INF else _centre) - place
		porte.rotation.y = atan2(face.x, face.z)
		porte.ouvrir()
		var monde: Dictionary = mondes.get(str(fiche.get("monde", "")), {})
		var ouvert := not monde.is_empty() and ResourceLoader.exists(str(monde.get("scene", "")))
		if not ouvert and porte.get("vigueur") != null:
			porte.set("vigueur", float(reglages.get("sombre", 0.3)))
		portails.append({"fiche": fiche, "noeud": porte, "ouvert": ouvert})
		_dedans[str(fiche["id"])] = true  # ouverte sous ses pieds, elle ne l'emporte pas : il faut y entrer
		if fiche.has("dit"):  # la sienne : ses phrases à elle, pas « portails_suivants »
			dire(fiche["dit"], float(reglages.get("entre_phrases_s", 4.5)))
		elif fiche.get("annonce", false):
			ouverts += 1
		noter("portail de Morvan : %s (%s), %s, %s" % [fiche["id"], fiche.get("nom", ""), place.snappedf(0.1),
			"ouvert vers « %s »" % fiche["monde"] if ouvert else "sombre, monde « %s » pas encore là" % fiche.get("monde", "")])
	return ouverts


## Là où le héros va à pied, le plus près de [param voulu] : jamais un toit ni le haut d'un mur,
## rien qui barre l'entrée, assez loin des autres portes. Sinon, près du héros. Au journal.
func placer(voulu: Vector3, id: String) -> Vector3:
	var largeur := float(reglages["portail_m"][0])
	var hauteur := float(reglages["portail_m"][1])
	var prises: Array = portails.map(func(p: Dictionary) -> Vector3: return (p["noeud"] as Node3D).global_position)
	var ecart := largeur + float(reglages.get("entre_portails_m", 2.0))
	if _depuis == Vector3.INF:
		var sans_heros := au_sol(voulu, voulu.y)
		noter("portail de %s : pas de héros, posé à %s" % [id, sans_heros.snappedf(0.1)])
		return sans_heros
	var par := "carte des chemins" if chemins() != null else "tout droit"
	var trouve: Variant = place_a_pied(voulu, _depuis, largeur, hauteur, prises, ecart)
	if trouve != null:
		noter("portail de %s : sol à pied (%s), %.0f m de la place voulue %s" % [id, par,
			Vector2(trouve.x - voulu.x, trouve.z - voulu.z).length(), voulu.snappedf(0.1)])
		return trouve
	# Près du héros, du côté de la place voulue, puis tout autour de lui.
	var vers := Vector3(voulu.x - _depuis.x, 0.0, voulu.z - _depuis.z)
	vers = vers.normalized() if vers.length() > 0.1 else Vector3.FORWARD
	trouve = place_a_pied(_depuis + vers * (largeur + 2.0), _depuis, largeur, hauteur, prises, ecart)
	if trouve == null:  # la cour est pleine par ici : ailleurs entre les murs, plutôt que l'une dans l'autre
		trouve = place_dans_la_cour(voulu, _depuis, largeur, hauteur, prises, ecart)
	if trouve == null:
		trouve = place_a_pied(_depuis + vers * (largeur + 2.0), _depuis, largeur, hauteur, [], 0.0)
	if trouve != null:
		noter("portail de %s : rien à pied près de %s, posé près du héros (%s), %s" % [id, voulu.snappedf(0.1), par, trouve.snappedf(0.1)])
		return trouve
	var faute := au_sol(_depuis + vers * 3.0)
	noter("portail de %s : aucune place à pied trouvée, posé faute de mieux à côté du héros, %s" % [id, faute.snappedf(0.1)])
	return faute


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
