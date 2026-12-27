extends Node
## =============================================================================
## serres.gd — Les serres du Griffon : elles visent celui qui ne bouge plus
## =============================================================================
## Rester « immobile_m » autour du même point plus de « apres_s », ou s'attarder
## autant au Nid, les attire. Un signe pâle prévient ; bouger l'efface (au Nid, il
## faut en sortir). Coloré, le coup est parti :
##   JAUNE  il suit, il faut parer ;
##   ROUGE  si le bouclier ne peut pas encore être prêt : il suffit de bouger.
## C'est la règle « jamais plus de 2,5 s sans réagir » qui devient une attaque.

## Le coup est parti ([param jaune] : à parer ; sinon, à esquiver).
signal parties(joueur: Node3D, jaune: bool)
## [param parees] : arrêtées par le bouclier.
signal tombees(joueur: Node3D, jaune: bool, touche: bool, parees: bool)

const Coups := preload("res://scripts/boss_final/air/coups.gd")

var arene: Node3D
var griffon: Node3D
var reglages: Dictionary  # tout air.json

var _suivis := {}  # joueur -> {ancre, immobile, nid, jaune, frappe}


## Secondes depuis lesquelles il ne bouge plus (ou reste au Nid).
func attente(joueur: Node3D) -> float:
	return maxf(_suivis[joueur]["immobile"], _suivis[joueur]["nid"]) if _suivis.has(joueur) else 0.0


func tout_oublier() -> void:
	for joueur in _suivis:
		_effacer(_suivis[joueur])
	_suivis.clear()


func _physics_process(delta: float) -> void:
	var fiche: Dictionary = reglages["serres"]
	for joueur: Node3D in arene.joueurs:
		if not is_instance_valid(joueur):
			continue
		if not _suivis.has(joueur):
			_suivis[joueur] = {"ancre": Vector3.INF, "immobile": 0.0, "nid": 0.0, "jaune": 0.0, "frappe": null}
		var suivi: Dictionary = _suivis[joueur]
		suivi["jaune"] = maxf(suivi["jaune"] - delta, 0.0)
		if not griffon.peut_griffer() or not joueur in arene.disponibles() \
				or arene.epargne(joueur) or arene.en_courant(joueur):
			_effacer(suivi)
			_repartir(suivi, joueur)
			continue
		var frappe: Node3D = suivi["frappe"] if is_instance_valid(suivi["frappe"]) else null
		if frappe != null and frappe.est_coloree:
			continue  # le coup est parti, rien ne le rappelle
		# Dans le repère des îlots : ils tournent, lui ne bouge pas.
		var ici: Vector3 = arene.manege.to_local(joueur.global_position) * Vector3(1, 0, 1)
		if ici.distance_to(suivi["ancre"]) > float(fiche["immobile_m"]):
			suivi["ancre"] = ici
			suivi["immobile"] = 0.0
		else:
			suivi["immobile"] += delta
		suivi["nid"] = suivi["nid"] + delta if arene.au_nid(joueur) else 0.0
		var signe := float(fiche["apres_s"]) - float(fiche["signe_s"])
		if frappe != null:
			if attente(joueur) < signe:
				_effacer(suivi)
		elif attente(joueur) >= signe:
			_appeler(joueur, suivi, fiche)


func _appeler(joueur: Node3D, suivi: Dictionary, fiche: Dictionary) -> void:
	var avant := float(fiche["signe_s"])
	var jaune: bool = suivi["jaune"] <= avant + float(fiche["jaune_s"])
	var couleur_s := float(fiche["jaune_s" if jaune else "rouge_s"])
	# Jamais colorées en même temps que l'ombre du piqué : une réaction à la fois.
	var impact: float = griffon.impact_sur(joueur)
	var ecart := float(fiche["ecart_pique_s"])
	if avant < impact + ecart and avant + couleur_s > impact - float(reglages["pique"]["verrou_s"]) - ecart:
		return
	var frappe: Node3D = arene.lancer_frappe(joueur, {"annonce_s": avant + couleur_s,
		"verrou_s": couleur_s, "rayon_m": fiche["rayon_m"]}, jaune, true)
	frappe.coloree.connect(func(_f: Node3D) -> void:
		Coups.son(joueur, reglages["sons"]["cri_serres"])
		parties.emit(joueur, jaune))
	frappe.abattue.connect(_sur_coup.bind(joueur, suivi))
	suivi["frappe"] = frappe


func _sur_coup(frappe: Node3D, touches: Array, joueur: Node3D, suivi: Dictionary) -> void:
	var part := float(reglages["serres"]["part_vie"])
	var parees := false
	if frappe.jaune:
		suivi["jaune"] = float(reglages["serres"]["entre_jaunes_s"])
		parees = joueur in touches and Coups.jaune(joueur, part, griffon, "serres")
	else:
		for touche: Node3D in touches:
			Coups.rouge(touche, part, griffon, "serres")
	_repartir(suivi, joueur)
	tombees.emit(joueur, frappe.jaune, joueur in touches, parees)


func _repartir(suivi: Dictionary, joueur: Node3D) -> void:
	suivi["ancre"] = arene.manege.to_local(joueur.global_position) * Vector3(1, 0, 1)
	suivi["immobile"] = 0.0
	suivi["nid"] = 0.0


func _effacer(suivi: Dictionary) -> void:
	if is_instance_valid(suivi["frappe"]):
		suivi["frappe"].queue_free()
	suivi["frappe"] = null
