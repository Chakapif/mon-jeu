extends Node
## =============================================================================
## serres.gd — Les serres du Griffon : qui elles visent, et leur coup
## =============================================================================
## Rester « immobile_m » autour du même point plus de « apres_s », ou s'attarder
## autant au Nid : il lâche ce qu'il préparait et vient griffer. C'est aussi ainsi
## qu'il défend son Nid. C'est griffon.gd qui dit s'il peut (peut_griffer) : jamais
## deux attaques à la fois, et rien ne se compte pendant qu'il fait autre chose.
##
## Une zone pâle prévient ; en sortir la retire (au Nid, il faut quitter l'îlot).
## Puis elle prend sa couleur :
##   JAUNE  elle suit, il faut parer ;
##   ROUGE  si le bouclier ne peut pas encore être prêt : il suffit de bouger.

## Le coup est parti ([param jaune] : à parer ; sinon, à esquiver).
signal parties(joueur: Node3D, jaune: bool)
## [param parees] : arrêtées par le bouclier.
signal tombees(joueur: Node3D, jaune: bool, touche: bool, parees: bool)
## Le joueur a bougé à temps : rien ne tombe.
signal retirees(joueur: Node3D)

const Coups := preload("res://scripts/boss_final/air/coups.gd")

var arene: Node3D
var griffon: Node3D
var reglages: Dictionary  # tout air.json

var _suivis := {}  # joueur -> {ancre, immobile, nid, jaune}
var _frappe: Node3D
var _proie: Node3D
var _ancre := Vector3.ZERO  # où était la proie, dans le repère des îlots


## Secondes depuis lesquelles il ne bouge plus (ou reste au Nid).
func attente(joueur: Node3D) -> float:
	return maxf(_suivis[joueur]["immobile"], _suivis[joueur]["nid"]) if _suivis.has(joueur) else 0.0


## La zone apparaît sous [param joueur] (demandé par griffon.gd).
func lancer(joueur: Node3D) -> void:
	var fiche: Dictionary = reglages["serres"]
	var jaune: bool = _suivi(joueur)["jaune"] <= float(fiche["annonce_s"])
	_proie = joueur
	_ancre = _place(joueur)
	_frappe = arene.lancer_frappe(joueur, {"annonce_s": fiche["annonce_s"],
		"verrou_s": fiche["jaune_s" if jaune else "rouge_s"], "rayon_m": fiche["rayon_m"]}, jaune, true)
	_frappe.coloree.connect(func(_f: Node3D) -> void:
		Coups.son(joueur, reglages["sons"]["cri_serres"])
		parties.emit(joueur, jaune))
	_frappe.abattue.connect(_sur_coup)
	get_node("/root/Debug").noter_attaque(griffon, "serres", float(fiche["annonce_s"]) + 0.5)


func tout_oublier() -> void:
	if is_instance_valid(_frappe):
		_frappe.annuler()
	_frappe = null
	_suivis.clear()


func _physics_process(delta: float) -> void:
	_surveiller_la_proie()
	for joueur: Node3D in arene.joueurs:
		if not is_instance_valid(joueur):
			continue
		var suivi := _suivi(joueur)
		# Son bouclier, lui, se recharge toujours.
		suivi["jaune"] = maxf(suivi["jaune"] - delta, 0.0)
		if _intouchable(joueur) or not griffon.peut_griffer(joueur):
			_repartir(suivi, joueur)
			continue
		# Dans le repère des îlots : ils tournent, lui ne bouge pas.
		if _place(joueur).distance_to(suivi["ancre"]) > float(reglages["serres"]["immobile_m"]):
			suivi["ancre"] = _place(joueur)
			suivi["immobile"] = 0.0
		else:
			suivi["immobile"] += delta
		suivi["nid"] = suivi["nid"] + delta if arene.au_nid(joueur) else 0.0
		if attente(joueur) >= float(reglages["serres"]["apres_s"]):
			griffon.griffer(joueur)


# Tant que la zone est pâle, la proie peut encore s'en tirer en bougeant.
func _surveiller_la_proie() -> void:
	if not is_instance_valid(_frappe) or not _frappe.is_in_group("frappes_air") or _frappe.est_coloree:
		return
	var partie: bool = not is_instance_valid(_proie) or _intouchable(_proie)
	if not partie and griffon.defend_le_nid():
		partie = not arene.au_nid(_proie)
	elif not partie:
		partie = not arene.au_nid(_proie) and _place(_proie).distance_to(_ancre) > float(reglages["serres"]["immobile_m"])
	if partie:
		_frappe.annuler()
		_frappe = null
		retirees.emit(_proie)


# Le répit de celui qu'on vient de remonter ne compte pas ici : entre l'attente et
# l'annonce, le coup tombe 5 s plus tard au plus tôt, bien après la fin du répit.
func _intouchable(joueur: Node3D) -> bool:
	return not joueur in arene.disponibles() or arene.en_courant(joueur)


func _sur_coup(frappe: Node3D, touches: Array) -> void:
	var part := float(reglages["serres"]["part_vie"])
	var parees := false
	if frappe.jaune:
		_suivi(_proie)["jaune"] = float(reglages["serres"]["entre_jaunes_s"])
		parees = _proie in touches and Coups.jaune(_proie, part, griffon, "serres")
	else:
		for touche: Node3D in touches:
			Coups.rouge(touche, part, griffon, "serres")
	_frappe = null
	tombees.emit(_proie, frappe.jaune, _proie in touches, parees)


func _suivi(joueur: Node3D) -> Dictionary:
	if not _suivis.has(joueur):
		_suivis[joueur] = {"ancre": Vector3.INF, "immobile": 0.0, "nid": 0.0, "jaune": 0.0}
	return _suivis[joueur]


func _repartir(suivi: Dictionary, joueur: Node3D) -> void:
	suivi["ancre"] = _place(joueur)
	suivi["immobile"] = 0.0
	suivi["nid"] = 0.0


func _place(joueur: Node3D) -> Vector3:
	return arene.manege.to_local(joueur.global_position) * Vector3(1, 0, 1)
