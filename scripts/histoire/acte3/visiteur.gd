extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## visiteur.gd — Quête 12 : Morvan dans la cour vide, puis ses portails
## =============================================================================
## Étape « visiteur » de 12_le_visiteur.json. Un vieil homme paraît devant le héros. Il
## parle quand on s'approche, puis attend. Pas de menu : rester sans rien faire, ou lui
## tourner le dos, c'est refuser ; la mémoire retient comment (« choix:visiteur » : « reste »
## ou « dos »). Il lève les bras, trois portails de pierre s'ouvrent derrière lui, il s'efface.
## Les portails restent tant que la partie est ouverte : chacun mène au monde de son vaincu
## (data/mondes.json), s'il existe déjà ; sinon il reste sombre. On n'est jamais obligé d'y
## entrer. Réglages : « visiteur », data/essai/histoire/acte3/scenes.json.
## Au journal : paraît, parle, refus, portails, entrée dans un portail, portail sombre.

const Sorcier := preload("res://scripts/sorcier.gd")
const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")

enum Temps { PARAIT, PARLE, ATTEND, GESTE, PORTAILS, PARTI }

var morvan: Node3D
var portails: Array = []  # [{"fiche", "noeud", "ouvert"}]
var temps := Temps.PARAIT
var refus := ""
var _depuis := 0.0
var _dedans := {}  # id -> le héros y était à l'image d'avant
var _cache := false
var _dos := Vector3.FORWARD   # de Morvan, à l'opposé du héros : les portails s'ouvrent de ce côté
var _centre := Vector3.ZERO    # là où était Morvan
var _guet := 0.0


func _init() -> void:
	nom_scene = "visiteur"


func _debuter() -> void:
	noter("scène visiteur : il attend que le héros soit dans la cour de la carte d'essai")


# Il ne paraît que sur la carte d'essai, le héros dans la cour.
func _paraitre() -> bool:
	var corps := heros()
	if corps == null or carte() not in ["", "essai"]:
		return false
	var cour: Array = reglages.get("cour", [66.5, -8.0])
	var loin := Vector2(corps.global_position.x - float(cour[0]), corps.global_position.z - float(cour[1])).length()
	if loin > float(reglages.get("cour_m", 30.0)):
		return false
	var place := devant(float(reglages.get("devant_m", 9.0)))
	morvan = Sorcier.creer("lac")
	morvan.name = "Morvan"
	add_child(morvan)
	morvan.global_position = place
	var voulu := float(reglages.get("taille_m", 2.1))
	var taille := float(morvan.get("taille")) if morvan.get("taille") != null else voulu
	morvan.scale = Vector3.ONE * (voulu / maxf(taille, 0.1))
	_tourner_vers(corps.global_position)
	noter("Morvan paraît dans la cour, %s, à %.0f m du héros" % [place.snappedf(0.1), corps.global_position.distance_to(place)])
	_depuis = 0.0
	return true


func _tourner_vers(point: Vector3) -> void:
	var vers := point - morvan.global_position
	vers.y = 0.0
	if vers.length() > 0.1:
		morvan.rotation.y = atan2(vers.x, vers.z)


func _distance() -> float:
	var corps := heros()
	if corps == null or morvan == null:
		return 0.0
	return Vector2(corps.global_position.x - morvan.global_position.x, corps.global_position.z - morvan.global_position.z).length()


func _vivre(delta: float) -> void:
	_depuis += delta
	_cacher_hors_de_la_carte()
	if morvan == null and not _paraitre():
		return
	match temps:
		Temps.PARAIT:
			if heros() != null:
				_tourner_vers(heros().global_position)
			if _distance() <= float(reglages.get("parle_m", 7.0)) or _depuis >= float(reglages.get("parle_au_plus_tard_s", 12.0)):
				dire(reglages.get("phrases", []), float(reglages.get("entre_phrases_s", 4.5)))
				noter("Morvan parle, héros à %.0f m" % _distance())
				_passer(Temps.PARLE)
		Temps.PARLE:
			if heros() != null:
				_tourner_vers(heros().global_position)
			if not encore_a_dire():
				_passer(Temps.ATTEND)
		Temps.ATTEND:
			if _distance() >= float(reglages.get("dos_m", 26.0)):
				_refuser("dos")
			elif _depuis >= float(reglages.get("attend_s", 25.0)):
				_refuser("reste")
		Temps.GESTE:
			if _depuis >= float(reglages.get("geste_s", 3.0)):
				_ouvrir_les_portails()
				_passer(Temps.PORTAILS)
		Temps.PORTAILS:
			if _depuis >= float(reglages.get("apres_portails_s", 4.0)) and not encore_a_dire():
				_s_effacer()
				_passer(Temps.PARTI)
		Temps.PARTI:
			if not est_finie() and not encore_a_dire():
				noter("passage : portails")
				finir()
	_guetter_les_suivants(delta)
	_surveiller_les_portails()


func _passer(suivant: Temps) -> void:
	temps = suivant
	_depuis = 0.0


func _refuser(comment: String) -> void:
	refus = comment
	var memoire = deroulement.memoire() if deroulement != null else null
	if memoire != null:
		memoire.noter("choix:visiteur", comment)
	noter("choix visiteur : %s (héros à %.0f m de Morvan)" % [comment, _distance()])
	dire(reglages.get(comment, []), float(reglages.get("entre_phrases_s", 4.5)))
	if morvan.has_method("tenir_le_geste"):
		morvan.tenir_le_geste()
	_passer(Temps.GESTE)


func _ouvrir_les_portails() -> void:
	var corps := heros()
	var dos := morvan.global_position - (corps.global_position if corps != null else morvan.global_position + Vector3.BACK)
	dos.y = 0.0
	_dos = dos.normalized() if dos.length() > 0.1 else Vector3.FORWARD
	_centre = morvan.global_position
	_ouvrir_ceux_qui_peuvent()
	dire(reglages.get("portails_ouverts", []), float(reglages.get("entre_phrases_s", 4.5)))


# Ceux dont la condition « si » (mémoire du monde) est vraie, et pas encore ouverts. Renvoie combien.
func _ouvrir_ceux_qui_peuvent() -> int:
	var mondes := PassageMonde.mondes()
	var memoire = deroulement.memoire() if deroulement != null else null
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


# Plus tard dans l'histoire (le ciel ouvert), d'autres portes s'ouvrent dans la cour.
func _guetter_les_suivants(delta: float) -> void:
	_guet -= delta
	if _guet > 0.0 or temps != Temps.PARTI:
		return
	_guet = 1.0
	if _ouvrir_ceux_qui_peuvent() > 0:
		dire(reglages.get("portails_suivants", []), float(reglages.get("entre_phrases_s", 4.5)))


func _s_effacer() -> void:
	noter("Morvan s'efface entre ses portails")
	var fondu := create_tween()
	fondu.tween_property(morvan, "scale", morvan.scale * 0.05, float(reglages.get("disparait_s", 2.5)))
	fondu.tween_callback(morvan.hide)
	dire(reglages.get("parti", []), float(reglages.get("entre_phrases_s", 4.5)))


## Le nœud vit sous /root/Histoire : sur une autre carte, rien de lui ne se voit.
func _cacher_hors_de_la_carte() -> void:
	var ailleurs := carte() != "" and carte() != "essai"
	if ailleurs == _cache:
		return
	_cache = ailleurs
	visible = not ailleurs
	noter("portails de Morvan %s (carte %s)" % ["cachés" if ailleurs else "de nouveau là", carte()])


func _surveiller_les_portails() -> void:
	if _cache:
		return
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
