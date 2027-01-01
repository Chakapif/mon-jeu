extends Node3D
## Vagues de squelettes. Sur la carte d'essai, elles viennent seules (vague_seule.gd,
## horloge_du_monde.gd) ; /vague au terminal de test en lance une série. Règles et
## nombres repris du brouillon « combat auto » de Chakapif ; les réglages sont
## dans data/vagues.json. Ce sont les ennemis ordinaires (ennemi.gd, pnjs.json) :
## expérience, butin et quêtes marchent comme ailleurs.
##
## Une vague venue seule (« seule ») ne s'enchaîne pas, ne dit rien à l'écran et vise le
## château : venir(), fiches() et replier() la font entrer, la décrivent et la retirent.
## Une série de /vague quittée reprend au début de sa vague (Joueur.vague, dans la partie).
##
## Chaque vague est plus forte que la précédente : renfort(), appliqué à la vie et
## aux dégâts de l'ennemi quand il apparaît (ennemi.gd, renforcer()). Ils frappent à
## plusieurs : « part_du_coup » dit ce qui reste de chacun de leurs coups (système
## « equipement_de_reference », regle_degats.gd). Plus dure, une vague rapporte un peu
## plus : gain_en_plus() (système « recompenses_des_vagues »).
## Moins de monde, mais des ennemis plus solides et qui frappent chacun leur tour :
## renforts_vague.gd, système « vagues_solides ».
##
## Accroches pour les autres systèmes (nœud du groupe "vagues") :
##   vague_preparee(numero, composition)  avant la vague : « composition » (liste
##       d'identifiants de PNJ) peut être modifiée sur place, et faire_arriver() dit
##       comment vient celui qu'on y ajoute (geants_vague.gd) ;
##   vague_commencee(numero), vague_finie(numero), serie_arretee(numero) ;
##   retenir_fin(cle) / liberer_fin(cle)  la vague ne se termine pas tant qu'une
##       clé la retient.

signal vague_preparee(numero: int, composition: Array)
signal vague_commencee(numero: int)
signal vague_finie(numero: int)
signal serie_arretee(numero: int)
signal ennemi_venu(ennemi: Node3D)  # d'une vague venue seule

const CorpsAuSol := preload("res://scripts/corps_au_sol.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Renforts := preload("res://scripts/renforts_vague.gd")
const Commandes := "res://scripts/commandes_terminal.gd"
const RELEVE := "relevé"  # l'origine de ceux d'un nécromancien (necromanciens.gd)
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Naissance := preload("res://scripts/naissance_ennemis.gd")
const FlechesDesDerniers := preload("res://scripts/fleches_des_derniers.gd")
const HAUT := Vector3.UP
const TAILLE_D_UN_GROS := 6.0  # un éléphant et son archer : vus par-dessus un mur
const ESSAIS_D_UN_GROS := 40  # images à lui chercher une place, puis il ne vient pas
const DERNIERS_APRES_S := 30.0  # choix provisoire : peu d'ennemis depuis ce temps, on montre où ils sont
const PATIENCE_D_UN_GROS := 5.0  # fois « delai_retour » : il contourne, ou perce un mur

var numero := 0  # 0 : aucune série en cours
var seule := false  # la vague en cours est venue d'elle-même

var _joueur: CharacterBody3D
var _a_creer: Array[String] = []
var _rapides: Array[bool] = []  # même ordre que _a_creer
var _vivants: Array = []
var _cadavres := {}  # nœud -> secondes avant de le retirer
var _retenues := {}
var _gardees: Array = []        # ce qui doit encore entrer d'une vague venue seule : voir fiches()
var _en_chute := {}             # clé de retenue -> fiche de celui qui sortira du cratère
var _sans_suite := false        # une série d'avant l'horloge : elle finit sa vague, sans plus
var _chutes: Array = []         # météorites de la série : un ennemi sort de chacune
var _arrivees := {}  # id de PNJ -> comment il vient à cette vague, voir faire_arriver()
var _tours: RefCounted  # partagés par toute la vague ; null : chacun frappe dès qu'il peut
var _suite_dans := -1.0  # > 0 : la vague `numero` part après ce délai
var _placement := 0.0
var _duree := 0.0  # secondes de jeu depuis le début de la vague
var _fleches: FlechesDesDerniers  # null : cette carte ne les montre pas, ou à sa façon (vagues_chateau.gd)
var _peu_depuis := 0.0  # secondes où il ne reste que les derniers, tous arrivés
var _nombre := 0   # squelettes de la vague
var _echecs := 0
## Aucun squelette n'arrive à moins de cette distance de l'escalier des îles.
var degagement := 0.0
var _ressources: Array[Resource] = []
var _prechargees := {}  # id de PNJ -> vrai
var _titre: Label


func _ready() -> void:
	add_to_group("vagues")
	_joueur = get_node("../Player")
	degagement = Catalogue.reglage("degagement_escalier")
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv_joueur)
	_preparer_annonce()
	_declarer_commandes()
	if Catalogue.systeme_actif("histoire"):
		_fleches = FlechesDesDerniers.new(_derniers, _joueur)
		add_child(_fleches)
		# Le héros dans un autre monde, la carte est cachée et ne calcule plus : la flèche resterait là.
		visibility_changed.connect(func() -> void: _fleches.visible = is_visible_in_tree())
	_reprendre()


# Une série quittée repart au début de sa vague.
func _reprendre() -> void:
	if get_node("/root/Joueur").vague > 0:
		lancer(get_node("/root/Joueur").vague)
		_sans_suite = Catalogue.systeme_actif("horloge_du_monde")


## Par combien la vague [param n] multiplie la vie ("vie_par_vague") ou les
## dégâts ("degats_par_vague") : 1 à la vague [param depuis], puis en ligne droite,
## moins vite après "vague_ralentie", sans jamais s'arrêter.
static func renfort(reglage: String, n: int, depuis := 1) -> float:
	var reglages := Catalogue.reglages_vagues()
	var pas := maxi(n - depuis, 0)
	var lents := clampi(n - int(reglages["vague_ralentie"]), 0, pas)
	return 1.0 + float(reglages[reglage]) * (pas - lents) + float(reglages[reglage + "_ensuite"]) * lents


## Part d'expérience et de butin en plus à la vague [param n]. Elle suit la hausse de
## vie : 0 à la première vague, « gain_en_plus_max » dès que la hausse ralentit.
static func gain_en_plus(n: int) -> float:
	if not Catalogue.systeme_actif("recompenses_des_vagues"):
		return 0.0
	var reglages := Catalogue.reglages_vagues()
	var hausse_max := renfort("vie_par_vague", int(reglages["vague_ralentie"])) - 1.0
	if hausse_max <= 0.0:
		return 0.0
	return float(reglages["gain_en_plus_max"]) * minf((renfort("vie_par_vague", n) - 1.0) / hausse_max, 1.0)


func en_cours() -> bool:
	return numero > 0


## Nombre de squelettes de vague encore debout ou à venir.
func restants() -> int:
	return _vivants.size() + _a_creer.size() + _gardees.size() + _en_chute.size()


func ennemis_vivants() -> Array:
	return _vivants.duplicate()


## Lance la série à la vague [param depart] ; remplace une série en cours.
func lancer(depart := 1) -> void:
	if seule:
		arreter()
	_noter_l_abandon()
	_retirer_les_ennemis()
	_sans_suite = false
	numero = maxi(depart, 1)
	_noter(numero)
	_suite_dans = float(Catalogue.reglages_vagues()["delai_premiere"])


## Arrête la série et retire ses squelettes (pas ceux du monde).
func arreter() -> void:
	if not en_cours():
		return
	var dernier := numero
	_noter_l_abandon()
	_retirer_les_ennemis()
	numero = 0
	_suite_dans = -1.0
	_noter(0)
	serie_arretee.emit(dernier)
	seule = false


# Carte quittée, ou partie fermée, au milieu d'une vague.
func _exit_tree() -> void:
	_noter_l_abandon()


func _noter_l_abandon() -> void:
	if en_cours() and _suite_dans <= 0.0:
		get_node("/root/Debug").noter("vagues", "vague %d abandonnée après %d s : reste %d ennemis sur %d" % [
			numero, roundi(_duree), restants(), _nombre])


func retenir_fin(cle: StringName) -> void:
	_retenues[cle] = true


func liberer_fin(cle: StringName) -> void:
	_retenues.erase(cle)


## Pour un ennemi ajouté pendant vague_preparee, à cette vague seulement :
##   "arrivee": "meteorite"  il sort d'une météorite (« ou » : voir renforts_vague.gd) ;
##   "loin_m": 26.0  il est gros : il lui faut de la place, à cette distance ;
##   "sinon": [ids]  ceux qui viennent s'il n'y a pas assez de place pour lui.
func faire_arriver(id_pnj: String, comment: Dictionary) -> void:
	_arrivees[id_pnj] = comment


## Un ennemi venu avec un autre (un archer descendu de sa monture, un éléphant) : la vague
## ne finit pas sans lui.
func adopter(ennemi: Node3D, _monture: Node3D) -> void:
	ennemi.set_meta("origine", "vague %d" % numero)
	ennemi.mort.connect(_sur_mort.bind(ennemi))
	ennemi.butin_pris.connect(_sur_butin_pris.bind(ennemi))
	_vivants.append(ennemi)
	if seule:
		ennemi_venu.emit(ennemi)


# --- Une vague venue seule (vague_seule.gd) ----------------------------------------------

## Qui viendrait à la vague [param n], sans rien lancer : une fiche par ennemi, {"id",
## "vie" (part), "rapide", "arrivee"}. « lieu », [x, y, z], s'y ajoute avant venir() ;
## « releve » : remis debout par un nécromancien, il ne rapporte rien.
## La vague en cours n'en sait rien : composée pendant qu'une autre n'a pas fini d'entrer,
## celle-ci restait sans « seule », devenait une série de /vague, et l'horloge refusait
## alors la vague suivante (« essai en cours »).
func composer(n: int) -> Array:
	var avant := [seule, _a_creer.duplicate(), _rapides.duplicate(), _arrivees.duplicate(true)]
	seule = true
	_composer(n)
	var prevus: Array = []
	for i in _a_creer.size():
		prevus.append({"id": _a_creer[i], "vie": 1.0, "rapide": _rapides[i],
			"arrivee": _arrivees.get(_a_creer[i], Renforts.arrivee(n, _a_creer[i])).duplicate(true)})
	seule = avant[0]
	_a_creer.assign(avant[1])
	_rapides.assign(avant[2])
	_arrivees = avant[3]
	return prevus


## Fait entrer [param qui], un par image. [param nouvelle] : faux si elle avait déjà
## commencé, quittée ou laissée derrière soi.
func venir(n: int, qui: Array, nouvelle: bool) -> void:
	numero = n
	seule = true
	_suite_dans = -1.0
	_tours = Renforts.tours(n)
	_gardees = qui.duplicate()
	for fiche: Dictionary in _gardees:
		_precharger(fiche["id"])
	_duree = 0.0
	_peu_depuis = 0.0
	_nombre = _gardees.size()
	get_node("/root/Debug").noter("vagues", "vague %d %s : %d ennemis" % [n, "venue seule" if nouvelle else "reprise", _nombre])
	if nouvelle:
		vague_commencee.emit(n)


## Un seul, avant les autres : un éclaireur de la vague [param n].
func poser(fiche: Dictionary, n: int) -> Node3D:
	var avant := numero
	numero = n
	var ennemi := _placer_une_fiche(fiche)
	numero = avant
	return ennemi


## Ceux qui restent, là où ils sont.
func fiches() -> Array:
	var restent: Array = _gardees + _en_chute.values()
	for ennemi: Node3D in _vivants:
		if is_instance_valid(ennemi) and ennemi.est_vivant():
			var ou := ennemi.global_position.snappedf(0.01)
			var fiche := {"id": ennemi.id_pnj, "rapide": ennemi.get_meta("rapide", false), "arrivee": {},
				"vie": snappedf(float(ennemi.personnage.obtenir_pv()) / ennemi.pv_max, 0.001), "lieu": [ou.x, ou.y, ou.z]}
			if ennemi.get_meta("origine", "") == RELEVE:
				fiche["releve"] = true
			restent.append(fiche)
	return restent


## Plus personne en scène, mais rien n'est fini. Les corps tombés restent à fouiller.
func replier() -> void:
	for ennemi in _vivants:
		if is_instance_valid(ennemi):
			_retirer(ennemi)
	_oublier_ceux_qui_viennent()
	numero = 0
	seule = false


## Celui-ci est reparti.
func laisser_partir(ennemi: Node3D) -> void:
	_vivants.erase(ennemi)
	_retirer(ennemi)


# Chacun a sa place : ni cherchée autour du héros, ni cachée à la caméra.
func _faire_entrer_une_fiche() -> void:
	var fiche: Dictionary = _gardees[0]
	var arrivee: Dictionary = fiche["arrivee"]
	if arrivee.get("arrivee", "") == "meteorite" and _faire_tomber(fiche["id"], arrivee.get("ou", []), fiche):
		_gardees.pop_front()
		return
	_gardees.pop_front()
	ennemi_venu.emit(_placer_une_fiche(fiche))


func _placer_une_fiche(fiche: Dictionary) -> Node3D:
	var lieu: Array = fiche["lieu"]
	var ennemi := _placer(fiche["id"], Vector3(lieu[0], lieu[1], lieu[2]), fiche["rapide"], float(fiche["arrivee"].get("loin_m", 0.0)))
	if fiche.get("releve", false):  # par un nécromancien : il ne rapporte toujours rien
		ennemi.retenir_mort = true
		ennemi.set_meta("origine", RELEVE)
		get_tree().call_group("necromanciens", "reprendre", ennemi)
	ennemi.personnage.definir_pv(maxi(roundi(ennemi.pv_max * float(fiche["vie"])), 1))
	return ennemi


## Réponse à /vague.
func commande(arguments: PackedStringArray) -> String:
	if arguments.is_empty():
		lancer(1)
		return "Vagues lancées (/vague stop pour arrêter)."
	if arguments[0].to_lower() == "stop":
		# Le combat d'une quête : il s'arrête et la quête attend, sinon elle le rappelle.
		var histoire := get_node_or_null("/root/Histoire")
		if histoire != null and histoire.combat_en_cours() and not histoire.combat_en_pause:
			return histoire.arreter_le_combat("/vague stop")
		if not Catalogue.systeme_actif("assauts"):
			return load("res://scripts/arret_general.gd").tout(get_tree())  # le même code que /stop
		if not en_cours():  # les vagues du château (vagues_chateau.gd) gardent leur propre arrêt
			return "Aucune vague en cours."
		arreter()
		return "Vagues arrêtées."
	if arguments[0].to_lower() == "pillage":
		var etals := get_tree().get_first_node_in_group("etals_pilles")
		return etals.bruler_le_plus_proche(_joueur.global_position) if etals != null else "Ici, aucun étal ne brûle."
	if arguments[0].to_lower() == "seule":
		return _faire_venir_seule()
	if arguments[0].is_valid_int() and int(arguments[0]) > 0:
		lancer(int(arguments[0]))
		return "Vagues lancées à la vague %d." % numero
	return "Usage : /vague, /vague 10, /vague seule, /vague pillage, /vague stop"


# Celle qui viendrait à son heure (vague_seule.gd), avec ses signes ; la vraie garde la sienne.
func _faire_venir_seule() -> String:
	var horloge := get_tree().get_first_node_in_group("horloge_du_monde")
	if horloge == null:
		return "Ici, aucune vague ne vient seule."
	var refus: String = horloge.appeler("vagues")
	return refus if refus != "" else "Une vague s'annonce. Regarde l'horizon autour du château : elle est là dans %d s." % roundi(horloge.dans("vagues"))


# Le terminal de test est un autre système : sans lui, rien à déclarer.
func _declarer_commandes() -> void:
	if not ResourceLoader.exists(Commandes):
		return
	var table: GDScript = load(Commandes)
	table.ajouter("vague", "vagues de squelettes (N : commencer à la vague N, seule : une vague qui s'annonce puis marche sur le château, pillage : l'étal le plus proche brûle, stop : arrêter)", commande)


func _noter(valeur: int) -> void:
	get_node("/root/Joueur").vague = valeur
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		RetourAuSpawn.quand_sombre(self, _arreter_la_serie)


# Une vague venue seule n'attend pas le héros, ni ne s'en va parce qu'il est tombé.
func _arreter_la_serie() -> void:
	if not seule:
		arreter()


# Remplit _a_creer et _rapides pour la vague [param n].
func _composer(n: int) -> void:
	var reglages := Catalogue.reglages_vagues()
	var renforts := Renforts.de_la_vague(n)
	var nombre := Renforts.petits(
		int(reglages["premiere_vague"]) + (n - 1) * int(reglages["par_vague"]), renforts)
	var lents: Array = Renforts.reglages().get("petits", reglages["ennemis"])
	var composition: Array = []
	var rapides := 0
	if n >= int(reglages["vague_des_rapides"]):
		rapides = roundi(nombre * float(reglages["part_rapides"]))
	var tireurs := 0
	if n >= int(reglages["vague_des_tireurs"]):
		tireurs = roundi(nombre * float(reglages["part_tireurs"]))
	var marques: Array[bool] = []
	for i in nombre:
		var rapide := i % 3 == 1 and rapides > 0
		if rapide:
			rapides -= 1
		marques.append(rapide)
		if i % 3 == 2 and tireurs > 0:
			tireurs -= 1
			composition.append(reglages["ennemi_tireur"])
		else:
			composition.append(reglages["ennemi_rapide"] if rapide else lents[i % lents.size()])
	composition.append_array(renforts)
	marques.resize(composition.size())  # un renfort garde la vitesse de sa fiche
	var prevue := composition.duplicate()
	_arrivees.clear()
	vague_preparee.emit(n, composition)
	_rapides.clear()
	_a_creer.clear()
	for i in composition.size():
		_a_creer.append(String(composition[i]))
		# Un remplaçant garde la vitesse de sa fiche.
		_rapides.append(i < prevue.size() and composition[i] == prevue[i] and marques[i])
		_precharger(_a_creer[i])


func _demarrer_la_vague() -> void:
	_tours = Renforts.tours(numero)
	_composer(numero)
	_duree = 0.0
	_peu_depuis = 0.0
	_nombre = _a_creer.size()
	get_node("/root/Debug").noter("vagues", "vague %d lancée : %d ennemis" % [numero, _nombre])
	_annoncer("VAGUE %d" % numero)
	var gain := gain_en_plus(numero)
	if gain > 0.0:
		get_node("/root/Debug").noter("vagues", "vague %d : +%d %% d'expérience et de butin" % [numero, roundi(gain * 100.0)])
	if Renforts.actifs():
		var noms := {}
		for id: String in _a_creer:
			noms[id] = noms.get(id, 0) + 1
		get_node("/root/Debug").noter("vagues", "vague %d solide : %s" % [numero, ", ".join(
			noms.keys().map(func(id: String) -> String: return "%d %s" % [noms[id], id]))])
	vague_commencee.emit(numero)


func _precharger(id_pnj: String) -> void:
	if _prechargees.has(id_pnj):
		return
	_prechargees[id_pnj] = true
	var donnees := Catalogue.obtenir_pnj(id_pnj)
	for objet in [donnees] + donnees.get("equipement", []):
		var chemin: String = objet.get("modele", "")
		if chemin != "":
			_ressources.append(load(chemin))


func _physics_process(delta: float) -> void:
	_retirer_les_cadavres(delta)
	if not en_cours():
		return
	if _suite_dans > 0.0:
		_suite_dans -= delta
		if _suite_dans <= 0.0:
			_demarrer_la_vague()
		return
	_duree += delta
	_vivants = _vivants.filter(func(e): return is_instance_valid(e) and e.est_vivant())
	_suivre_les_derniers(delta)
	if _tours != null:
		_tours.avancer(delta)
	_faire_entrer(delta)
	if restants() == 0 and _retenues.is_empty():
		_finir_la_vague()


# Il en reste peu, depuis un moment : l'un d'eux est peut-être arrêté derrière un mur, et la vague ne
# finit pas sans lui. Chacun a sa flèche au bord de l'écran, et son point au bord de la minimap.
func _suivre_les_derniers(delta: float) -> void:
	var peu: bool = _fleches != null and restants() == _vivants.size() and _vivants.size() <= int(_fleches._fiche["nombre"])
	var avant := _peu_depuis
	_peu_depuis = _peu_depuis + delta if peu else 0.0
	for ennemi: Node in _derniers():
		ennemi.add_to_group("derniers_de_vague")
	if avant < DERNIERS_APRES_S and _peu_depuis >= DERNIERS_APRES_S and not _vivants.is_empty():
		get_node("/root/Debug").noter("vagues", "vague %d : les derniers sont montrés : %s" % [numero, ", ".join(
			_vivants.map(func(e: Node3D) -> String: return "%s en %s" % [e.id_pnj, e.global_position.snappedf(0.1)]))])


func _derniers() -> Array:
	return _vivants if en_cours() and _peu_depuis >= DERNIERS_APRES_S else []


func _faire_entrer(delta: float) -> void:
	var reglages := Catalogue.reglages_vagues()
	# Un par image : pas d'à-coup. Au-delà du maximum, les suivants attendent.
	if seule:
		if not _gardees.is_empty() and _vivants.size() < int(reglages["maximum_vivants"]):
			_faire_entrer_une_fiche()
		return
	if not _a_creer.is_empty() and _vivants.size() < int(reglages["maximum_vivants"]):
		_creer_le_suivant()
	_placement -= delta
	if _placement <= 0.0:
		_placement = 0.2
		_ramener_les_perdus()


func _finir_la_vague() -> void:
	var reglages := Catalogue.reglages_vagues()
	var finie := numero
	var personnage: Personnage = get_node("/root/Joueur").personnage
	get_node("/root/Debug").annoncer_soin(personnage, "soin_entre_vagues")
	personnage.modifier_pv(int(reglages["soin_entre_vagues"]))
	get_node("/root/Debug").noter("vagues", "vague %d finie en %d s : %d ennemis" % [finie, roundi(_duree), _nombre])
	vague_finie.emit(finie)
	if numero != finie:  # un abonné a arrêté ou relancé
		return
	if seule or _sans_suite:
		numero = 0
		if _sans_suite:
			_noter(0)
		seule = false
		_sans_suite = false
		return
	numero += 1
	_noter(numero)
	_suite_dans = float(reglages["delai_vagues"])
	_annoncer("Vague %d vaincue" % finie)


func _creer_le_suivant() -> void:
	var arrivee: Dictionary = _arrivees.get(_a_creer[0], Renforts.arrivee(numero, _a_creer[0]))
	if arrivee.get("arrivee", "") == "meteorite" and _faire_tomber(_a_creer[0], arrivee.get("ou", [])):
		_a_creer.pop_front()
		_rapides.pop_front()
		return
	var loin := float(arrivee.get("loin_m", 0.0))
	var lieu = _lieu_d_un_gros(loin) if loin > 0.0 else _lieu_libre(_echecs < 30)
	if lieu == null:
		_echecs += 1
		if loin > 0.0 and _echecs >= ESSAIS_D_UN_GROS:
			_renoncer_au_gros(arrivee.get("sinon", []))
		return
	_echecs = 0
	var ennemi := _placer(_a_creer.pop_front(), lieu, _rapides.pop_front(), loin)
	# Le héros dans l'enceinte : il naît devant la porte, et vient le chercher par elle.
	# Fermée, son chemin bute dessus : il la frappe jusqu'à ce qu'elle cède (ennemi.gd).
	var porte := Naissance.vers_la_porte(get_tree(), _joueur.global_position)
	get_node("/root/Debug").noter("vagues", "vague %d : %s naît en %s, à %.0f m du héros, %s" % [numero, ennemi.id_pnj,
		Vector3(lieu).snappedf(0.1), Vector3(lieu).distance_to(_joueur.global_position),
		"hors de sa vue" + (", dehors : le héros est dans l'enceinte, il passe par %s, %s" % [porte["porte"],
			"ouverte" if porte["ouverte"] else "fermée, il la frappera"] if not porte.is_empty() else "")])


# Le héros est dans une cour ou une forêt : le gros ne vient pas, et les petits dont il
# prenait la place reviennent.
func _renoncer_au_gros(remplacants: Array) -> void:
	_echecs = 0
	var id_pnj: String = _a_creer.pop_front()
	_rapides.pop_front()
	for id: String in remplacants:
		_a_creer.append(id)
		_rapides.append(false)
		_precharger(id)
	_nombre += remplacants.size() - 1
	get_node("/root/Debug").noter("vagues", "vague %d : pas de place pour %s, %d petits à la place" % [
		numero, id_pnj, remplacants.size()])


## Il sortira du cratère d'une météorite ; d'ici là, la vague ne peut pas finir. Faux :
## pas de météorites sur cette carte, ou aucune place, il viendra à pied.
func _faire_tomber(id_pnj: String, ou: Array, fiche := {}) -> bool:
	var ciel := get_tree().get_first_node_in_group("meteorites")
	if ciel == null:
		return false
	var point: Variant = ciel.point_pres_de(_joueur) if ou.is_empty() else ciel.point_parmi(ou, _chutes.size())
	if point == null:
		return false
	var cle := StringName("meteorite_%d" % _chutes.size())
	retenir_fin(cle)
	if not fiche.is_empty():
		_en_chute[cle] = fiche
	_chutes.append(ciel.faire_venir(point, func(cratere: Vector3) -> Node3D:
		liberer_fin(cle)
		var ennemi := _placer(id_pnj, cratere, false)
		if _en_chute.erase(cle):
			ennemi_venu.emit(ennemi)
		return ennemi))
	return true


func _placer(id_pnj: String, lieu: Vector3, rapide: bool, loin := 0.0) -> Node3D:
	var ennemi := Apparition.creer(id_pnj)
	ennemi.position = lieu
	if loin > 0.0:  # lent à tourner, il arrive déjà face au joueur
		ennemi.set_meta("loin_m", loin)
		var vers := _joueur.global_position - lieu
		ennemi.rotation.y = atan2(vers.x, vers.z)
	ennemi.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	ennemi.set_meta("origine", "vague %d" % numero)  # fichier de partie
	add_child(ennemi)
	ennemi.renforcer(renfort("vie_par_vague", numero), renfort("degats_par_vague", numero))
	_regler(ennemi)
	for archer: Node in ennemi.equipage if "equipage" in ennemi else []:  # elephant.gd
		_regler(archer)
	# Une vague vient chercher le joueur, et ne rentre nulle part.
	ennemi.distance_detection = 10000.0
	ennemi.distance_abandon = 0.0
	ennemi.set_meta("rapide", rapide)
	if rapide:
		ennemi.vitesse *= float(Catalogue.reglages_vagues()["facteur_rapide"])
	ennemi.mort.connect(_sur_mort.bind(ennemi))
	ennemi.butin_pris.connect(_sur_butin_pris.bind(ennemi))
	_vivants.append(ennemi)
	return ennemi


# Ce qu'une vague change au coup et au gain de chacun.
func _regler(ennemi: Node) -> void:
	if RegleDegats.reference_active():
		ennemi.part_du_coup = float(Catalogue.reglages_vagues()["part_du_coup"])
	var solides := Renforts.reglages()
	ennemi.part_du_coup = float(solides.get("part_du_coup", ennemi.part_du_coup))
	ennemi.part_du_gros_coup = float(solides.get("part_du_gros_coup", 1.0))
	ennemi.tours = _tours
	ennemi.gain_en_plus = gain_en_plus(numero)


## Un point au sol, sans mur entre lui et le joueur, et hors de la vue de la
## caméra si [param cache]. null s'il n'a rien trouvé cette fois.
func _lieu_libre(cache: bool) -> Variant:
	var ici := _ou_arriver()
	var distance_voulue := float(Catalogue.reglages_vagues()["distance_arrivee"])
	var espace := get_world_3d().direct_space_state
	var camera := get_viewport().get_camera_3d()
	var sauvegarde := get_node("/root/Sauvegarde")
	# Une carte avec une enceinte : jamais sous les yeux du joueur, même après trente échecs.
	cache = cache or Naissance.enceinte().has_area()
	# Près de l'escalier, il faut chercher plus loin que d'habitude.
	var pres := _distance_escalier(ici) < degagement + distance_voulue
	var pas := (degagement + 5.0) / 15.0 if pres else -0.3
	for essai in 16:
		var angle := randf() * TAU
		var distance := distance_voulue + randf_range(-1.0, 2.0) + essai * pas
		var ou := ici + Vector3(sin(angle), 0.0, cos(angle)) * distance
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			ou + HAUT * 3.0, ou + HAUT * -3.0, 1))
		if sol.is_empty() or absf(sol.position.y - ici.y) > 1.5:
			continue
		var point: Vector3 = sol.position + HAUT * 0.05
		if _distance_escalier(point) < degagement or Naissance.dans_l_enceinte(point):
			continue
		if cache and Naissance.sous_les_yeux(camera, point, _joueur.global_position):
			continue
		var vue := PhysicsRayQueryParameters3D.create(ici + HAUT, point + HAUT, 1, [_joueur.get_rid()])
		if espace.intersect_ray(vue).is_empty() and sauvegarde.position_valide(_joueur, point):
			return point
	return null


## La place d'un gros, à [param loin] mètres environ : au sec, dégagée, et rien de haut
## ni de creux entre elle et le joueur. null s'il n'a rien trouvé cette fois.
func _lieu_d_un_gros(loin: float) -> Variant:
	var ici := _ou_arriver()
	for essai in 4:  # chacun coûte plus cher qu'une place de petit
		var point := ici + Vector3.FORWARD.rotated(HAUT, randf() * TAU) * loin * randf_range(0.8, 1.2)
		if _distance_escalier(point) >= degagement and Naissance.refus(get_viewport(), point, _joueur.global_position, TAILLE_D_UN_GROS) == "" and PlaceDeCombat.libre(self, point) \
				and PlaceDeCombat.accessible(self, point, ici):
			point.y = PlaceDeCombat.terrain(self, point + HAUT * 4.0) + 0.05
			return point
	return null


# Autour du héros ; devant la porte s'il est dans un bâtiment où les ennemis entrent, ou
# dehors, devant celle du château, s'il est dans l'enceinte.
func _ou_arriver() -> Vector3:
	var porte := Naissance.vers_la_porte(get_tree(), _joueur.global_position)
	if not porte.is_empty():
		return porte["depart"]
	var batiment := _batiment_du_heros()
	return batiment.devant() if batiment != null and batiment.get("ennemis_entrent") == true else _joueur.global_position


func _batiment_du_heros() -> Node3D:
	for batiment: Node3D in get_tree().get_nodes_in_group("batiments_ouverts"):
		if batiment.porte(_joueur.global_position):
			return batiment
	return null


# INF sans escalier sur la carte, ou quand la règle est éteinte.
func _distance_escalier(point: Vector3) -> float:
	var iles := get_tree().get_first_node_in_group("iles_volantes")
	return iles.distance_escalier(point) if degagement > 0.0 and iles != null else INF


# Semé, ou coincé derrière un mur : il revient, sinon la vague ne finirait jamais.
func _ramener_les_perdus() -> void:
	var reglages := Catalogue.reglages_vagues()
	var iles := get_tree().get_first_node_in_group("iles_volantes")
	# Joueur perché : ils rentrent d'eux-mêmes, on ne les ramène pas sous lui.
	if degagement > 0.0 and iles != null and iles.porte(_joueur.global_position):
		return
	var batiment := _batiment_du_heros()
	if batiment != null and batiment.get("ennemis_entrent") != true:
		return
	# Le héros dans l'enceinte : ils passent par la porte, on ne les pose pas à côté de lui.
	if Naissance.dans_l_enceinte(_joueur.global_position):
		return
	var ici := _ou_arriver()
	var semee := float(reglages["distance_semee"]) + degagement
	var espace := get_world_3d().direct_space_state
	for ennemi in _vivants:
		if batiment != null and batiment.porte(ennemi.global_position):
			continue  # il monte : ni semé, ni coincé
		var vue := PhysicsRayQueryParameters3D.create(_joueur.global_position + HAUT,
			ennemi.global_position + HAUT, 1, [_joueur.get_rid(), ennemi.get_rid()])
		var cache: float = 0.0 if espace.intersect_ray(vue).is_empty() \
			else float(ennemi.get_meta("cache", 0.0)) + 0.2
		var loin: float = ennemi.get_meta("loin_m", 0.0)  # 0 : un petit
		if loin > 0.0 and ennemi.has_method("occupe") and ennemi.occupe():
			continue
		var patience := float(reglages["delai_retour"]) * (PATIENCE_D_UN_GROS if loin > 0.0 else 1.0)
		if cache > patience and batiment == null \
				or ennemi.global_position.distance_to(ici) > semee + loin:
			var lieu = _lieu_d_un_gros(loin) if loin > 0.0 else _lieu_libre(true)
			if lieu != null:
				get_node("/root/Debug").noter("vagues", "vague %d : %s ramené en %s, hors de la vue du héros (%s)" % [numero,
					ennemi.id_pnj, Vector3(lieu).snappedf(0.1), "semé" if cache <= patience else "caché trop longtemps"])
				ennemi.global_position = lieu
				ennemi.reset_physics_interpolation()
				cache = 0.0
		ennemi.set_meta("cache", cache)


func _sur_mort(ennemi: Node) -> void:
	_vivants.erase(ennemi)
	_cadavres[ennemi] = ennemi.duree_cadavre


func _sur_butin_pris(ennemi: Node) -> void:
	if _cadavres.has(ennemi):
		_cadavres[ennemi] = minf(_cadavres[ennemi], ennemi.duree_cadavre)


func _retirer_les_cadavres(delta: float) -> void:
	for corps in _cadavres.keys():
		_cadavres[corps] -= delta
		if _cadavres[corps] <= 0.0:
			_cadavres.erase(corps)
			if is_instance_valid(corps):
				_retirer(corps)


func _retirer(ennemi: Node) -> void:
	if CorpsAuSol.garde(ennemi):
		return  # un corps à fouiller : corps_au_sol.gd s'en occupe
	ennemi.remove_from_group("ennemis")
	ennemi.queue_free()


func _retirer_les_ennemis() -> void:
	for ennemi in _vivants + _cadavres.keys():
		if is_instance_valid(ennemi):
			_retirer(ennemi)
	_cadavres.clear()
	_oublier_ceux_qui_viennent()


func _oublier_ceux_qui_viennent() -> void:
	for chute in _chutes:
		if is_instance_valid(chute):
			chute.queue_free()
	_chutes.clear()
	_vivants.clear()
	_a_creer.clear()
	_gardees.clear()
	_en_chute.clear()
	_rapides.clear()
	_retenues.clear()
	_echecs = 0


func _preparer_annonce() -> void:
	var couche := CanvasLayer.new()
	couche.layer = 5
	add_child(couche)
	_titre = Label.new()
	_titre.add_theme_font_size_override("font_size", 64)
	_titre.add_theme_constant_override("outline_size", 12)
	_titre.add_theme_color_override("font_outline_color", Color.BLACK)
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_titre.anchor_right = 1.0
	_titre.anchor_top = 0.18
	_titre.anchor_bottom = 0.18
	_titre.visible = false
	_titre.add_to_group("sous_les_barres_boss")  # barre_boss.gd le tient dessous
	couche.add_child(_titre)


func _annoncer(mots: String) -> void:
	_titre.text = mots
	_titre.visible = true
	_titre.modulate.a = 1.0
	var fondu := _titre.create_tween()
	fondu.tween_interval(1.5)
	fondu.tween_property(_titre, "modulate:a", 0.0, 0.6)
