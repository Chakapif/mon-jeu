extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## cercle_des_orages.gd — La foudre n'obéit qu'au fer
## =============================================================================
## Un nuage noir ne bouge jamais, au-dessus de neuf pierres et de quatre lances de fer. La
## foudre tombe sur l'une, puis sur l'autre, même sans personne : c'est la leçon. Au milieu,
## un gardien de pierre (gardien_orages.gd) : nos coups ricochent, elle seule le fend.
##
## On arrache une lance (porteur.gd : plus de bouclier), on la plante près de lui, on
## s'écarte, elle tombe. À la moitié, il arrache les lances et les jette. Au dernier tiers,
## la foudre cherche celui qui porte la lance : il faut la lui lancer, elle reste dans sa fente.
##
## En combat, le nuage se recharge entre deux éclairs (« combat_s ») ; prêt, il gronde, la lance
## en main grésille, et il laisse « patiente_s » pour planter avant de frapper où il veut.
##
## Selon la distance du héros : au-delà de « loin_m », la foudre tombe encore, sans annonce au
## sol ; au-delà de « dort_au_dela_m », plus rien ne se calcule, il ne reste que le nuage. Y
## mourir coûte comme partout, sauf si « mort_gratuite » (orages.json) dit le contraire.
##
## Ce que la foudre choisit, dans l'ordre : la lance dans sa fente ; le héros qui porte l'éclair ;
## celui qui porte la lance, à la fin ; la dernière plantée ; sinon une lance ou une pierre,
## chacune son tour. Quand le héros arrive, puis au début du combat sans attendre : la lance
## la plus proche de lui, qu'il la voie frappée.
##
## Ce que la foudre laisse : la lance frappée en combat s'allume (charge_d_orage.gd), une seule
## à la fois. Reprise, le héros porte l'éclair : son premier coup, quel qu'il soit, fend
## l'armure, les suivants doublent (gardien_orages.gd) ; chacun lance un arc (_sur_un_coup). Il le
## paie : l'éclair suivant le cherche. Tombée près du gardien, ou lui passé près d'une lance
## allumée, la foudre fend sa pierre un instant (gardien.fendiller).
##
## Deux rayons : « rayon_m » autour d'une lance plantée par le héros (ou fichée), pour le
## gardien, montré au sol dès qu'elle est plantée (anneau_d_orage.gd) ; « rayon_heros_m » pour
## qui se trouve dessous, et partout ailleurs, montré par l'annonce.

signal annoncee(zone: Dictionary)
signal tombee(zone: Dictionary, touches: Array)

const GardienScene := preload("res://scenes/lieux/gardien_orages.tscn")
const Gardien := preload("res://scripts/lieux/orages/gardien_orages.gd")
const Nuage := preload("res://scripts/lieux/orages/nuage_orage.gd")
const PierreLevee := preload("res://scripts/lieux/pierre_levee.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const Gresillement := preload("res://scripts/lieux/orages/gresillement.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const Signes := preload("res://scripts/lieux/signes_duel.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")
const ChargeDOrage := preload("res://scripts/lieux/orages/charge_d_orage.gd")
const AnneauDOrage := preload("res://scripts/lieux/orages/anneau_d_orage.gd")
const LANCE := "res://assets/lieux/orages/lance.glb"
const CAILLOU := preload("res://assets/nature/caillou_b.glb")  # Poly Haven, CC0
const BLEU := Color(0.62, 0.74, 1.0)
const PIERRES := 9
const LANCES := 4
const HAUT_DE_LANCE := 2.8
const TAILLE_DE_LANCE := Vector3(2.1, 1.1, 2.1)  # plus épaisse : de loin, c'était un trait
const COUP_MAX := 0.5         # part de la vie du héros, même sans armure
const MORT_GRATUITE := &"mort_gratuite"

var gardien: Gardien
var lances: Array[Node3D] = []
## L'éclair qui se prépare : {point, rayon, sur, reste}, {} s'il n'y en a pas.
var zone := {}
## La lance fichée dans le gardien, ou null.
var fichee: Node3D

var _nuage: Nuage
var _barre: BarreBoss
var _pierres: Array[Node3D] = []
var _prochaine := 2.0
var _rang := 0
var _plantee: Node3D         # la dernière plantée par le héros : la foudre la veut
var _froid := {}             # lance -> secondes avant qu'on puisse la reprendre
var _porte_depuis := 0.0
var _coups_restants := 0     # ceux qui tomberont encore dans la fente
var _signe: Node3D
var _cailloux: CPUParticles3D
var _porteur: Node
var _gresillement: Node3D
var _dort := false
## Les lances qui gardent l'éclair : lance -> sa charge (charge_d_orage.gd).
var chargees := {}
## L'éclair que le héros porte, ou null.
var eclair_du_heros: Node3D
var _arme_chargee := ""
var _arc_dans := 0.0
## Faux : le premier éclair du combat attend son tour, comme les autres (pour les essais).
var premier_eclair_montre := true
var _premier := false        # le prochain éclair est pour la lance qu'il voit
var _arrive := false         # il est venu à portée de vue : l'éclair lui a montré une lance
var _tombe_dit := false      # gardien vaincu : la ligne dite à son entrée dans le cercle
var _anneau: Node3D          # le rayon de la lance plantée, au sol


func _preparer() -> void:
	add_to_group(BoutonSpecial.FOURNISSEURS)
	for i in PIERRES:
		var pierre := PierreLevee.new()
		pierre.haut_m = 3.4 + 2.2 * fmod(i * 0.62, 1.0)
		_poser(pierre, Vector2.from_angle(i * TAU / PIERRES + 0.2) * float(fiche["pierres_m"]))
		_griser(pierre)
		pierre.rotation.y = i * 1.7
		_pierres.append(pierre)
	for i in LANCES:
		var lance := ObjetPorte.creer("lance_orage", _forger())
		add_child(lance)
		lances.append(lance)
	_replanter()
	_barre = BarreBoss.new()
	add_child(_barre)
	_cailloux = _soulever_les_cailloux()
	for decor: Node3D in _pierres + lances:
		_cacher_de_loin(decor)
	_lever_l_orage()


# La pierre de l'arène est brune ; ici, c'est la roche grise de la lande.
func _griser(pierre: Node3D) -> void:
	for maille: MeshInstance3D in pierre.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			(maille.get_active_material(i) as BaseMaterial3D).albedo_color = Color(0.5, 0.58, 0.68)


# Passé cette distance, ni pierre ni lance ne se dessine.
func _cacher_de_loin(de: Node3D) -> void:
	for maille: GeometryInstance3D in de.find_children("*", "MeshInstance3D", true, false):
		maille.visibility_range_end = float(fiche["dort_au_dela_m"])


# Le gardien de pierre et son nuage. Refait par la commande d'essai après une victoire.
func _lever_l_orage() -> void:
	for ancien in [gardien, _nuage]:
		if is_instance_valid(ancien):
			ancien.queue_free()
	gardien = GardienScene.instantiate()
	_poser(gardien, Vector2.ZERO)
	_cacher_de_loin(gardien)
	gardien.centre = gardien.global_position
	gardien.chercher_une_lance = _lance_a_arracher
	gardien.porte_l_eclair = func() -> bool: return eclair_du_heros != null
	gardien.fait.connect(_sur_un_fait)
	gardien.vaincu.connect(_sur_victoire)
	gardien.personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: _barre.actualiser(pv))
	_nuage = Nuage.new()
	_nuage.rayon_m = float(fiche["nuage"]["rayon_m"])
	_nuage.loin_m = float(fiche["dort_au_dela_m"])
	_nuage.position.y = float(fiche["nuage"]["haut_m"])
	add_child(_nuage)


# Le cercle s'en va (éteint par F1) : ses lances aussi, même en main ou plantées ailleurs.
# Oubliée, une lance se reprenait avec F à la place de celles du cercle suivant.
func _notification(quoi: int) -> void:
	if quoi != NOTIFICATION_PREDELETE:
		return
	for lance in lances:
		if not is_instance_valid(lance) or is_ancestor_of(lance):
			continue
		if is_instance_valid(lance.porteur):
			lance.porteur.perdre()
		lance.queue_free()


func _forger() -> Node3D:
	var modele: Node3D = (load(LANCE) as PackedScene).instantiate()
	Matieres.habiller(modele)
	modele.scale = TAILLE_DE_LANCE
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			# Un fer poli par la pluie : il doit accrocher la lumière, même la nuit.
			var fer := maille.get_active_material(i) as StandardMaterial3D
			fer.albedo_color = Color(0.55, 0.57, 0.61)
			fer.metallic = 0.55
			fer.roughness = 0.4
			fer.rim_enabled = true
			fer.rim = 0.6
			fer.rim_tint = 0.2
	return modele


func _entrer_dans(nouvelle: String, avant: String) -> void:
	match nouvelle:
		"orage":
			_retirer_l_annonce()
			if avant == "calme":
				_lever_l_orage()
				_replanter()
		"combat":
			_barre.definir(gardien.personnage.obtenir_nom(), gardien.pv_max)
			_barre.actualiser(gardien.personnage.obtenir_pv())
			_barre.visible = true
			_lever_la_protection()
			gardien.commencer(heros)
			_prochaine = 0.0
			_premier = premier_eclair_montre
		"calme":
			_retirer_l_annonce()
			_barre.visible = false
			_nuage.pleuvoir(false)
			_nuage.se_dechirer(8.0 if avant == "combat" else 0.0)
			if avant != "combat" and is_instance_valid(gardien):  # « /lieu orages calme » tout de suite : pas encore posé
				gardien.queue_free()
			if avant != "combat":
				gardien = null  # déjà vaincu dans cette partie
			# Plus personne à fendre : les lances ne se proposent plus.
			for lance in lances:
				lance.prenable = false
				lance.pourquoi_pas = ""


# Rejouer : un gardien neuf, même s'il était encore debout, blessé.
func _remettre_debout() -> void:
	passer_a(fiche["depart"])
	if not is_instance_valid(gardien) or gardien.personnage.obtenir_pv() < gardien.pv_max:
		_lever_l_orage()
		_replanter()


# Il se réveille : la protection de l'arrivée tombe, sinon ses premiers coups ne compteraient pas.
func _lever_la_protection() -> void:
	if fiche["mort_gratuite"]:
		add_to_group(MORT_GRATUITE)
	var abri: Node = get_tree().get_first_node_in_group("retour_sur")
	if abri != null:
		abri.lever("cercle des orages")


func _vivre(delta: float) -> void:
	if not engage and heros != null and is_in_group(MORT_GRATUITE):
		remove_from_group(MORT_GRATUITE)  # il est debout, ou revenu
	if etape == "calme":
		_dire_qu_il_est_tombe()
		return
	_dormir(etape == "orage" and distance_du_heros() > float(fiche["dort_au_dela_m"]))
	if _dort:
		return
	if etape == "orage" and distance_du_heros() > float(fiche["loin_m"]) and _en_main() == null:
		_eclairer_au_loin(delta)
		return
	if etape == "orage":
		_prochaine = minf(_prochaine, float(fiche["foudre"]["seule_s"]))  # il arrive : le rythme de près
		if not _arrive:
			_arrive = true
			_premier = premier_eclair_montre
	for lance: Node3D in _froid.keys():
		_froid[lance] -= delta
		if _froid[lance] <= 0.0:
			_froid.erase(lance)
			lance.prenable = true
	_ecouter_le_porteur()
	_nuage.pleuvoir(distance_du_heros() < float(fiche["nuage"]["rayon_m"]) * 1.6)
	if etape == "orage" and heros != null and (distance_du_heros() < float(fiche["reveil_m"]) or _en_main() != null) \
			and distance_du_heros() < float(fiche["rayon_m"]) and s_engager():
		passer_a("combat")
	_porte_depuis = _porte_depuis + delta if _en_main() != null else 0.0
	_suivre_les_charges(delta)
	_faire_l_orage(delta)


# Gardien vaincu : en entrant dans le cercle, une ligne courte le dit, une fois par visite.
func _dire_qu_il_est_tombe() -> void:
	if heros == null:
		return
	var dedans := distance_du_heros() < float(fiche["rayon_m"])
	if dedans and not _tombe_dit and heros.has_node("Ciblage"):
		heros.get_node("Ciblage").message(str(fiche["vaincu_texte"]))
		get_node("/root/Debug").noter("orages", "le héros entre, le gardien déjà vaincu : %s" % fiche["vaincu_texte"])
	_tombe_dit = dedans or _tombe_dit and distance_du_heros() < float(fiche["rayon_m"]) + 10.0


func _se_relacher(issue: String) -> void:
	_barre.visible = false
	_tout_decharger("le gardien tombe" if issue == GAGNE else "le combat s'arrête (%s)" % issue)
	_oublier_les_lances()
	if issue == GAGNE:
		passer_a("calme")
		return
	gardien.cesser()
	_replanter()
	passer_a("orage")


func _sur_victoire() -> void:
	_nuage.luire()
	CorpsBoss.recompenser(gardien, gardien.personnage.obtenir_nom(), fiche["pieces"], tirage)
	se_degager(GAGNE)


func _sur_un_fait(quoi: String, coup: String) -> void:
	regle(("%s %s" % [coup, quoi]).strip_edges() if quoi in ["touche", "evite"] else quoi)
	if quoi == "fendu":  # sa roche fendue, ou refendue : le temps qu'il reste à découvert
		LigneEffets.montrer(_barre, "À découvert", "a_decouvert", gardien.reste_fendu())


# --- Les lances -----------------------------------------------------------------------

func _replanter() -> void:
	_tout_decharger("les lances sont replantées")
	for i in lances.size():
		var ou := Vector2.from_angle(i * TAU / LANCES + 0.55) * float(fiche["lances_m"])
		lances[i].se_poser(to_global(Vector3(ou.x, _au_sol(ou), ou.y)), i * 1.9)
		lances[i].prenable = true
	_froid.clear()


func _oublier_les_lances() -> void:
	if _en_main() != null:
		_porteur.lacher()
	if fichee != null:
		_faire_tomber_de_la_fente()
	_plantee = null
	_porte_depuis = 0.0


# Il l'a dès qu'il approche : sans lui, F ne prendrait pas la première lance.
func _ecouter_le_porteur() -> void:
	if is_instance_valid(_porteur) or heros == null:
		return
	_porteur = Porteur.de(heros)
	if not _porteur.pose.is_connected(_sur_pose):
		_porteur.pose.connect(_sur_pose)
	if not _porteur.pris.is_connected(_sur_prise):
		_porteur.pris.connect(_sur_prise)
	var combat := heros.get_node("CombatJoueur")
	if not combat.coup_porte.is_connected(_sur_un_coup):
		combat.coup_porte.connect(_sur_un_coup)


func _en_main() -> Node3D:
	if not is_instance_valid(_porteur):
		return null
	var objet: Node3D = _porteur.porte()
	return objet if objet in lances else null


# Plantée ou lancée : la foudre la veut. À la fin, lancée sur lui, elle reste dans sa fente.
func _sur_pose(objet: Node3D, point: Vector3) -> void:
	if not objet in lances:
		return
	if etape == "combat" and _a_plat(point, gardien.global_position) < float(fiche["fente_m"]) and sa_roche_est_fendue():
		_ficher(objet)
		return
	_plantee = objet
	_detourner_l_eclair()


# Un éclair déjà annoncé ailleurs vient ici. Sinon, il faut attendre que le nuage soit prêt.
func _detourner_l_eclair() -> void:
	if etape == "combat" and not zone.is_empty():
		_retirer_l_annonce()
		_prochaine = 0.0


## Au dernier tiers, sa roche ne se referme plus tout à fait.
func sa_roche_est_fendue() -> bool:
	return gardien.part_de_vie() <= float(fiche["fente_sous"])


func _ficher(lance: Node3D) -> void:
	fichee = lance
	lance.prenable = false
	lance.reparent(gardien.modele_racine)
	lance.global_position = gardien.global_position + Vector3.UP * 3.1
	lance.global_basis = Basis(Vector3.UP, tirage.randf() * TAU) * Basis(Vector3.RIGHT, 0.5)
	_coups_restants = int(fiche["fente_coups"])
	_detourner_l_eclair()
	regle("lance dans la fente")


func _faire_tomber_de_la_fente() -> void:
	var lance := fichee
	fichee = null
	lance.reparent(self)
	var cote := Vector2.from_angle(tirage.randf() * TAU) * 3.0
	var ici := to_local(gardien.global_position) + Vector3(cote.x, 0.0, cote.y)
	lance.se_poser(to_global(Vector3(ici.x, _au_sol(Vector2(ici.x, ici.z)), ici.z)), tirage.randf() * TAU)
	lance.prenable = true


# Celle qui est la plus près de lui, si personne ne la tient.
func _lance_a_arracher() -> Node3D:
	var choisie: Node3D = null
	for lance in lances:
		if lance.libre() and lance.prenable and lance != zone.get("sur") and not chargees.has(lance) and (choisie == null
				or lance.global_position.distance_to(gardien.global_position) < choisie.global_position.distance_to(gardien.global_position)):
			choisie = lance
	return choisie


## Pour le bouton de l'action du moment (bouton_special.gd) : au dernier tiers, la lance en
## main se lance sur lui, c'est le plus urgent. Le reste du temps, porteur.gd la fait planter.
func actions_speciales() -> Array:
	var lance := _en_main()
	if lance == null or heros == null or etape != "combat" or not is_instance_valid(gardien) or not sa_roche_est_fendue() \
			or _a_plat(heros.global_position, gardien.global_position) > float(ObjetPorte.reglages()["commun"]["portee_du_lancer_m"]):
		return []
	var jeter := func() -> String:
		if _en_main() != lance or not is_instance_valid(gardien):
			return "plus de lance en main"
		return "" if _porteur.lancer(gardien.global_position) else "les mains ne sont pas libres"
	return [{"id": "lancer_lance_orage", "objet": lance, "faire": jeter}]


# --- L'orage --------------------------------------------------------------------------

func _faire_l_orage(delta: float) -> void:
	if not zone.is_empty():
		_preparer_l_eclair(delta)
		return
	_prochaine -= delta
	if _prochaine > 0.0:
		return
	if etape == "combat" and fichee == null and not _elle_le_cherche() and not _premier \
			and (_plantee == null or not _plantee.libre()):
		_gresiller()
		if _prochaine > -float(fiche["foudre"]["patiente_s"]):
			return
	var sur := _choisir()
	if sur == null:
		return
	var orage: Dictionary = fiche["foudre"]
	var annonce := float(orage["annonce_s"])
	if sur == fichee:
		annonce = float(orage["fente_s"])
	elif sur == heros:
		annonce = float(orage["porteur_s"])
	var large := sur == fichee or sur == _plantee
	zone = {"sur": sur, "point": _pied_de(sur), "rayon": float(orage["rayon_m" if large else "rayon_heros_m"]),
		"rayon_heros": float(orage["rayon_heros_m"]), "reste": annonce, "annonce": annonce,
		"fige_s": float(fiche["charge"]["fige_s"]) if sur == heros and eclair_du_heros != null else 0.5}
	_signe = Signes.esquiver(self, {"forme": "rond", "portee_m": zone["rayon_heros"]}, zone["point"], Vector3.FORWARD)
	_cailloux.emitting = true
	annoncee.emit(zone)


# Personne d'assez près pour en être touché : l'éclair seul, ni annonce ni trace au sol.
func _eclairer_au_loin(delta: float) -> void:
	if not zone.is_empty():
		_retirer_l_annonce()
	_nuage.pleuvoir(false)
	_prochaine -= delta
	if _prochaine > 0.0:
		return
	_prochaine = float(fiche["foudre"]["loin_s"])
	var sur := _choisir()
	if sur != null:
		FoudreDuCiel.tomber(self, _nuage.global_position + Vector3.DOWN * 2.0, _pied_de(sur), BLEU, false)
		_nuage.luire()


func _dormir(oui: bool) -> void:
	if oui == _dort:
		return
	_dort = oui
	if oui:
		_arrive = false
		_retirer_l_annonce()
		_nuage.pleuvoir(false)
	for endormi: Node in [gardien] + lances:
		endormi.process_mode = PROCESS_MODE_DISABLED if oui else PROCESS_MODE_INHERIT


# L'orage est prêt et attend : cela se voit au nuage et à la lance que le héros tient.
func _gresiller() -> void:
	_nuage.gronder()
	var lance := _en_main()
	if lance == null:
		return
	if _gresillement == null:
		_gresillement = Gresillement.new()
		_gresillement.teinte = BLEU
		add_child(_gresillement)
	var bouts := [lance.to_global(Vector3.ZERO), lance.to_global(Vector3.UP * HAUT_DE_LANCE)]
	if bouts[0].y > bouts[1].y:
		bouts.reverse()
	_gresillement.courir(bouts[0], bouts[1], _pied_de(heros))


# Au dernier tiers, porter la lance attire la foudre sans attendre son tour.
func _elle_le_cherche() -> bool:
	return etape == "combat" and _porte_depuis > float(fiche["foudre"]["porteur_apres_s"]) and sa_roche_est_fendue()


func _choisir() -> Node3D:
	if fichee != null:
		return fichee
	if etape == "combat" and eclair_du_heros != null:
		return heros
	if _premier and heros != null:
		_premier = false
		var montree := _lance_a_montrer()
		if montree != null:
			get_node("/root/Debug").noter("orages", "%s : l'éclair sur la lance à %.0f m du héros" % [
				"il arrive" if etape == "orage" else "le combat commence", _a_plat(montree.global_position, heros.global_position)])
			return montree
	if etape == "combat" and _en_main() != null and sa_roche_est_fendue():
		return heros if _elle_le_cherche() else null
	if _plantee != null and _plantee.libre():
		return _plantee
	# En combat, il allume une lance que le héros voit, sans la lui mettre sur la tête.
	if etape == "combat" and heros != null and _lance_a_montrer() != null:
		return _lance_a_montrer()
	# Chacune son tour : les lances d'abord, elles dépassent en fer ; les pierres entre deux.
	var toutes: Array[Node3D] = []
	for i in PIERRES:
		if i < lances.size() and lances[i].libre() and lances[i].prenable:
			toutes.append(lances[i])
		if etape == "orage":
			toutes.append(_pierres[i])
	if toutes.is_empty():
		return null
	_rang = (_rang + 1) % toutes.size()
	return toutes[_rang]


func _pied_de(sur: Node3D) -> Vector3:
	var ici := gardien.global_position if sur == fichee else sur.global_position
	var y: Variant = sol(ici)
	return Vector3(ici.x, y if y != null else ici.y, ici.z)


# L'air crépite, les cailloux se soulèvent. Sur celui qui la porte, l'annonce le suit jusqu'à
# la dernière demi-seconde : il a le temps de lancer, puis de s'écarter.
func _preparer_l_eclair(delta: float) -> void:
	var sur: Variant = zone["sur"]
	if not is_instance_valid(sur) or sur == heros and _en_main() == null and eclair_du_heros == null \
			or sur in lances and sur != fichee and not sur.libre():
		_retirer_l_annonce()
		_prochaine = 0.6
		return
	zone["reste"] -= delta
	# Elle suit qui porte le fer, mais pas hors du cercle : la fuir n'oblige pas à le quitter, et
	# quitter le cercle défait le combat.
	if sur == fichee or sur == heros and zone["reste"] > zone["fige_s"] and distance_du_heros() < float(fiche["rayon_m"]):
		zone["point"] = _pied_de(sur)
		if is_instance_valid(_signe):
			_signe.global_position = zone["point"]
	_cailloux.global_position = zone["point"]
	if is_instance_valid(_signe):
		_signe.suivre(1.0 - zone["reste"] / zone["annonce"])
	if tirage.randf() < delta * 9.0:
		var bout := _haut_de(sur)
		_petit_arc(bout)
	if zone["reste"] <= 0.0:
		_tomber()


func _petit_arc(de: Vector3) -> void:
	var vers := Vector3(tirage.randf_range(-1.0, 1.0), tirage.randf_range(-0.8, 0.5), tirage.randf_range(-1.0, 1.0)).normalized()
	FoudreDuCiel.arc(self, de, de + vers * tirage.randf_range(0.5, 1.1), BLEU, 0.06)


func _haut_de(sur: Node3D) -> Vector3:
	if sur in _pierres:
		return sur.global_position + Vector3.UP * sur.haut_m
	if sur == fichee:
		return gardien.global_position + Vector3.UP * 4.6
	return sur.global_position + Vector3.UP * (2.2 if sur == heros else HAUT_DE_LANCE)


func _tomber() -> void:
	var sur: Node3D = zone["sur"]
	var finie := zone
	var touches := []
	var ou: Vector3 = zone["point"]
	FoudreDuCiel.tomber(self, _nuage.global_position + Vector3(tirage.randf_range(-6.0, 6.0), -2.0, tirage.randf_range(-6.0, 6.0)), ou, BLEU)
	_nuage.luire()
	get_node("/root/Sons").jouer("foudre", ou)
	if etape == "combat" and _a_plat(ou, gardien.global_position) < zone["rayon"] + gardien.rayon_corps:
		touches.append(gardien)
		gardien.foudroyer(float(fiche["foudre"]["fend_s"]))
	elif etape == "combat" and _a_plat(ou, gardien.global_position) < float(fiche["frole"]["frole_m"]):
		gardien.fendiller("la foudre tombe à %.1f m de lui" % _a_plat(ou, gardien.global_position))
	if heros != null and _a_plat(ou, heros.global_position) < zone["rayon_heros"] and absf(heros.global_position.y - ou.y) < 4.0:
		touches.append(heros)
		_foudroyer_le_heros()
	_retirer_l_annonce(true)
	_prochaine = float(fiche["foudre"]["combat_s" if etape == "combat" else "seule_s"])
	if sur in lances:
		if sur == _plantee:
			_plantee = null
		if sur == fichee:
			_coups_restants -= 1
			if _coups_restants <= 0:
				_faire_tomber_de_la_fente()
			else:
				_prochaine = float(fiche["foudre"]["fente_s"])
		if sur != fichee:
			sur.prenable = false
			_froid[sur] = float(fiche["foudre"]["brule_s"])
			if etape == "combat":
				_charger(sur)
	tombee.emit(finie, touches)


func _foudroyer_le_heros() -> void:
	var combat := heros.get_node("CombatJoueur")
	get_node("/root/Debug").annoncer_attaque(gardien if is_instance_valid(gardien) else self, "la foudre")
	regle("foudre reçue")
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var faute := "lourde" if _en_main() != null or eclair_du_heros != null else "majeure"
	combat.recevoir_degats(roundi(maximum * minf(RegleDegats.avant_armure(float(gardien.regles["fautes"][faute]),
		gardien.rarete_de_reference()), COUP_MAX)), true, "la foudre")


func _retirer_l_annonce(elle_tombe := false) -> void:
	zone = {}
	if _cailloux != null:
		_cailloux.emitting = false
	if is_instance_valid(_signe):
		_signe.lacher(self, elle_tombe)
	_signe = null


func _soulever_les_cailloux() -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	grains.emitting = false
	grains.amount = 40
	grains.lifetime = 1.4
	grains.local_coords = false
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	grains.emission_sphere_radius = float(fiche["foudre"]["rayon_heros_m"]) * 0.8
	grains.direction = Vector3.UP
	grains.spread = 8.0
	grains.gravity = Vector3(0.0, 0.5, 0.0)
	grains.initial_velocity_min = 0.3
	grains.initial_velocity_max = 1.0
	grains.angular_velocity_max = 120.0
	# Un vrai caillou de 0,74 m, ramené à 3 à 12 cm.
	grains.scale_amount_min = 0.05
	grains.scale_amount_max = 0.17
	var modele: Node = CAILLOU.instantiate()
	grains.mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	add_child(grains)
	return grains


# --- L'éclair gardé ------------------------------------------------------------------

# Pour la première leçon : la lance libre la plus proche du héros, assez loin pour l'épargner.
func _lance_a_montrer() -> Node3D:
	var loin := float(fiche["premier_eclair"]["loin_du_heros_m"])
	var choisie: Node3D = null
	for lance in lances:
		var d := _a_plat(lance.global_position, heros.global_position)
		if lance.libre() and lance.prenable and d > loin and (choisie == null or d < _a_plat(choisie.global_position, heros.global_position)):
			choisie = lance
	return choisie


func _charger(lance: Node3D) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("orages", "foudre sur une lance")
	if chargees.has(lance):
		debug.noter("orages", "lance chargée : elle l'était déjà")
		return
	var a_la_fois := int(fiche["charge"]["a_la_fois"])
	while chargees.size() + (1 if eclair_du_heros != null else 0) >= a_la_fois and not chargees.is_empty():
		_decharger_la_lance(chargees.keys()[0], "une autre a pris l'éclair")
	if chargees.size() + (1 if eclair_du_heros != null else 0) >= a_la_fois:
		debug.noter("orages", "lance foudroyée, pas chargée : le héros porte déjà l'éclair")
		return
	var charge := ChargeDOrage.creer(lance, HAUT_DE_LANCE, false)
	add_child(charge)
	chargees[lance] = charge
	debug.noter("orages", "lance chargée : l'éclair y reste")


func _decharger_la_lance(lance: Node3D, pourquoi: String) -> void:
	if not chargees.has(lance):
		return
	(chargees[lance] as Node).queue_free()
	chargees.erase(lance)
	get_node("/root/Debug").noter("orages", "lance déchargée : %s" % pourquoi)


func _sur_prise(objet: Node3D) -> void:
	if not chargees.has(objet) or etape != "combat":
		return
	_decharger_la_lance(objet, "reprise par le héros")
	if eclair_du_heros == null:
		eclair_du_heros = ChargeDOrage.creer(heros, 1.3, true)
		add_child(eclair_du_heros)
	eclair_du_heros.reste = float(fiche["charge"]["porte_s"])
	_arme_chargee = str(get_node("/root/Joueur").personnage.equipement.obtenir("arme"))
	# Le prix : le prochain éclair, à son heure, sera pour lui (_choisir).
	get_node("/root/Debug").noter("orages", "lance chargée reprise : le héros porte l'éclair %.0f s, et l'attire" % eclair_du_heros.reste)


## Le héros perd l'éclair qu'il porte : [param pourquoi] au journal.
func decharger_le_heros(pourquoi: String) -> void:
	if eclair_du_heros == null:
		return
	eclair_du_heros.queue_free()
	eclair_du_heros = null
	get_node("/root/Debug").noter("orages", "éclair du héros déchargé : %s" % pourquoi)


func _tout_decharger(pourquoi: String) -> void:
	decharger_le_heros(pourquoi)
	for lance: Node3D in chargees.keys():
		_decharger_la_lance(lance, pourquoi)
	_premier = false


func _suivre_les_charges(delta: float) -> void:
	_arc_dans -= delta
	_montrer_le_rayon(_plantee if etape == "combat" and _plantee != null and _plantee.libre() else null)
	if eclair_du_heros != null:
		var combat: Node = heros.get_node("CombatJoueur") if heros != null else null
		var pourquoi := "épuisé" if eclair_du_heros.reste <= 0.0 \
			else "il n'est plus là" if combat == null \
			else "il meurt" if not combat.est_vivant() \
			else "il change d'arme" if str(get_node("/root/Joueur").personnage.equipement.obtenir("arme")) != _arme_chargee \
			else "il quitte le cercle" if distance_du_heros() > float(fiche["rayon_m"]) else ""
		if pourquoi != "":
			decharger_le_heros(pourquoi)
	if etape != "combat" or not is_instance_valid(gardien):
		return
	# Il passe près d'une lance chargée : l'éclair saute sur lui, sa pierre se fend.
	for lance: Node3D in chargees:
		var d := _a_plat(lance.global_position, gardien.global_position)
		if d < float(fiche["frole"]["lance_m"]) and gardien.fendiller("il passe à %.1f m d'une lance chargée" % d):
			FoudreDuCiel.arc(self, lance.global_position + Vector3.UP * HAUT_DE_LANCE, gardien.point_de_fente(), ChargeDOrage.BLANC_BLEU, 0.1)


# Chaque coup du héros qui porte l'éclair (arme, flèche, sort, malédiction) : un arc vers lui.
# Ce qu'il fait, le gardien le décide (subir_degats) : ici, ce qui se voit et le journal.
func _sur_un_coup(_cible: Node3D, _degats: int) -> void:
	if eclair_du_heros == null or etape != "combat" or not is_instance_valid(gardien) or not gardien.en_combat() or _arc_dans > 0.0:
		return
	_arc_dans = float(fiche["charge"]["entre_s"])
	_tracer_l_arc(heros.global_position + Vector3.UP * 1.3, gardien.point_de_fente())
	get_node("/root/Debug").noter("orages", "éclair du héros : %s" % ("dans sa fente" if gardien.fait_quoi == Gardien.Gardien.FENDU else "sur l'armure"))


# Le rayon d'une lance plantée, au sol, tant qu'elle attend la foudre.
func _montrer_le_rayon(lance: Node3D) -> void:
	if is_instance_valid(_anneau) and (lance == null or _anneau.suivi != lance):
		_anneau.queue_free()
		_anneau = null
	if lance != null and not is_instance_valid(_anneau):
		_anneau = AnneauDOrage.creer(lance, float(fiche["foudre"]["rayon_m"]), float(fiche["foudre"]["rayon_heros_m"]))
		add_child(_anneau)


func _tracer_l_arc(de: Vector3, a: Vector3) -> void:
	var milieu := (de + a) / 2.0 + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.8), randf_range(-0.6, 0.6))
	FoudreDuCiel.arc(self, de, milieu, ChargeDOrage.BLANC_BLEU, 0.12)
	FoudreDuCiel.arc(self, milieu, a, ChargeDOrage.BLANC_BLEU, 0.12)
	get_node("/root/Sons").jouer("orage_arc_du_heros", a)


# --- Places ---------------------------------------------------------------------------

func _poser(noeud: Node3D, ou: Vector2) -> void:
	add_child(noeud)
	noeud.position = Vector3(ou.x, _au_sol(ou), ou.y)


# La hauteur du sol à cette place du lieu, dans son repère.
func _au_sol(ou: Vector2) -> float:
	var y: Variant = sol(to_global(Vector3(ou.x, 0.0, ou.y)))
	return 0.0 if y == null else y - global_position.y


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
