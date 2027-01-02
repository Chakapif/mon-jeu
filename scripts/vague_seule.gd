extends Node3D
## =============================================================================
## vague_seule.gd — Une vague arrive d'elle-même, et vise le château
## =============================================================================
## Enfant des vagues (vagues.gd), à l'heure de horloge_du_monde.gd ; réglages dans
## data/horloge_du_monde.json, clé « vague ». Rien à l'écran : des signes, d'un côté de la
## carte (signes_de_vague.gd), et des éclaireurs, qui font partie de la troupe. Tués, ils
## manqueront.
##
## Le héros près du château ou d'elle : elle est là pour de vrai, marche vers une porte et la
## frappe (marche_de_vague.gd). Sinon, elle n'est plus qu'une liste, sans un seul ennemi en
## scène, qui donne ses coups au même rythme. Il revient : ceux qui restent sont là. Quitter
## le jeu, c'est pareil. Ses coups donnés, ou trop longtemps restée, elle s'en va.
##
## Un passage ouvert, et des coups à donner encore : elle entre et pille le marché, un étal
## après l'autre (etals_pilles.gd). Partie vers une porte, elle la frappe d'abord, même
## enfoncée en chemin par ceux qui la poussent : un passage ouvert ailleurs ne la détourne pas
## avant son premier coup. La porte qu'on annonce est celle qu'elle frappe. Elle ne change de
## porte que si on ouvre la sienne, ou si on en ferme une plus près d'elle.
##
## Jamais deux fois de suite la même intention ni le même côté.

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Marche := preload("res://scripts/marche_de_vague.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const Signes := preload("res://scripts/signes_de_vague.gd")
const EtalsPilles := preload("res://scripts/etals_pilles.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Naissance := preload("res://scripts/naissance_ennemis.gd")
const ID := "vagues"
const HAUT_M := 60.0       # plus haut que tout relief, pour chercher le sol
const VEILLE_S := 0.5
const ETALEMENT_M := 6.0   # autour de leur point d'arrivée
const ESSAIS_DE_PLACE := 12
const RECULS := 12         # pas en arrière, de là où elle est à son point de départ
const REESSAI_S := 10.0
const MARCHE_M := 1.5      # plus haut ou plus bas qu'elle : un mur, pas le sol
const SERRE_M := 1.6       # entre deux ennemis devant le même mur

var reglages: Dictionary
## Vrai quand ses ennemis sont en scène, faux quand elle n'est qu'une liste.
var presente := false

var _vagues: Node3D
var _horloge: Node
var _garde: Dictionary   # écrite avec la partie : voir _preparer()
var _joueur: Node3D
var _signes: Signes
var _eclaireurs := {}    # ennemi -> sa fiche
var _repart := false
var _veille := 0.0
var _reessai_a := 0.0     # secondes depuis son arrivée : aucune place avant, hors des murs


func _init(vagues: Node3D) -> void:
	name = "VagueSeule"
	_vagues = vagues
	reglages = Catalogue.reglages_horloge()["vague"]


func _ready() -> void:
	set_physics_process(false)
	_horloge = Horloge.de(self)
	_joueur = get_tree().get_first_node_in_group("joueur")
	# Le sol n'a sa collision qu'après une image de physique.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	_garde = _horloge.garde(ID)
	_horloge.signes_commencent.connect(_sur_signes)
	_horloge.est_la.connect(_sur_arrivee)
	_horloge.pas.connect(_sur_pas)
	_horloge.fini.connect(_sur_horloge_finie)
	_vagues.ennemi_venu.connect(_mettre_en_route)
	_vagues.vague_finie.connect(_sur_fin)
	_vagues.serie_arretee.connect(_sur_fin)
	get_node("/root/Sauvegarde").bientot_fermee.connect(_tenir_a_jour)
	_reprendre()


## Elle a relu la partie : avant (deux images après l'ouverture), ni côté, ni but.
func prete() -> bool:
	return _garde.has("cote")


## Le numéro de la dernière venue : sa force (vagues.gd).
func numero() -> int:
	return int(_garde.get("numero", 0))


func intention() -> String:
	return _garde.get("intention", "")


## Ceux qui restent, en scène ou non.
func restants() -> int:
	return _garde.get("fiches", []).size()


# --- Avant : les signes ---------------------------------------------------------------

func _sur_signes(id: String, rang: int) -> void:
	if id == ID:
		_preparer(rang)
		_montrer_les_signes()


func _preparer(rang: int) -> void:
	var cotes: Array = reglages["cotes"]
	var autres := range(cotes.size()).filter(func(i: int) -> bool: return i != int(_garde.get("cote", -1)))
	_garde["cote"] = autres[_horloge.tirage.randi() % autres.size()]
	_garde["intention"] = _une_intention(rang)
	_garde["coups"] = 0
	_garde.erase("porte_d_abord")
	_garde["frappe_s"] = 0.0
	_garde["commencee"] = false
	_garde["repart"] = false
	_reessai_a = 0.0
	_garde["fiches"] = []
	var veut: Dictionary = reglages["intentions"][_garde["intention"]]
	var troupe := float(veut["troupe"])
	if troupe > 0.0:
		_garde["numero"] = numero() + 1
		var fiches: Array = _vagues.composer(numero())
		if troupe < 1.0:
			fiches = fiches.filter(func(f: Dictionary) -> bool: return f["arrivee"].is_empty())
			fiches = fiches.slice(0, maxi(ceili(fiches.size() * troupe), 1))
		_garde["fiches"] = fiches
	_noter("vague %d, vers %s, intention « %s », %d ennemis" % [numero(), cotes[_garde["cote"]]["nom"],
		_garde["intention"], _garde["fiches"].size()])


func _une_intention(rang: int) -> String:
	var intentions: Dictionary = reglages["intentions"]
	var choix := intentions.keys().filter(func(nom: String) -> bool:
		return nom != _garde.get("intention", "") and rang >= int(intentions[nom]["des_la"]) \
			and not (_horloge.appele(ID) and float(intentions[nom]["troupe"]) == 0.0))  # un essai montre une troupe
	if choix.is_empty():  # une seule possible à cette venue
		choix = [intentions.keys()[0]]
	return choix[_horloge.tirage.rand_weighted(PackedFloat32Array(choix.map(
		func(nom: String) -> float: return intentions[nom]["part"])))]


func _montrer_les_signes() -> void:
	var ici := origine()
	_signes = Signes.new()
	add_child(_signes)
	_signes.global_position = ici
	var cap := atan2(_vers_le_chateau(ici).x, _vers_le_chateau(ici).z)
	_signes.rotation.y = cap
	if reglages["cor"] != "":
		get_node("/root/Sons").jouer(reglages["cor"], ici)
	var fiches: Array = _garde["fiches"].filter(func(f: Dictionary) -> bool: return f["arrivee"].is_empty())
	for i in mini(int(reglages["eclaireurs"]), fiches.size()):
		var fiche: Dictionary = fiches[i]
		if not fiche.has("lieu"):
			fiche["lieu"] = _au_sol(ici + _vers_le_chateau(ici) * 5.0 + _de_cote(ici) * (i * 3.0 - 1.5))
		var ennemi: Node3D = _vagues.poser(fiche, numero())
		ennemi.distance_detection = float(reglages["eclaireur_voit_m"])
		ennemi.rotation.y = cap
		Signes.donner_une_torche(ennemi)
		_eclaireurs[ennemi] = fiche
		ennemi.mort.connect(_sur_eclaireur_tue.bind(ennemi), CONNECT_ONE_SHOT)


func _sur_eclaireur_tue(ennemi: Node3D) -> void:
	if _eclaireurs.has(ennemi):
		_garde["fiches"].erase(_eclaireurs[ennemi])
		_eclaireurs.erase(ennemi)
		_noter("un éclaireur tué, il en reste %d à venir" % restants())


func _retirer_les_signes() -> void:
	if is_instance_valid(_signes):
		_signes.s_en_aller()
	_signes = null


# --- Elle est là ----------------------------------------------------------------------

func _sur_arrivee(id: String, _rang: int) -> void:
	if id != ID:
		return
	_retirer_les_signes()
	_rentrer_les_eclaireurs()
	if restants() == 0:
		_noter("elle passe au loin" if intention() == "passer" else "plus personne ne vient")
		_horloge.finir(ID)
	else:
		_sonner_l_alerte()
		_se_montrer_ou_non()


# Ils repartent de là où ils sont, avec la vie qui leur reste.
func _rentrer_les_eclaireurs() -> void:
	for ennemi: Variant in _eclaireurs:
		if not is_instance_valid(ennemi):  # retiré par /vague ou /stop : il reste à venir
			continue
		var fiche: Dictionary = _eclaireurs[ennemi]
		fiche["vie"] = float(ennemi.personnage.obtenir_pv()) / ennemi.pv_max
		fiche["lieu"] = _en_liste(ennemi.global_position)
		_vagues.laisser_partir(ennemi)
	_eclaireurs.clear()


func _sonner_l_alerte() -> void:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	if chateau == null:
		return
	chateau.cloche.sonner()
	# Ouvertes, elles ne se frapperaient pas : on les ferme, jamais sur quelqu'un. Le héros
	# resté dehors les rouvre comme d'habitude.
	for porte: Node in chateau.portes.values():
		if porte.ouverte and not porte.est_perce() and not porte._sur_le_seuil() and porte.basculer():
			_noter("on ferme %s" % porte.reglages["nom"])


func _se_montrer_ou_non() -> void:
	if _heros_pres(0.0):
		_entrer_en_scene()
	else:
		_noter("le héros est loin : elle va au château sans lui")


## Le héros est près du château, ou d'elle. [param marge] : en plus, pour ne pas hésiter.
func _heros_pres(marge: float) -> bool:
	if _joueur == null or not _joueur.is_inside_tree():
		return false
	var passage := get_parent().get_parent().get_node_or_null("PassageMonde")
	if passage != null and passage.ailleurs():
		return false
	var centre := Vector3(reglages["centre"][0], 0.0, reglages["centre"][1])
	if _a_plat(_joueur.global_position, centre) <= float(reglages["pres_m"]) + marge:
		return true
	var points: Array = _vagues.ennemis_vivants().filter(func(e: Variant) -> bool: return is_instance_valid(e)).map(
		func(e: Node3D) -> Vector3: return e.global_position) if presente else [_ou_elle_est()]
	return points.any(func(p: Vector3) -> bool:
		return _a_plat(_joueur.global_position, p) <= float(reglages["talonne_m"]) + marge)


# Sans être vue : en chemin, puis devant ce qu'elle frappe.
func _ou_elle_est() -> Vector3:
	var part := clampf(_horloge.depuis(ID) / float(reglages["marche_s"]), 0.0, 1.0)
	return origine().lerp(_but(), part)


# Là où elle est s'il y a une place permise autour ; sinon (un étal, une brèche : elle est dans la
# cour) plus tôt sur son chemin, jusqu'à son point de départ. Nulle part : elle réessaie plus tard.
func _entrer_en_scene() -> void:
	var refusees := 0
	var ici := _ou_elle_est()
	var bonne: Array = []  # une place permise : celle de qui n'en trouve pas d'autre
	if _garde["fiches"].any(func(f: Dictionary) -> bool: return not f.has("lieu")):
		for recul in RECULS + 1:
			ici = _ou_elle_est().lerp(origine(), float(recul) / RECULS)
			bonne = _place_autour(ici)[0]
			if not bonne.is_empty():
				break
	for fiche: Dictionary in _garde["fiches"] if not bonne.is_empty() else []:
		if not fiche.has("lieu"):
			var place := _place_autour(ici)
			fiche["lieu"] = place[0] if not place[0].is_empty() else bonne.duplicate()
			refusees += place[1]
	if _garde["fiches"].any(func(f: Dictionary) -> bool: return not f.has("lieu")):
		_reessai_a = _horloge.depuis(ID) + REESSAI_S
		_noter("aucune place hors des murs : elle ne vient pas, nouvel essai dans %d s" % roundi(REESSAI_S))
		return
	_reessai_a = 0.0
	presente = true
	_repart = bool(_garde["repart"])
	if refusees > 0:
		_noter("autour de %s, %d places refusées (dans l'enceinte, sur un mur ou derrière)" % [ici.snappedf(0.1), refusees])
	_vagues.venir(numero(), _garde["fiches"], not _garde["commencee"])
	_garde["commencee"] = true
	_veille = 0.0
	set_physics_process(true)


# Une place tirée autour de [param ici], là où elle est : jamais dans l'enceinte, ni sur un
# mur ou une tour (le premier sol qu'on trouve d'en haut), ni de l'autre côté d'un mur (rien
# entre elle et ici, comme vagues.gd pour les siens). Arrivée devant une porte de côté, un
# tirage sur trois tombait sinon dans la cour ou sur le chemin de ronde, d'où il descend dans
# la cour sans passer de porte. [place, nombre de tirages refusés] ; aucun bon : [[], …].
func _place_autour(ici: Vector3) -> Array:
	var espace := get_world_3d().direct_space_state
	for essai in ESSAIS_DE_PLACE:
		var ecart: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _horloge.tirage.randf() * TAU) * _horloge.tirage.randf_range(1.0, ETALEMENT_M)
		var place := _au_sol(ici + ecart)
		var point := _en_vecteur(place)
		if Naissance.dans_l_enceinte(point) or absf(point.y - ici.y) > MARCHE_M:
			continue
		if espace.intersect_ray(PhysicsRayQueryParameters3D.create(ici + Vector3.UP, point + Vector3.UP, 1)).is_empty():
			return [place, essai]
	return [[], ESSAIS_DE_PLACE]


# Le héros s'est éloigné : elle continue sans lui.
func _sortir_de_scene() -> void:
	_tenir_a_jour()
	for fiche: Dictionary in _garde["fiches"]:
		fiche.erase("lieu")
	_vagues.replier()
	presente = false
	set_physics_process(false)
	_noter("le héros est parti : il en reste %d, elle continue sans lui" % restants())


func _mettre_en_route(ennemi: CharacterBody3D) -> void:
	var rang: int = _vagues.ennemis_vivants().size()
	var but := _but()
	# En arc devant le mur : chacun sa place, personne dans le voisin.
	var place := _de_cote(but) * SERRE_M * ceilf(rang / 2.0) * (1.0 if rang % 2 == 0 else -1.0)
	ennemi.marche = Marche.new(ennemi, reglages["marche"], place.limit_length(SERRE_M * 3.0))
	ennemi.marche.repart = _repart
	_envoyer(ennemi)


func _envoyer(ennemi: Node3D) -> void:
	if _repart:
		ennemi.marche.aller(origine(), origine())
	else:
		var but := _but()
		ennemi.marche.aller(but, _cible().get("point", but))


func _physics_process(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	_tenir_a_jour()
	if not _heros_pres(float(reglages["marge_m"])):
		_sortir_de_scene()
		return
	for ennemi: Node3D in _vagues.ennemis_vivants():
		if not is_instance_valid(ennemi) or ennemi.marche == null:
			continue
		if _repart and ennemi.marche.arrive():
			_vagues.laisser_partir(ennemi)
		else:
			_envoyer(ennemi)


# Ce qui part avec la partie. Rien pendant les signes : les éclaireurs y sont déjà.
func _tenir_a_jour() -> void:
	if presente and _vagues.seule:
		_garde["fiches"] = _vagues.fiches()


# Le temps du monde : il ne passe pas ici pendant un boss, une scène ou un chargement.
func _sur_pas(secondes: float) -> void:
	if _horloge.etat(ID) != Horloge.LA:  # un autre peut être là en même temps : ceux que l'histoire appelle
		return
	var depuis: float = _horloge.depuis(ID)
	if presente:
		if not _repart and depuis > float(reglages["duree_max_s"]):
			_s_en_aller("elle est là depuis trop longtemps")
		elif not _repart and _vagues.ennemis_vivants().any(func(e: Variant) -> bool:
				return is_instance_valid(e) and e.marche != null and e.marche.arrive()):
			_frapper(secondes)
		return
	if depuis < _reessai_a and _heros_pres(0.0):
		return  # aucune place tout à l'heure
	elif _reessai_a > 0.0 and depuis > float(Catalogue.reglages_horloge()["evenements"][ID]["reste_s"]):
		_finir_au_loin()
	elif _heros_pres(0.0):
		_noter("le héros arrive, %d s après elle : il en reste %d" % [roundi(depuis), restants()])
		_entrer_en_scene()
	elif bool(_garde["repart"]) or depuis > float(Catalogue.reglages_horloge()["evenements"][ID]["reste_s"]):
		_finir_au_loin()
	elif depuis > float(reglages["marche_s"]):
		_frapper(secondes)


func _frapper(secondes: float) -> void:
	_garde["frappe_s"] = float(_garde["frappe_s"]) + secondes
	if float(_garde["frappe_s"]) < float(reglages["coup_toutes_les_s"]):
		return
	_garde["frappe_s"] = 0.0
	var une := _cible()  # avant de compter le coup : le premier va à la porte retenue
	_garde["coups"] = int(_garde["coups"]) + 1
	var touche: String = une.get("nom", "")
	if touche != "":
		une["piece"].encaisser(1, une["point"], une["point"] - une["devant"])
	_noter("coup %d au château : %s" % [_garde["coups"], touche if touche != "" else "plus rien à casser"])
	if int(_garde["coups"]) >= int(reglages["intentions"][intention()]["coups"]) or touche == "":
		_s_en_aller("elle a fait ce qu'elle voulait")


func _s_en_aller(pourquoi: String) -> void:
	_noter("elle s'en va : %s" % pourquoi)
	_repart = true
	_garde["repart"] = true
	for ennemi: Variant in _vagues.ennemis_vivants():
		if is_instance_valid(ennemi) and ennemi.marche != null:
			ennemi.marche.repart = true


func _finir_au_loin() -> void:
	_noter("repartie sans avoir vu le héros : %d ennemis, %d coups au château" % [restants(), _garde["coups"]])
	_garde["fiches"] = []
	_horloge.finir(ID)


# Battue, repartie sous les yeux du héros, ou arrêtée par /stop. Une série de /vague n'y
# change rien.
func _sur_fin(_numero: int) -> void:
	if not _vagues.seule:
		return
	presente = false
	set_physics_process(false)
	_garde["fiches"] = []
	_horloge.finir(ID)


# Arrêtée par /stop avant d'être en scène : ni signes, ni éclaireurs, ni liste.
func _sur_horloge_finie(id: String, _rang: int) -> void:
	if id != ID:
		return
	_retirer_les_signes()
	_rentrer_les_eclaireurs()
	_garde["fiches"] = []


# --- La partie rouverte -----------------------------------------------------------------

func _reprendre() -> void:
	if _horloge.etat(ID) == Horloge.ATTENTE:
		return
	if not _lisible():
		_noter("vague illisible dans la partie : oubliée")
		_garde.erase("fiches")
		_horloge.finir(ID)
	elif _horloge.etat(ID) == Horloge.SIGNES:
		_montrer_les_signes()
	else:
		_noter("la vague %d a attendu : il en reste %d" % [numero(), restants()])
		_se_montrer_ou_non()


func _lisible() -> bool:
	return reglages["intentions"].has(_garde.get("intention")) and _garde.get("fiches") is Array \
		and ["cote", "coups", "frappe_s", "numero"].all(func(cle: String) -> bool:
			return (_garde.get(cle) is float or _garde.get(cle) is int) and _garde[cle] >= 0) \
		and int(_garde["cote"]) < reglages["cotes"].size() \
		and _garde.get("commencee") is bool and _garde.get("repart") is bool \
		and _garde["fiches"].all(func(f: Variant) -> bool:
			return f is Dictionary and f.get("id") is String and not Catalogue.obtenir_pnj(f["id"]).is_empty() \
				and f.get("vie") is float and f.get("rapide") is bool and f.get("arrivee") is Dictionary \
				and f.get("releve", false) is bool \
				and (not f.has("lieu") or f["lieu"] is Array and f["lieu"].size() == 3 \
					and f["lieu"].all(func(v: Variant) -> bool: return v is float and is_finite(v))))


# --- Les places ------------------------------------------------------------------------

## D'où elle vient, au sol.
func origine() -> Vector3:
	var cote: Dictionary = reglages["cotes"][int(_garde["cote"])]
	return _en_vecteur(_au_sol(Vector3(cote["x"], 0.0, cote["z"])))


# Les étals dès qu'elle peut entrer ; sinon une porte, puis un mur. Avant son premier coup, la
# porte fermée qu'elle vise reste son but si ceux qui la poussent l'enfoncent, ou si un passage
# s'ouvre ailleurs ; une autre porte fermée plus près, ou la sienne ouverte, la font changer.
func _cible() -> Dictionary:
	var une := _cible_du_moment()
	var retenue := _porte_d_abord()
	if not retenue.is_empty() and (retenue["piece"].est_perce() or not _est_une_porte(une)):
		return retenue
	_retenir_la_porte(une)
	return une


func _cible_du_moment() -> Dictionary:
	if _peut_piller():
		var etal := EtalsPilles.cible(get_tree(), origine())
		if not etal.is_empty():
			return etal
	return ChateauFrappe.cible(get_tree(), origine())


func _est_une_porte(une: Dictionary) -> bool:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	return not une.is_empty() and chateau != null and chateau.portes.values().has(une["piece"])


func _retenir_la_porte(une: Dictionary) -> void:
	if int(_garde.get("coups", 0)) > 0 or _garde.is_empty():
		return
	var nom: String = str(une["nom"]) if _est_une_porte(une) else ""
	if nom != str(_garde.get("porte_d_abord", "")):
		_garde["porte_d_abord"] = nom
		if nom != "":
			_noter("elle vise %s, et la frappera d'abord" % nom)


func _porte_d_abord() -> Dictionary:
	if int(_garde.get("coups", 0)) > 0 or str(_garde.get("porte_d_abord", "")) == "":
		return {}
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	for porte: Node3D in chateau.portes.values() if chateau != null else []:
		if porte.reglages["nom"] == _garde["porte_d_abord"] and not porte.ouverte:
			return {"piece": porte, "nom": porte.reglages["nom"], "point": porte.global_position,
				"devant": porte.global_position + porte.global_basis.z.normalized() * ChateauFrappe.RECUL_M}
	return {}


func _peut_piller() -> bool:
	var veut: Dictionary = reglages["intentions"].get(intention(), {})
	if not veut.get("pille", false) or not Catalogue.systeme_actif(EtalsPilles.SYSTEME) \
			or _horloge.rang(ID) < int(Catalogue.reglages_horloge()["pillage"]["des_la"]) and not _horloge.appele(ID):
		return false
	var bilan := ChateauFrappe.bilan(get_tree())
	return bilan[0] + bilan[2] > 0


# Devant ce qu'elle frappe ; le milieu du château s'il n'y a plus rien.
func _but() -> Vector3:
	var cible := _cible()
	return cible["devant"] if not cible.is_empty() else Vector3(reglages["centre"][0], 0.0, reglages["centre"][1])


func _vers_le_chateau(ici: Vector3) -> Vector3:
	return (Vector3(reglages["centre"][0] - ici.x, 0.0, reglages["centre"][1] - ici.z)).normalized()


func _de_cote(ici: Vector3) -> Vector3:
	return _vers_le_chateau(ici).cross(Vector3.UP)


func _au_sol(point: Vector3) -> Array:
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(point.x, HAUT_M, point.z))
	return _en_liste(Vector3(point.x, (y if y != null else 0.0) + 0.05, point.z))


static func _en_liste(point: Vector3) -> Array:
	return [snappedf(point.x, 0.01), snappedf(point.y, 0.01), snappedf(point.z, 0.01)]


static func _en_vecteur(liste: Array) -> Vector3:
	return Vector3(liste[0], liste[1], liste[2])


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("vagues", quoi)
