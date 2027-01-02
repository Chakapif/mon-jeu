extends "res://scripts/vagues.gd"
## =============================================================================
## vagues_chateau.gd — Les vagues de Luthien : tenir la porte du château
## =============================================================================
## Système « assauts » (Jeanzantest), à la place de vagues.gd : même nœud, mêmes
## signaux, donc /vague et le combat du lac (evenement_manche.gd) marchent pareil.
##
## Une vague part quand on l'accepte auprès de Luthien (quête « quete_vagues »), jamais
## toute seule. Un coin ouvert (epreuves.gd) fait partir la suivante sans elle, une fois
## son temps écoulé. Ses paquets marchent vers la porte ; dans la cour, ils abîment le château,
## foncent vers elle, puis frappent le donjon (siege_du_donjon.gd). Où en est la partie : Joueur.assaut (assaut.gd). La force des
## coups : danger_des_vagues.gd. Chiffres : assauts.json.

## Ce qu'il y a à faire a changé (suivi_quetes.gd).
signal change

const Assaut := preload("res://scripts/assaut.gd")
const GardienDeVague := preload("res://scripts/gardien_de_vague.gd")
const Herse := preload("res://scripts/herse.gd")
const Siege := preload("res://scripts/siege_du_donjon.gd")
const DonjonAbime := preload("res://scripts/donjon_abime.gd")
const FouleDansLaCour := preload("res://scripts/foule_dans_la_cour.gd")
const Danger := preload("res://scripts/danger_des_vagues.gd")
const Marche := preload("res://scripts/marche_foule.gd")
const GardiensRealistes := preload("res://scripts/gardiens_realistes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const BordDeVieBasse := preload("res://scripts/bord_de_vie_basse.gd")
const CoupDeBrute := preload("res://scripts/coup_de_brute.gd")
const TirDeVague := preload("res://scripts/tir_de_vague.gd")
const CoupDeFoule := preload("res://scripts/coup_de_foule.gd")
const FouleQuiPresse := preload("res://scripts/foule_qui_presse.gd")
const FouleSignes := preload("res://scripts/foule_signes.gd")
const Fleches := preload("res://scripts/fleches_des_derniers.gd")
const SortieDeTerre := preload("res://scripts/sortie_de_terre.gd")
const EcranBilan := preload("res://scripts/ecran_bilan.gd")
const CadreDeDialogue := preload("res://scripts/cadre_de_dialogue.gd")
const CommandeRestart := preload("res://scripts/commande_restart.gd")
const Epreuves := preload("res://scripts/epreuves.gd")
const DevantLaHerse := preload("res://scripts/devant_la_herse.gd")
const Calques := preload("res://scripts/calques.gd")
const RECORD := "record_vagues"
const TROPHEE := "cethiel_battu"
const INTRODUCTION := "quete_premiers_os"
const CHUTE := "chute du château"
const CHUTE_LUE_S := 2.2  # le temps de lire pourquoi, avant l'écran de fin
const VOLS := 3
const ACIER := Color("#5B8DB8")
const RYTHME_S := 0.25
const FUITE_M_S := 8.0
const FUITE_S := [7.0, 10.0]  # au plus tôt, au plus tard : ils ont disparu
const SOUS_LE_SOL := -3.0
const AVANT_LA_MASSE_S := 0.18
const APRES_LA_MASSE_S := 0.5

## Une carte où la foule s'entasse sur ce qu'on défend la pose avant la première vague
## (mines/manches.gd) : (ennemi, points, rang de la porte, têtu, côté) -> sa marche. Alors
## personne ne cherche Luthien : sa récompense n'est jamais perdue. Vide : le château.
var marche_de := Callable()

var _assaut: Assaut
var _epreuves: Epreuves  # null si les coins de la carte sont éteints
var _quetes: GestionnaireQuetes
var _navigation: Node
var _paquets: Array[Dictionary] = []
var _sorties: Array[SortieDeTerre] = []  # annoncés au sol, pas encore là
var _depuis := 0.0       # secondes depuis l'alerte
var _total := 0
var _abattus := 0
var _places := {}        # ennemi qui frappe -> secondes avant de rendre sa place
var _tirs := {}          # tireur qui vise ou vient de tirer -> pareil
var _avant_le_tir := 0.0
var _avant_le_suivant := 0.0  # secondes avant qu'un autre puisse frapper
var _rythme := 0.0
var _foule: FouleQuiPresse    # null sans le système « foule_qui_presse »
var _signes: FouleSignes      # ce qu'on en voit et entend, null aussi
var _barre: BarreBoss
var _luthien: Node3D
var _sous_titre: Label
var _reparation: Tween  # la barre du château remonte, après une vague
var _quittee := {}       # la foule d'une partie rouverte, avant d'être remise en place
var _a_remettre := []
var _attente := 0.0      # secondes avant qu'elle reparte
var _suite_dite := ""    # la dernière ligne montrée pendant le combat du lac
var _dit_pour := ""      # la situation pour laquelle la phrase de Luthien est tirée
var _ecran: EcranBilan
var _bilan := {}         # la partie qui vient de finir, avant que tout soit perdu
var _ancien_record := {} # celui d'avant cette partie, pour l'écran de fin
var _avant_l_ecran := -1.0  # secondes avant qu'il s'ouvre, -1 : rien de prévu
var _fuyards: Array[Node3D] = []  # voir faire_fuir(), déjà comptés comme abattus


func _ready() -> void:
	var joueur := get_node("/root/Joueur")
	_assaut = joueur.assaut
	_quetes = joueur.quetes
	super()
	_navigation = Navigation.pour(self)
	_placer_luthien()
	_barre = BarreBoss.new()
	_barre.name = "BarreChateau"
	_barre.colorer(ACIER)
	_barre.d_un_boss = false
	add_child(_barre)
	Herse.poser(self, _assaut)
	Siege.poser(self, _assaut, _luthien)
	DonjonAbime.poser(self, _assaut)
	add_child(FouleDansLaCour.new(_barre, dans_la_cour))
	add_child(BordDeVieBasse.new())
	add_child(CoupDeFoule.new(_assaut, _en_ultime))
	if Catalogue.systeme_actif("foule_qui_presse"):
		_foule = FouleQuiPresse.new(self, _joueur)
		add_child(_foule)
		_signes = FouleSignes.new(_foule, self, _joueur)
		add_child(_signes)
	add_child(Fleches.new(_a_montrer, _joueur))
	if Catalogue.systeme_actif("commande_restart"):
		add_child(CommandeRestart.new(self))
	if Epreuves.actif():
		_epreuves = Epreuves.new(self, _assaut)
		add_child(_epreuves)
		_epreuves.change.connect(change.emit)
		_epreuves.alerte.connect(func(_rang: int) -> void: partir_seule())
	_quetes.change.connect(_sur_quetes)
	_quetes.ennemi_tue.connect(func(_famille: String) -> void: _assaut.tues += 1)
	_assaut.change.connect(_montrer_le_chateau)
	get_node("/root/Sauvegarde").partie_finie.connect(_sur_partie_finie)
	_sur_quetes()


# Partie rouverte en pleine vague : la même vague continue, chacun à sa place, avec sa vie.
# Quitter ne sauve de rien. Une foule illisible : la vague reprend depuis son début.
func _reprendre() -> void:
	get_node("/root/Joueur").vague = 0
	if Catalogue.obtenir_quete(INTRODUCTION).is_empty():
		_quetes.abandonner(INTRODUCTION)  # acceptée avant le réveil, elle ne se rendrait plus
	if _quetes.situation(Assaut.QUETE) != "en_cours":
		_assaut.foule = {}
		return
	_quittee = _foule_lisible(_assaut.foule)
	numero = _assaut.prochaine
	_suite_dans = 0.01


# Ce qui est écrit pour la vague en cours, {} si quoi que ce soit cloche.
func _foule_lisible(lue: Dictionary) -> Dictionary:
	var groupes := Assaut.composition(_assaut.prochaine, _assaut.graine_de_la_partie())
	if groupes.is_empty() or lue.get("vague") != _assaut.prochaine or lue.get("groupes") != groupes.size() or not lue.get("partis") is Array \
			or not lue.get("vivants") is Array or not (lue.get("temps_s") is float or lue.get("temps_s") is int):
		return {}
	var nombre := func(v) -> bool: return (v is float or v is int) and is_finite(float(v))
	if not lue["partis"].all(func(p) -> bool: return nombre.call(p) and p >= 0 and p < groupes.size()):
		return {}
	if not lue["vivants"].all(func(v) -> bool: return v is Array and v.size() in [5, 6] and v[0] is String \
			and v.slice(1).all(nombre) and v[1] >= 0 and v[1] < groupes.size() and v[0] in _sortes_de(groupes[int(v[1])])):
		return {}
	return lue


# --- Une vague --------------------------------------------------------------------

func lancer(depart := 1) -> void:
	_retirer_les_ennemis()
	numero = maxi(depart, 1)
	if _epreuves != null:
		_epreuves.avancer_a_l_alerte()
	# Au deuxième pas de calcul : le dialogue est refermé, et le lac a fini d'apprendre
	# l'arrêt de la vague d'avant. Plus tôt, Cethiel serait battu sans combat.
	_suite_dans = 1.5 * get_physics_process_delta_time()


## La vague suivante part sans Luthien : le temps d'un coin est écoulé. Son cadeau pour la
## vague d'avant, pas encore donné, attend le retour du héros. Faux si rien n'est parti.
func partir_seule() -> bool:
	if en_cours() or _assaut.gagnee or not _bilan.is_empty():
		return false
	if _quetes.situation(Assaut.QUETE) == "a_rendre":
		if _assaut.atteinte:
			_assaut.atteinte = false  # elle s'était cachée : rien pour cette vague
		else:
			_assaut.cadeaux_dus = mini(_assaut.cadeaux_dus + 1, Assaut.CADEAUX_MAX)
		_quetes.abandonner(Assaut.QUETE)  # accepter() refuse une quête à rendre
	var dialogue := get_node("../Dialogue")
	if dialogue.est_ouvert() and dialogue._interlocuteur == _luthien:
		dialogue.fermer()  # elle proposait encore cette vague, ou de rendre la précédente
	return _quetes.accepter(Assaut.QUETE)  # _sur_quetes() la lance


func arreter() -> void:
	super()
	if _quetes.situation(Assaut.QUETE) == "en_cours":
		_quetes.abandonner(Assaut.QUETE)
	_au_calme()


# Le héros vient de tomber : le bilan et le record se notent tout de suite, avant que la
# partie soit perdue. L'écran attend qu'il soit au sol, et la carte se recharge quand on
# le ferme. Fermer le jeu devant l'écran y mène aussi : la partie neuve est déjà écrite.
func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	if pv > 0 or not _bilan.is_empty():
		return
	_faire_le_bilan(false)
	_avant_l_ecran = Catalogue.reglage("mort_au_sol_s")
	_joueur.get_node("RetourAuSpawn").retenir(true)
	RetourAuSpawn.quand_sombre(self, _tout_recommence)
	_faire_danser.call_deferred()  # après oublier_joueur(), qui les renverrait marcher


# RetourAuSpawn apprend parfois la mort avant ce nœud. Une partie gagnée finit sans
# mourir : son bilan est déjà fait. Abandonnée (/restart), son record compte, sans écran.
func _sur_partie_finie() -> void:
	if not get_node("/root/Joueur").personnage.est_vivant():
		_sur_pv_joueur(0, 0)
	elif not _assaut.gagnee:
		_garder_le_record(_bilan_de_la_partie(false))


# Jusqu'au noir, où ils disparaissent tous. Ceux de la carte dansent aussi.
func _faire_danser() -> void:
	var fiche: Dictionary = Assaut.reglages()["plaisirs"]["danse"]
	if not fiche["actif"] or _bilan.is_empty() or not is_inside_tree():
		return
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi.has_method("feter") and ennemi.donnees.get("famille", "") == "squelette" \
				and ennemi.global_position.distance_to(_joueur.global_position) <= float(fiche["rayon_m"]):
			ennemi.feter()


func _process(delta: float) -> void:
	if _avant_l_ecran < 0.0:
		return
	_avant_l_ecran -= delta
	# Un écran de carte ouvert passe d'abord. Les cartes dues, elles, attendent la touche.
	var choix := get_parent().get_node_or_null("EcranChoix")
	if _avant_l_ecran < 0.0 and choix != null and choix.est_ouvert():
		_avant_l_ecran = 0.0
	elif _avant_l_ecran < 0.0:
		_montrer_l_ecran()


func _montrer_l_ecran() -> void:
	_titre.visible = false
	_ecran = EcranBilan.new()
	add_child(_ecran)
	_ecran.montrer(_bilan, _ancien_record, _moquerie(_bilan), _sur_ecran_ferme.bind(_bilan["victoire"]))


func _sur_ecran_ferme(victoire: bool) -> void:
	_ecran.queue_free()
	_ecran = null
	if victoire:
		_bilan = {}
	else:
		_joueur.get_node("RetourAuSpawn").retenir(false)


# Au noir, sans le système « tout_perdu_a_la_mort » : avec lui, la carte se recharge.
# Niveaux, cartes et équipement partent par retour_au_spawn.gd, le reste est gardé.
func _tout_recommence() -> void:
	arreter()
	_nouvelle_partie()
	_bilan = {}


func _nouvelle_partie() -> void:
	_assaut.nouvelle_partie()
	_assaut.attendre_le_reveil()
	_fermer_le_coin()
	get_node("/root/Joueur").recompenses_dues = 0
	_quetes.abandonner(Assaut.QUETE)
	if Assaut.reglages()["introduction"]:
		_quetes.abandonner(INTRODUCTION)
	# À la fin de l'image : les niveaux et l'équipement sont alors perdus.
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if bulle != null:
		bulle.remettre_a_la_force.call_deferred()
	var reveil := get_parent().get_node_or_null("Reveil")
	if reveil != null:
		reveil.reposer.call_deferred()
	_noter(0)


func _fermer_le_coin() -> void:
	if _epreuves != null:
		_epreuves.fermer()


func restants() -> int:
	return _vivants.size() + _sorties.size() + _a_remettre.size() + _paquets.reduce(func(somme: int, p: Dictionary) -> int: return somme + p["a_creer"].size(), 0)


# La partie est dans Joueur.assaut : le numéro de série de la carte d'essai ne sert pas.
func _noter(_valeur: int) -> void:
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _demarrer_la_vague() -> void:
	_depuis = 0.0
	_abattus = 0
	_places.clear()
	_tirs.clear()
	_paquets.clear()
	_a_remettre.clear()
	var groupes := Assaut.composition(numero, _assaut.graine_de_la_partie())
	for groupe in groupes:
		var a_creer: Array[String] = []
		for id: String in groupe["ennemis"]:
			_precharger(_fiche_de(id))
			if _est_chasseur(id):
				_preparer_ses_chemins(id)
			for i in int(groupe["ennemis"][id]):
				a_creer.append(id)
		a_creer.shuffle()
		_paquets.append({"points": _points_de(groupe["route"]), "apres_s": float(groupe["apres_s"]), "recul_m": float(groupe.get("recul_m", 0.0)),
			"a_creer": a_creer, "taille": a_creer.size(), "parti": false, "membres": [], "sortes": _sortes_de(groupe)})
	_total = restants()
	_nombre = _total
	_duree = 0.0
	if not _quittee.is_empty():
		_remettre_la_foule()
		return
	vague_preparee.emit(numero, [])
	_annoncer(Assaut.mot("titre") % numero)
	_sous_titre.text = Assaut.mot("arrivent") % Assaut.d_ou(groupes) if not groupes.is_empty() else ""
	get_node("/root/Sons").jouer(Assaut.reglages()["sons"]["alerte"])
	vague_commencee.emit(numero)
	_montrer_le_chateau()
	change.emit()


# Ceux qu'on peut trouver dans ce groupe : les siens, et l'équipage de ses éléphants, une
# fois à terre.
func _sortes_de(groupe: Dictionary) -> Array:
	var sortes: Array = groupe["ennemis"].keys()
	for id: String in groupe["ennemis"]:
		var equipage: Dictionary = Catalogue.obtenir_pnj(_fiche_de(id)).get("elephant", {}).get("equipage", {})
		if not equipage.is_empty() and equipage["pnj"] not in sortes:
			sortes.append(equipage["pnj"])
	return sortes


func _remettre_la_foule() -> void:
	_depuis = float(_quittee["temps_s"])
	for i in _quittee["partis"]:
		_paquets[int(i)]["parti"] = true
		_paquets[int(i)]["a_creer"].clear()
	_a_remettre = _quittee["vivants"].duplicate(true)
	_quittee = {}
	_attente = float(Assaut.reglages()["reprise_s"])
	_abattus = maxi(_total - restants(), 0)
	_annoncer(Assaut.mot("titre") % numero)
	_sous_titre.text = Assaut.mot("reprise")
	_montrer_le_chateau()
	change.emit()


# De quoi reprendre : écrit avec chaque sauvegarde (Joueur.assaut).
func _noter_la_foule() -> void:
	if not _a_remettre.is_empty() or _attente > 0.0:
		return  # pas encore tous remis : ce qui est écrit reste bon
	var vivants := []
	for i in _paquets.size():
		for ennemi in _paquets[i]["membres"]:
			if is_instance_valid(ennemi) and ennemi.est_vivant():
				vivants.append(_a_garder(ennemi.get_meta("sorte"), i, ennemi.global_position, float(ennemi.personnage.obtenir_pv()) / ennemi.pv_max))
		# Un paquet se crée en quelques images : quitter à ce moment-là n'en perd aucun.
		if _paquets[i]["parti"]:
			for id in _paquets[i]["a_creer"]:
				vivants.append(_a_garder(id, i, _place_de_depart(_paquets[i]["points"], _paquets[i]["recul_m"], 0.0), 1.0))
	for sortie in _sorties:
		vivants.append(_a_garder(sortie.sorte, _paquets.find(sortie.paquet), sortie.global_position, 1.0))
	_assaut.foule = {"vague": numero, "groupes": _paquets.size(), "temps_s": _depuis, "vivants": vivants,
		"partis": range(_paquets.size()).filter(func(i: int) -> bool: return _paquets[i]["parti"])}


# La hauteur est en dernier : elle manque aux parties écrites avant le 30/12/2026.
func _a_garder(sorte: String, paquet: int, ou: Vector3, part_de_vie: float) -> Array:
	return [sorte, paquet, snappedf(ou.x, 0.01), snappedf(ou.z, 0.01), snappedf(part_de_vie, 0.001), snappedf(ou.y, 0.01)]


# Le sol sous ses pieds, et non le premier vu du ciel : au pied du donjon, ce serait son
# rebord. Sans hauteur, on la cherche depuis le bas de la cour.
func _place_gardee(garde: Array) -> Vector3:
	var ou := Vector3(garde[2], garde[5] if garde.size() > 5 else 0.0, garde[3])
	if garde.size() <= 5:
		ou = _navigation.au_plus_pres(ou if Assaut.dans_la_cour(ou) else _au_sol(ou))
	return _au_sol(ou, 1.0) + HAUT * 0.05


# Remis en place un par image, puis immobiles quelques secondes : le temps de se repérer.
func _faire_attendre(delta: float) -> bool:
	if not _a_remettre.is_empty():
		var garde: Array = _a_remettre.pop_front()
		_creer(_paquets[int(garde[1])], garde)
		return true
	if _attente <= 0.0:
		return false
	_attente -= delta
	for ennemi in _vivants:
		ennemi.set_physics_process(_attente <= 0.0)
	return _attente > 0.0


func _faire_entrer(delta: float) -> void:
	if not _navigation.est_prete():
		return
	if _faire_attendre(delta):
		return
	_depuis += delta
	_assaut.temps_s += delta
	_rendre_les_places(delta)
	_faire_sortir(delta)
	for paquet in _paquets:
		if not paquet["parti"]:
			_faire_partir(paquet)
		if paquet["parti"] and not paquet["a_creer"].is_empty():
			_creer(paquet)
			break  # un par image : pas d'à-coup
	_rythme -= delta
	if _rythme <= 0.0:
		_rythme = RYTHME_S
		if _total == 0:
			_suivre_le_lac()
			return
		_paquets.map(_serrer)
		_degager_les_coinces()
		_noter_la_foule()
	_abimer_le_chateau(delta)


# Un paquet part entier ou pas du tout : un par un, ce ne serait plus une foule.
func _faire_partir(paquet: Dictionary) -> void:
	var reglages := Assaut.reglages()
	if _depuis < float(reglages["depart_s"]) + paquet["apres_s"] or not _navigation.est_prete():
		return
	var en_route := _vivants.size() + _sorties.size()
	if _epreuves != null:
		en_route += _epreuves.vivants()
	for autre in _paquets:
		if autre["parti"]:
			en_route += autre["a_creer"].size()
	if en_route + paquet["taille"] <= int(reglages["maximum_vivants"]):
		paquet["parti"] = true


func _finir_la_vague() -> void:
	if not _bilan.is_empty():
		return  # le héros est tombé avec le dernier : la vague n'est pas repoussée
	var finie := numero
	get_node("/root/Debug").noter("vagues", "vague %d repoussée en %d s, château %d %%, %s, niveau %d" % [finie,
		roundi(_depuis), roundi(_assaut.vie * 100.0), "récompense perdue" if _assaut.atteinte else "récompense",
		get_node("/root/Joueur").personnage.obtenir_niveau()])
	vague_finie.emit(finie)
	if numero != finie:
		return
	numero = 0
	_au_calme()
	_annoncer(Assaut.mot("repoussee") % finie)
	_sous_titre.text = ""
	var vie_avant := _assaut.vie
	var cethiel: bool = Assaut.boss_de(finie).get("genre", "") == "cethiel"
	if cethiel:
		_garder_le_trophee()
	_assaut.reussir()
	_quetes.avancer(Assaut.QUETE)
	if _assaut.gagnee:
		_faire_le_bilan(true)
		_avant_l_ecran = 2.0
	serie_arretee.emit(finie)  # après vague_finie : il remet le combat du lac à zéro
	if _assaut.vie > vie_avant:
		_montrer_la_reparation(vie_avant)
	if cethiel and not _assaut.gagnee:
		_sous_titre.text = "Cethiel est vaincu. Luthien a déjà compté les suivants."
	if _epreuves != null and not _assaut.gagnee:
		_epreuves.ouvrir(finie)
	_noter(0)


func _au_calme() -> void:
	_oublier_les_sorties()
	_paquets.clear()
	_places.clear()
	_tirs.clear()
	_a_remettre.clear()
	_assaut.foule = {}
	_montrer_luthien(true)
	_montrer_le_chateau()
	change.emit()


func _retirer_les_ennemis() -> void:
	super()
	_oublier_les_sorties()
	_paquets.clear()
	for fuyard in _fuyards.duplicate():
		_disparaitre(fuyard)
	_fuyards.clear()


# --- La fuite ---------------------------------------------------------------------

## Ceux qui restent repartent d'où ils viennent et ne frappent plus. Ils comptent tout de
## suite comme abattus, et ceux qui n'étaient pas encore là ne viendront pas : restants() est
## à zéro, la vague finit si rien ne la retient.
func faire_fuir() -> void:
	for paquet in _paquets:
		for ennemi in paquet["membres"]:
			if ennemi in _vivants and ennemi.est_vivant():
				_mettre_en_fuite(ennemi, paquet["points"])
		paquet["a_creer"].clear()
		paquet["parti"] = true
	_a_remettre.clear()
	_attente = 0.0
	_vivants.clear()
	_places.clear()
	_tirs.clear()
	_abattus = _total
	if en_cours():
		_noter_la_foule()
	change.emit()


func _mettre_en_fuite(ennemi: CharacterBody3D, points: PackedVector3Array) -> void:
	var retour := points.duplicate()
	retour.reverse()
	if ennemi.coup_leve != null:
		ennemi.coup_leve.baisser()
	ennemi.marche = Fuite.new(ennemi, retour, retour.size(), true, ennemi.marche.decalage * 0.3)
	ennemi.marche.chasseur = true  # au bout de sa route, il attend au lieu de frapper
	ennemi.marche.pas_a_lui = FUITE_M_S
	ennemi.marche.reprendre_au_plus_pres()
	ennemi.peut_frapper = func(_ennemi: Node3D) -> bool: return false
	# La herse ne l'arrête plus. Le nœud reste : sans lui, elle en poserait un autre.
	var geste := ennemi.get_node_or_null(DevantLaHerse.NOM)
	if geste == null:
		geste = Node.new()
		geste.name = DevantLaHerse.NOM
		ennemi.add_child(geste)
	ennemi.gestes.erase(geste)
	ennemi.collision_mask &= ~Calques.HERSE
	ennemi.set_physics_process(true)
	_fuyards.append(ennemi)
	var fin := ennemi.create_tween()
	fin.tween_interval(randf_range(FUITE_S[0], FUITE_S[1]))
	fin.tween_callback(_disparaitre.bind(ennemi))


# Tué en route, il reste par terre comme les autres : on peut le fouiller.
func _disparaitre(fuyard: Node3D) -> void:
	_fuyards.erase(fuyard)
	if is_instance_valid(fuyard) and fuyard.est_vivant():
		_retirer(fuyard)


## Une route à l'envers, que le héros n'interrompt pas.
class Fuite extends "res://scripts/marche_foule.gd":
	func doit_marcher(_heros: Node3D, delta: float) -> bool:
		return super(null, delta)

	func frappe() -> void:
		pass


# --- Un ennemi --------------------------------------------------------------------

# L'identifiant du catalogue : un spécial est bâti sur un ennemi ordinaire.
func _fiche_de(id: String) -> String:
	return Assaut.reglages()["speciaux"].get(id, {}).get("base", id)


# [param garde] : celui d'une partie quittée (_a_garder).
# [param sortie] : la tache rouge d'où il sort.
func _creer(paquet: Dictionary, garde := [], sortie: SortieDeTerre = null) -> void:
	var id: String = sortie.sorte if sortie != null else garde[0] if not garde.is_empty() else paquet["a_creer"].pop_front()
	if sortie == null and garde.is_empty() and _sort_de_terre(id):
		_annoncer_une_sortie(paquet, id)
		return
	var rang: int = paquet["membres"].size()
	var place := _place_dans_le_groupe(rang)
	if _est_chasseur(id):
		place.y = 0.0  # il lui faut toute la largeur de la route
	var ennemi := GardienDeVague.creer(id) if GardienDeVague.en_est_un(id) else Apparition.creer(_fiche_de(id))
	ennemi.part_de_recompense = Assaut.part_de_recompense(numero)
	if sortie != null:
		ennemi.position = sortie.global_position
	elif garde.is_empty():
		ennemi.position = _place_de_depart(paquet["points"], paquet["recul_m"] + place.x, place.y)
	else:
		ennemi.position = _place_gardee(garde)
	ennemi.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	ennemi.set_meta("origine", "vague %d" % numero)  # fichier de partie
	add_child(ennemi)
	_mettre_en_marche(ennemi, id, paquet["points"], place.y)
	var special: Dictionary = Assaut.reglages()["speciaux"].get(id, {})
	if GardienDeVague.en_est_un(id):
		ennemi.preparer(numero)
	elif special.is_empty():
		ennemi.renforcer(Assaut.vie_de(numero), 1.0)
	else:
		_rendre_special(ennemi, special)
	_enroler(ennemi, id)
	if "equipage" in ennemi:
		ennemi.equipage.map(_regler_a_bord)
	if _foule != null and "peut_charger" in ennemi:
		ennemi.peut_charger = _foule.laisse_lever_une_masse
	paquet["membres"].append(ennemi)
	if sortie != null and ennemi.has_method("sortir"):
		ennemi.sortir()
	if not garde.is_empty():
		ennemi.personnage.definir_pv(clampi(roundi(ennemi.pv_max * float(garde[4])), 1, ennemi.pv_max))
		ennemi.set_physics_process(false)


func _mettre_en_marche(ennemi: CharacterBody3D, id: String, points: PackedVector3Array, cote: float) -> void:
	ennemi.distance_abandon = 0.0
	var tetu: bool = Assaut.reglages()["speciaux"].get(id, {}).get("tetu", id in Assaut.reglages()["tetus"])
	var porte: int = points.size() - 1 - Assaut.reglages()["porte"].size()
	if _est_chasseur(id):
		points = _route_d_un_chasseur(points, porte)
		porte = points.size()
	ennemi.marche = marche_de.call(ennemi, points, porte, tetu, cote) if marche_de.is_valid() \
		else Marche.new(ennemi, points, porte, tetu, cote)
	ennemi.marche.course = ennemi.vitesse
	ennemi.marche.chasseur = _est_chasseur(id)
	if _est_chasseur(id) or _sort_de_terre(id):
		ennemi.marche.pas_a_lui = ennemi.vitesse  # loin de son groupe, il ne le presse pas
	if ennemi.id_pnj == Catalogue.reglages_vagues()["ennemi_rapide"]:
		ennemi.marche.course *= float(Catalogue.reglages_vagues()["facteur_rapide"])
	ennemi.marche.reprendre_au_plus_pres()


# Il fait partie de la vague : ses coups, son butin, et elle ne finit pas sans lui.
func _enroler(ennemi: CharacterBody3D, id: String) -> void:
	_regler_ses_coups(ennemi, id)
	if ennemi.attaque.get("effet") == "projectile":
		_meler_a_la_foule(ennemi)
	ennemi.mort.connect(_sur_mort.bind(ennemi))
	ennemi.butin_pris.connect(_sur_butin_pris.bind(ennemi))
	_vivants.append(ennemi)


func _regler_ses_coups(ennemi: CharacterBody3D, id: String) -> void:
	var special: Dictionary = Assaut.reglages()["speciaux"].get(id, {})
	var niveau: int = get_node("/root/Joueur").personnage.obtenir_niveau()
	ennemi.set_meta("coup", Danger.coup(numero, niveau, ennemi.donnees["degats"]) * float(special.get("degats", 1.0)))
	ennemi.raretes_du_butin = Assaut.raretes_du_butin(numero)
	ennemi.set_meta("special", not special.is_empty())
	ennemi.set_meta("sorte", id)
	ennemi.peut_frapper = _prendre_une_place
	ennemi.coup_final = _coup_final
	ennemi.coup_subi = _coup_subi


# Un archer dans la nacelle de son éléphant : la force, la part de récompense et les places
# de tir des autres tireurs. Sa monture bouge sans cesse : là-haut, pas de ligne jaune. La
# vague ne le compte qu'une fois à terre.
func _regler_a_bord(archer: CharacterBody3D) -> void:
	_regler_sa_recompense(archer)
	_regler_ses_coups(archer, archer.id_pnj)
	archer.peut_frapper = _prendre_un_tir
	archer.mort.connect(func() -> void: _cadavres[archer] = archer.duree_cadavre)  # abattu là-haut


func _regler_sa_recompense(archer: CharacterBody3D) -> void:
	archer.set_meta("origine", "vague %d" % numero)
	archer.part_de_recompense = Assaut.part_de_recompense(numero)
	archer.experience_donnee = roundi(archer.donnees["experience_donnee"] * archer.part_de_recompense)


## Un ennemi venu avec un autre : un archer descendu de son éléphant mort. Il se bat comme
## ceux de la vague. Sa vie est déjà réglée. La route de l'éléphant s'arrête loin de la
## porte : il prend celle d'un paquet.
func adopter(ennemi: Node3D, _monture: Node3D) -> void:
	var id: String = ennemi.id_pnj
	_regler_sa_recompense(ennemi)
	# Un paquet de sa sorte, pour qu'il soit écrit avec la foule d'une partie quittée.
	var siens := _paquets.filter(func(p: Dictionary) -> bool: return id in p["sortes"])
	var paquet: Dictionary = siens[0] if not siens.is_empty() else _paquets[0]
	_mettre_en_marche(ennemi, id, paquet["points"], 0.0)
	_enroler(ennemi, id)
	ennemi.marche.frappe()
	if not siens.is_empty():
		paquet["membres"].append(ennemi)
	_total += 1
	change.emit()


## Une foule marche sur le château, ou va reprendre sa marche. Faux contre Cethiel.
func a_une_foule() -> bool:
	return en_cours() and _suite_dans <= 0.0 and _total > 0


## Le gardien d'un coin (epreuves.gd) se joint à la foule, sans paquet : la vague ne finit plus
## sans lui. Il part à [param reste_m] de la porte, ou d'où il est si c'est négatif. Son corps
## et ses objets restent l'affaire d'epreuves.gd. Faux, et rien ne change, s'il n'y a pas de
## foule, ou si celle d'une partie rouverte n'est pas encore remise.
func accueillir(gardien: CharacterBody3D, route: String, reste_m: float) -> bool:
	if not a_une_foule() or not _a_remettre.is_empty():
		return false
	var points := _points_de(route)
	if reste_m >= 0.0:
		gardien.global_position = _sur_la_route(points, reste_m, 0.0)
		gardien.reset_physics_interpolation()
	_mettre_en_marche(gardien, gardien.id_pnj, points, 0.0)
	_vivants.append(gardien)
	gardien.mort.connect(func() -> void:
		_vivants.erase(gardien)
		_abattus += 1
		change.emit())
	_total += 1
	change.emit()
	return true


func _sort_de_terre(id: String) -> bool:
	return id in Assaut.reglages()["sorties"]["ennemis"]


# Il ne vient pas avec la foule : le sol rougit plus loin sur la route, puis il en sort.
func _annoncer_une_sortie(paquet: Dictionary, id: String) -> void:
	var fiche: Dictionary = Assaut.reglages()["sorties"]
	var sortie := SortieDeTerre.new(id, paquet, float(fiche["annonce_s"]))
	sortie.position = _sur_la_route(paquet["points"], float(fiche["avant_porte_m"]), 0.0)
	add_child(sortie)
	sortie.rougir(float(fiche["rayon_m"]))
	_sorties.append(sortie)


func _faire_sortir(delta: float) -> void:
	for sortie: SortieDeTerre in _sorties.duplicate():
		sortie.reste -= delta
		if sortie.reste <= 0.0:
			_sorties.erase(sortie)
			_creer(sortie.paquet, [], sortie)
			sortie.queue_free()


func _oublier_les_sorties() -> void:
	for sortie in _sorties:
		sortie.queue_free()
	_sorties.clear()


func _est_chasseur(id: String) -> bool:
	return id in Assaut.reglages()["chasseurs"]["ennemis"]


# Calculés dès l'alerte : à son arrivée, le jeu aurait un à-coup. Seul l'éléphant a ses
# propres chemins.
func _preparer_ses_chemins(id: String) -> void:
	var elephant: Dictionary = Catalogue.obtenir_pnj(_fiche_de(id))["elephant"]
	if elephant.is_empty():
		return
	var corps: Dictionary = elephant["corps"]
	Navigation.pour_un_gros(self, corps["rayon_m"], corps["hauteur_m"], PlaceDeCombat.NIVEAU_EAU)


# Trop gros pour la porte : sa route s'arrête à « arret_m » d'elle, la foule garde le passage.
func _route_d_un_chasseur(points: PackedVector3Array, porte: int) -> PackedVector3Array:
	var arret := float(Assaut.reglages()["chasseurs"]["arret_m"])
	var seuil := points[porte]
	var route := points.slice(0, porte)
	while route.size() > 1 and route[-1].distance_to(seuil) < arret:
		route.resize(route.size() - 1)
	if route.size() < porte:
		route.append(_au_sol(seuil + (route[-1] - seuil).normalized() * arret))
	return route


# Il avance avec les autres et tire de l'intérieur : sauter dans la foule le touche aussi.
func _meler_a_la_foule(tireur: CharacterBody3D) -> void:
	var fiche: Dictionary = Assaut.reglages()["tirs"]
	tireur.approche = float(fiche["approche_m"])
	tireur.coup_leve = TirDeVague.new(tireur, fiche)
	tireur.add_child(tireur.coup_leve)
	tireur.peut_frapper = _prendre_un_tir


func _rendre_special(ennemi: CharacterBody3D, special: Dictionary) -> void:
	ennemi.personnage.definir_nom(special["nom"])
	ennemi.renforcer(float(special["vie"]) * (1.0 + float(special["vie_par_vague"]) * (numero - 1))
		* pow(float(special.get("vie_x_au_saut", 1.0)), Assaut.paliers(numero)), 1.0)
	ennemi.inebranlable = special.get("inebranlable", false)
	ennemi.portee_attaque = float(special["portee"])
	ennemi.marche.pas_a_lui = float(special["allure"])
	ennemi.marche.course = float(special["allure"]) * 2.0
	var echelle := float(special["echelle"])
	ennemi.modele_racine.scale *= echelle  # sa fiche lui donne peut-être déjà une taille
	ennemi.modele_racine.position.y *= echelle
	# Une copie : la forme est commune à tous les squelettes.
	var forme: CapsuleShape3D = ennemi.collision.shape.duplicate()
	forme.radius *= 1.6  # il doit encore passer la porte
	forme.height *= echelle
	ennemi.collision.shape = forme
	ennemi.collision.position.y = forme.height / 2.0
	ennemi.rayon_corps = 0.5
	ennemi.get_node("BarreVie").position.y *= echelle
	ennemi.add_child(_halo(Color(special["halo"]), echelle))
	if special.has("coup"):
		ennemi.coup_leve = CoupDeBrute.new(ennemi, special["coup"])
		ennemi.add_child(ennemi.coup_leve)


# Un anneau de lumière au sol : on le reconnaît de loin dans la foule.
func _halo(couleur: Color, echelle: float) -> MeshInstance3D:
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	var anneau := TorusMesh.new()
	anneau.inner_radius = 0.62 * echelle
	anneau.outer_radius = 0.75 * echelle
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	anneau.material = matiere
	halo.mesh = anneau
	halo.scale.y = 0.15
	halo.position.y = 0.08
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return halo


## Son coup, au moment de l'impact : jamais plus qu'une part de la vie du héros.
func _coup_final(ennemi: CharacterBody3D) -> int:
	var heros: Personnage = get_node("/root/Joueur").personnage
	return Danger.coup_recu(ennemi.get_meta("coup"), heros.reduction_armure(), heros.obtenir_pv_max(), ennemi.get_meta("special"), numero)


# Os ensorcelés, sur une carte qui les a (« os_ensorceles » dans ses assauts) : un gros coup
# ne suffit plus, sauf pendant un coup ultime.
func _coup_subi(ennemi: CharacterBody3D, montant: int) -> int:
	var fiche: Dictionary = Assaut.reglages().get("os_ensorceles", {})
	if fiche.is_empty() or numero < int(fiche["des_la_vague"]) or ennemi.get_meta("special") or _en_ultime():
		return montant
	return mini(montant, ceili(ennemi.pv_max * float(fiche["part_max_d_un_coup"])))


func _en_ultime() -> bool:
	var pouvoirs = _joueur.get_node("CombatJoueur").pouvoirs
	return pouvoirs != null and pouvoirs.ultimes.en_cours() != ""


## Avec « foule_qui_presse », tous ceux qui le touchent frappent, chacun à son rythme et
## jamais deux au même instant. Autour de l'instant où une masse retombe sur le héros,
## personne : il a le temps de comprendre et de sortir.
func _prendre_une_place(ennemi: Node3D) -> bool:
	if _foule == null:
		return _prendre_une_place_comptee(ennemi)
	if ennemi.coup_leve != null:
		return _foule.laisse_lever_une_masse() and _hache_retombe_dans() == INF
	if _avant_le_suivant > 0.0 or not _foule.laisse_frapper() or _avec_la_masse(ennemi.delai_impact):
		return false
	_avant_le_suivant = _foule.espacement()
	return true


# Une masse qui tombe ailleurs, sur la porte par exemple, ne retient personne.
func _avec_la_masse(touche_dans: float) -> bool:
	return _vivants.any(func(ennemi: Node3D) -> bool:
		if not ennemi.coup_leve is CoupDeBrute or not ennemi.coup_leve.leve() or not ennemi.coup_leve.touche(_joueur.global_position):
			return false
		var apres: float = touche_dans - ennemi.coup_leve.retombe_dans()
		return apres > -AVANT_LA_MASSE_S and apres < APRES_LA_MASSE_S)


## Quelques-uns frappent à la fois, les autres attendent leur tour derrière. Et jamais
## deux au même instant : ensemble, ils prendraient un quart de sa vie d'un coup.
## La Brute n'attend pas son tour, les plus anciens d'une foule le lui prendraient toujours :
## une seule à la fois lève sa hache, et personne d'autre ne touche quand elle retombe.
func _prendre_une_place_comptee(ennemi: Node3D) -> bool:
	if ennemi.coup_leve != null:
		return _hache_retombe_dans() == INF
	var attaquants := Danger.attaquants(numero)
	var ecart := Danger.CADENCE / attaquants * 0.9
	if _avant_le_suivant > 0.0 or not _places.has(ennemi) and _places.size() >= attaquants \
			or absf(_hache_retombe_dans() - ennemi.delai_impact) < ecart:
		return false
	_places[ennemi] = ennemi.cadence_attaque
	_avant_le_suivant = ecart
	return true


## Les tireurs ont leurs places à eux. Celui qui n'a pas la voie libre laisse son tour, et
## aucun tir n'arrive avec la hache d'une Brute.
func _prendre_un_tir(tireur: Node3D) -> bool:
	var a_la_fois := Danger.tirs_a_la_fois()
	var vise: Node = tireur.coup_leve  # null dans une nacelle : il tire sans viser
	var touche_dans: float = vise.touche_dans() if vise != null else tireur.delai_impact \
		+ tireur.global_position.distance_to(_joueur.global_position) / float(tireur.attaque["vitesse_projectile"])
	if _foule != null and (not _foule.laisse_frapper() or _avec_la_masse(touche_dans)):
		return false
	if _avant_le_tir > 0.0 or _tirs.size() >= a_la_fois \
			or absf(_hache_retombe_dans() - touche_dans) < Danger.CADENCE / Danger.attaquants(numero) \
			or vise != null and not vise.degage():
		return false
	_tirs[tireur] = tireur.cadence_attaque
	_places[tireur] = Danger.CADENCE  # un tir compte comme un coup : la foule ne fait pas plus mal
	_avant_le_tir = tireur.cadence_attaque / a_la_fois * 0.9
	return true


# Secondes avant le coup de la Brute qui a levé sa hache, INF si aucune.
func _hache_retombe_dans() -> float:
	for ennemi in _vivants:
		if ennemi.coup_leve is CoupDeBrute and ennemi.coup_leve.leve():
			return ennemi.coup_leve.retombe_dans()
	return INF


func _rendre_les_places(delta: float) -> void:
	_avant_le_suivant -= delta
	_avant_le_tir -= delta
	for places: Dictionary in [_places, _tirs]:
		for ennemi in places.keys():
			places[ennemi] -= delta
			if places[ennemi] <= 0.0 or not is_instance_valid(ennemi) or not ennemi.est_vivant():
				places.erase(ennemi)


func _sur_mort(ennemi: Node) -> void:
	super(ennemi)
	if ennemi in _fuyards:
		_fuyards.erase(ennemi)  # déjà compté
		return
	_abattus += 1
	change.emit()


# Les derniers, une fois tous les paquets partis.
func _a_montrer() -> Array:
	return _vivants if en_cours() and restants() == _vivants.size() else []


# --- La route ---------------------------------------------------------------------

# La route, les trois points de la porte, puis le but dans la cour.
func _points_de(route: String) -> PackedVector3Array:
	var points := PackedVector3Array()
	var reglages := Assaut.reglages()
	for point in reglages["routes"][route]["points"] + reglages["porte"] + [reglages["luthien"]["place"]]:
		points.append(_au_sol(Vector3(point[0], 0.0, point[1])))
	return points


func _au_sol(point: Vector3, de_haut := 40.0) -> Vector3:
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + HAUT * de_haut, point + HAUT * -20.0, 1, [_joueur.get_rid()]))
	return touche.position if not touche.is_empty() else point


# En arrière du premier rang, en mètres (x), et dans la largeur de la route, de -1 à 1 (y).
func _place_dans_le_groupe(rang: int) -> Vector2:
	var reglages: Dictionary = Assaut.reglages()["groupes"]
	var par_rang := int(reglages["par_rang"])
	return Vector2(rang / par_rang * float(reglages["ecart_rangs_m"]), rang % par_rang * 2.0 / (par_rang - 1) - 1.0)


# À « depart_m » de la porte le long de la route, plus loin de [param recul], décalé de
# [param cote] (de -1 à 1 : marche_foule.gd), et toujours sur un point où l'on peut marcher.
func _place_de_depart(points: PackedVector3Array, recul: float, cote: float) -> Vector3:
	var departs: Array = Assaut.reglages()["depart_m"]
	return _sur_la_route(points, float(departs[mini(numero, departs.size()) - 1]) + recul, cote)


# À [param reste] mètres de la porte.
func _sur_la_route(points: PackedVector3Array, reste: float, cote: float) -> Vector3:
	for i in range(points.size() - 1 - Assaut.reglages()["porte"].size(), 0, -1):
		var troncon := points[i - 1] - points[i]
		if reste <= troncon.length() or i == 1:
			var sens := troncon.normalized()
			var ou := points[i] + sens * minf(reste, troncon.length()) + HAUT.cross(sens).normalized() * cote * float(Assaut.reglages()["marche"]["largeur"]) / 2.0
			return _navigation.au_plus_pres(_au_sol(ou)) + HAUT * 0.05
		reste -= troncon.length()
	return points[0]


# Celui de tête ralentit, celui de queue se presse. Côte à côte, ils gardent leurs distances.
func _serrer(paquet: Dictionary) -> void:
	var marcheurs: Array = paquet["membres"].filter(func(e) -> bool:
		return is_instance_valid(e) and e.est_vivant() and not e.marche.en_poursuite() and e.marche.pas_a_lui == 0.0)
	if marcheurs.is_empty():
		return
	var restes := marcheurs.map(func(e: Node) -> float: return e.marche.restant())
	var moyenne: float = restes.reduce(func(somme: float, r: float) -> float: return somme + r, 0.0) / restes.size()
	var ecart := float(Marche.reglages()["ecart_du_groupe_m"])
	for i in marcheurs.size():
		marcheurs[i].marche.cadence = 0.7 if restes[i] < moyenne - ecart else 1.25 if restes[i] > moyenne + ecart else 1.0
		marcheurs[i].marche.ecart = _s_eloigner(marcheurs[i], marcheurs)


func _s_eloigner(marcheur: Node3D, groupe: Array) -> Vector3:
	if marcheur.marche.a_la_porte():
		return Vector3.ZERO
	var voulu := float(Marche.reglages()["entre_voisins_m"])
	var poussee := Vector3.ZERO
	for voisin: Node3D in groupe:
		var de := marcheur.global_position - voisin.global_position
		de.y = 0.0
		if voisin != marcheur and de.length() < voulu:
			poussee += de.normalized() * (1.0 - de.length() / voulu)
	return poussee.limit_length(1.0) * marcheur.marche.allure()


# Coincé ou tombé sous le sol : il réapparaît plus loin sur sa route, hors de la vue si
# possible. Sans cela, la vague ne finirait jamais.
func _degager_les_coinces() -> void:
	var limite := float(Marche.reglages()["coince_s"])
	var camera := get_viewport().get_camera_3d()
	for ennemi in _vivants:
		var tombe: bool = ennemi.global_position.y < SOUS_LE_SOL
		if not tombe and ennemi.marche.coince < limite:
			continue
		var vu := camera != null and camera.is_position_in_frustum(ennemi.global_position + HAUT)
		if tombe or not vu or ennemi.marche.coince > limite * 2.0:
			ennemi.global_position = _navigation.au_plus_pres(ennemi.marche.sauter_un_point()) + HAUT * 0.05
			ennemi.reset_physics_interpolation()


# --- La cour, le château, Luthien ---------------------------------------------------

func _placer_luthien() -> void:
	_luthien = get_node_or_null("../" + String(Assaut.reglages()["luthien"]["noeud"]))
	if _luthien == null:
		return
	var place: Array = Assaut.reglages()["luthien"]["place"]
	_luthien.global_position = _au_sol(Vector3(place[0], 0.0, place[1]))
	var porte: Array = Assaut.reglages()["porte"][-1]
	_luthien.tourner_vers(Vector3(porte[0], 0.0, porte[1]))
	_luthien.reset_physics_interpolation()
	add_child(CadreDeDialogue.new(get_node("../Dialogue"), _luthien, _joueur.camera_rig))


# Cachée dans la cave : ni parole, ni clic, ni corps qui gêne.
func _montrer_luthien(visible_: bool) -> void:
	if _luthien == null or _luthien.visible == visible_:
		return
	_luthien.visible = visible_
	_luthien.process_mode = Node.PROCESS_MODE_INHERIT if visible_ else Node.PROCESS_MODE_DISABLED
	if visible_:
		_luthien.add_to_group("pnj_amicaux")
	else:
		_luthien.remove_from_group("pnj_amicaux")


## Ceux de la vague qui sont dans la cour. Un chasseur n'abîme pas le château.
func dans_la_cour() -> Array:
	return _vivants.filter(func(e: Node3D) -> bool:
		return e.est_vivant() and not e.marche.chasseur and Assaut.dans_la_cour(e.global_position))


## Ce qu'ils pèsent pour le château : un gardien compte pour plusieurs.
func dedans() -> int:
	return dans_la_cour().reduce(func(somme: int, e: Node3D) -> int: return somme + int(e.get_meta("poids", 1)), 0)


func _abimer_le_chateau(delta: float) -> void:
	var entres := dedans()
	if entres == 0 or not get_node("/root/Joueur").personnage.est_vivant():
		return
	if not _luthien_atteinte() and not has_meta("entres"):
		set_meta("entres", true)
		_dire(Assaut.mot("entres"), Color(1.0, 0.5, 0.4))
		get_node("/root/Sons").jouer(Assaut.reglages()["sons"]["alerte"])
	if _assaut.abimer(delta, entres):
		# Un seul chemin pour perdre : le héros tombe avec le château.
		get_node("/root/Debug").annoncer_attaque("château", CHUTE)
		_joueur.get_node("CombatJoueur").tuer(true, CHUTE)
		_dire_la_chute()


# Rien n'a frappé le héros : l'écran dit tout de suite pourquoi il tombe.
func _dire_la_chute() -> void:
	_annoncer(Assaut.mot("tombe"))
	_sous_titre.text = Assaut.mot("partie_finie")
	if _avant_l_ecran >= 0.0:
		_avant_l_ecran = CHUTE_LUE_S


func _luthien_atteinte() -> bool:
	if _assaut.atteinte or _luthien == null or marche_de.is_valid():
		return _assaut.atteinte
	var pres := float(Assaut.reglages()["luthien"]["atteinte_m"])
	if not _vivants.any(func(e: Node3D) -> bool:
			return not e.marche.en_poursuite() and e.global_position.distance_to(_luthien.global_position) <= pres):
		return false
	_assaut.atteinte = true
	_montrer_luthien(false)
	_dire(Assaut.mot("cachee"), Color(1.0, 0.5, 0.4))
	return true


func _montrer_le_chateau() -> void:
	if _barre == null:
		return
	if _reparation != null:
		_reparation.kill()
		_reparation = null
	var de_vie := int(Assaut.reglages()["chateau"]["vie"])
	_barre.definir(Assaut.mot("chateau"), de_vie)
	_barre.actualiser(ceili(_assaut.vie * de_vie))
	_barre.visible = en_cours() and _total > 0
	if not en_cours():
		remove_meta("entres")


# Sa barre reste quelques secondes après la vague, le temps de la voir remonter.
func _montrer_la_reparation(avant: float) -> void:
	_sous_titre.text = "« %s »" % Assaut.phrase("repare", {"vie": roundi(_assaut.vie * 100.0)})
	_barre.visible = true
	var points := float(Assaut.reglages()["chateau"]["vie"])
	var remplir := func(part: float) -> void: _barre.actualiser(roundi(part * points))
	remplir.call(avant)
	_reparation = create_tween()
	_reparation.tween_method(remplir, avant, _assaut.vie, 1.5).set_delay(0.5)
	_reparation.tween_interval(2.5)
	_reparation.tween_callback(_montrer_le_chateau)


func _dire(texte: String, couleur := Color.WHITE) -> void:
	var messages := get_parent().get_node_or_null("ButinJoueur")
	if messages != null:
		messages.message(texte, couleur)


# --- Le bilan ---------------------------------------------------------------------------

func _faire_le_bilan(victoire: bool) -> void:
	_bilan = _bilan_de_la_partie(victoire)
	_ancien_record = _record()
	_garder_le_record(_bilan)


func _bilan_de_la_partie(victoire: bool) -> Dictionary:
	var rayon := float(Assaut.reglages()["fin"]["rayon_foule_m"])
	var autour := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and e.est_vivant() and e.get("ne_perd_jamais_de_vie") != true \
				and e.global_position.distance_to(_joueur.global_position) <= rayon).size()
	var cause: String = _joueur.get_node("CombatJoueur").derniere_attaque
	var genre := genre_de_la_cause(cause, autour)
	if genre == "gardien" and _garde_un_coin(cause):
		genre = "mini_boss"
	var bilan := {"victoire": victoire, "vague": _assaut.vague_atteinte(numero), "tues": _assaut.tues,
		"temps_s": _assaut.temps_s, "cause": cause, "genre": genre, "autour": autour,
		"essai": _assaut.essai, "cethiel_battu": _assaut.cethiel_battu, "foule": _assaut.meilleure_foule}
	# Le château tombé tue le héros avec lui : la foule qui le tenait n'y est pour rien.
	if _signes != null and not victoire and bilan["genre"] != "chateau":
		bilan["phrase"] = _signes.cause(cause, autour)
	return bilan


## « chateau », « mur », « saut », « dragon », « gardien », « chute », « foule », « seul » ou "".
static func genre_de_la_cause(cause: String, autour: int) -> String:
	if cause == "":
		return ""
	if cause == CHUTE:
		return "chateau"
	if cause == "une chute":
		return "chute"
	if "mur de feu" in cause:
		return "mur"
	if cause.begins_with("le saut de"):
		return "saut"
	if "dragon" in cause.to_lower() or "Cethiel" in cause:
		return "dragon"
	var causes: Dictionary = Assaut.reglages()["fin"].get("causes", {})
	for mot: String in causes:
		if mot in cause.to_lower():
			return causes[mot]
	if cause in GardiensRealistes.noms(["gardien_ogre", "gardien_yeti", "gardien_elementaire", "gardien_geant"]):
		return "gardien"
	return "foule" if autour >= int(Assaut.reglages()["fin"]["foule_des"]) else "seul" if autour <= 1 else ""


# Ceux des îles et des vagues portent le même nom : le plus proche est celui qui a frappé.
func _garde_un_coin(nom: String) -> bool:
	var du_nom := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and "personnage" in e and e.personnage != null and e.personnage.obtenir_nom() == nom)
	du_nom.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(_joueur.global_position) < b.global_position.distance_to(_joueur.global_position))
	return not du_nom.is_empty() and du_nom[0] is Epreuves.GardienDEpreuve


func _moquerie(bilan: Dictionary) -> String:
	var valeurs := {"vague": bilan["vague"], "nombre": bilan["autour"]}
	if bilan["victoire"]:
		return Assaut.phrase("ecran_victoire", valeurs)
	if bilan["genre"] == "chateau":
		return Assaut.phrase("moqueries.chateau", valeurs)
	if bilan["vague"] < 1:
		return Assaut.phrase("moqueries.avant_la_premiere", valeurs)
	if not bilan["essai"] and Assaut.bat(bilan, _ancien_record):
		return Assaut.phrase("moqueries.record", valeurs)
	if bilan["genre"] != "" and randf() < 0.6:
		return Assaut.phrase("moqueries." + bilan["genre"], valeurs)
	var autres := ["toujours", "toujours"]
	if bilan["vague"] > 10:
		autres.append("apres_10")
	elif bilan["vague"] >= 3:
		autres.append("vague_3")
	if bilan["temps_s"] < float(Assaut.reglages()["fin"]["court_s"]):
		autres.append("court")
	return Assaut.phrase("moqueries." + autres.pick_random(), valeurs)


# Un record abîmé dans la sauvegarde ne vaut rien.
func _record() -> Dictionary:
	var lu = get_node("/root/Sauvegarde").compte.get(RECORD)
	if not lu is Dictionary or not ["vague", "tues", "temps_s"].all(func(cle: String) -> bool:
			return (lu.get(cle) is float or lu.get(cle) is int) and lu[cle] >= 0):
		return {}
	return {"victoire": lu.get("victoire") is bool and lu["victoire"], "vague": int(lu["vague"]), "tues": int(lu["tues"]),
		"temps_s": float(lu["temps_s"]), "foule": int(lu["foule"]) if lu.get("foule") is float or lu.get("foule") is int else 0}


func _garder_le_record(bilan: Dictionary) -> void:
	if bilan.is_empty() or bilan["essai"]:
		return
	var record := _record()
	if Assaut.bat(bilan, record):
		get_node("/root/Sauvegarde").compte[RECORD] = {"victoire": bilan["victoire"], "vague": bilan["vague"], "tues": bilan["tues"],
			"temps_s": bilan["temps_s"], "foule": maxi(bilan["foule"], record.get("foule", 0))}
	elif bilan["foule"] > int(record.get("foule", 0)):
		get_node("/root/Sauvegarde").compte[RECORD]["foule"] = bilan["foule"]


# La première victoire sur Cethiel laisse une trace.
func _garder_le_trophee() -> void:
	_assaut.cethiel_battu += 1
	var joueur := get_node("/root/Joueur")
	var lu = get_node("/root/Sauvegarde").compte.get(TROPHEE)
	var trophee: Dictionary = lu if lu is Dictionary and lu.get("premiere") is Dictionary else {"total": 0, "premiere": {
		"style": Styles.style_de(joueur.personnage.equipement), "niveau": joueur.personnage.obtenir_niveau(), "temps_s": _assaut.temps_s}}
	trophee["total"] = int(trophee.get("total", 0)) + 1
	get_node("/root/Sauvegarde").compte[TROPHEE] = trophee


# --- Ce que dit Luthien, ce qu'il faut faire ----------------------------------------

func _sur_quetes() -> void:
	var situation := _quetes.situation(Assaut.QUETE)
	if situation == "en_cours" and _assaut.gagnee:
		_repartir_de_zero.call_deferred()  # la partie gagnée recommence quand on le demande
	elif situation == "en_cours" and not en_cours():
		lancer(_assaut.prochaine)
	_faire_parler(situation)
	change.emit()


func _repartir_de_zero() -> void:
	if _assaut.gagnee:
		recommencer()


## Tout est perdu comme à la mort, sans mourir et sans écran de fin, à tout moment. Faux :
## la partie neuve n'a pas pu s'ouvrir, la carte reste et les vagues repartent de la première.
func recommencer() -> bool:
	if _joueur.get_node("RetourAuSpawn").perdre_comme_a_la_mort():
		return true
	if en_cours():
		arreter()
	_nouvelle_partie()
	var dialogue := get_parent().get_node_or_null("Dialogue")
	if dialogue != null:
		dialogue.fermer()
	return false


# La phrase est tirée une fois par situation, pas à chaque ouverture du dialogue.
func _faire_parler(situation: String) -> void:
	var pour := "%s %d %s %s %d" % [situation, _assaut.prochaine, _assaut.atteinte, _assaut.gagnee, _assaut.cadeaux_dus]
	if pour == _dit_pour:
		return
	_dit_pour = pour
	_quetes.textes_en_plus[Assaut.QUETE] = phrase_pour(situation)


func phrase_pour(situation: String) -> String:
	var n := _assaut.prochaine
	var graine := _assaut.graine_de_la_partie()
	var groupes := Assaut.composition(n, graine)
	var valeurs := {"vague": n, "route": Assaut.d_ou(groupes), "nombre": groupes.reduce(func(somme: int, g: Dictionary) -> int:
		return somme + g["ennemis"].values().reduce(func(s: int, k) -> int: return s + int(k), 0), 0)}
	match situation:
		"en_cours":
			return Assaut.phrase("pendant" if not groupes.is_empty() else "pendant_10", valeurs)
		"a_rendre":
			if _assaut.atteinte:
				return Assaut.phrase("trop_tard")
			if _assaut.cadeaux_dus > 0:
				return Assaut.phrase("cadeaux_gardes")
			var finie := n if _assaut.gagnee else n - 1
			var a_elle := Assaut.phrase("repoussee_%d" % finie)
			if a_elle != "":
				return a_elle
			if not _assaut.gagnee and Assaut.boss_de(finie).get("genre", "") == "cethiel":
				return Assaut.phrase("cethiel_battu")
			return Assaut.phrase("victoire") if _assaut.gagnee else Assaut.phrase_de_vague("repoussee", finie, graine)
	if _assaut.gagnee:
		return Assaut.phrase("nouvelle_partie")
	if n <= 10:
		var annonce := Assaut.phrase_de_vague("avant.%d" % n, n, graine, valeurs)
		if annonce != "":
			return annonce
	var boss: String = Assaut.boss_de(n).get("genre", "")
	for cle in ["sans_fin.%d" % n] if boss == "" else ["sans_fin.%s_%d" % [boss, n], "sans_fin." + boss]:
		var dite := Assaut.phrase(cle, valeurs)
		if dite != "":
			return dite
	return Assaut.phrase_de_vague("sans_fin.autres", n, graine, valeurs)


## Toujours une ligne pour guider (suivi_quetes.gd), et le coin ouvert.
func suivis() -> Array[Dictionary]:
	var liste := _suivis_de_la_vague()
	if _epreuves != null:
		liste.append_array(_epreuves.suivis())
	return liste


func _suivis_de_la_vague() -> Array[Dictionary]:
	if en_cours():
		if _total > 0:
			return [{"id": "vague", "titre": "Vague %d" % numero, "suite": "",
				"objectifs": [{"texte": "Gardiens et squelettes abattus" if Assaut.boss_de(numero).get("genre", "") == "gardiens" else "Squelettes abattus", "fait": _abattus, "total": _total}]}]
		return [{"id": "vague", "titre": "Vague %d" % numero, "suite": _suite_au_lac(), "objectifs": []}]
	if _assaut.reveil_a_faire():  # d'abord s'équiper, Luthien ensuite
		return [{"id": "reveil", "titre": "Avant le combat", "suite": "Choisis ton équipement : un seul, là où tu t'es réveillé", "objectifs": []}]
	if _quetes.quete_du_donneur("pnj_villageoise") in [INTRODUCTION, Assaut.QUETE] \
			and not _quetes.situation(INTRODUCTION) in ["en_cours", "a_rendre"] and _quetes.situation(Assaut.QUETE) == "a_donner":
		return [{"id": "vague", "titre": Assaut.mot("but"), "suite": Assaut.mot("ou_aller"), "objectifs": []}]
	return []


# Le combat du lac : Cethiel, les îles, puis le dragon vert posé au sommet. Sans le système
# « dragon_sur_l_ile » : un vol contre lui, trois fois ; sa vie se bloque à chaque vol, et
# sans le dire, on croit à une panne.
func _suite_au_lac() -> String:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	if evenement == null or int(evenement.memoire.etat.get("etape", 0)) < 2:
		return "Va au lac, au nord du château"
	var combat := _dragon_vert(evenement)
	var gardee: Array = combat.vie_gardee() if combat != null else []
	if gardee.is_empty():
		return "Le dragon vert est mort"
	if combat.ile != null:
		if evenement.memoire.etat.get("phase", "combat") != "montee":
			return "Bats Cethiel"
		return "Frappe le dragon vert, au sommet des îles" if combat.ile.pose() \
			else "Monte au sommet des îles : le dragon vert s'y posera"
	var vol := mini(int(gardee[1]) + 1, VOLS)
	if combat.en_vol_de_combat():
		if combat.cible.plancher > 0 and gardee[0] <= combat.cible.plancher:
			return "Sa vie est bloquée jusqu'au prochain vol. Redescends battre Cethiel."
		return "Vol %d sur %d : frappe le dragon vert" % [vol, VOLS]
	if evenement.memoire.etat.get("phase", "combat") == "montee":
		return "Monte aux îles. Tremplin du sommet : vol %d sur %d" % [vol, VOLS]
	return "Bats Cethiel (%d sur %d)" % [mini(int(evenement.memoire.etat.get("releves", 0)) + 1, VOLS), VOLS]


func _dragon_vert(evenement: Node) -> Node:
	var dragon: Node = evenement._acteur(evenement._cycle().get("dragon", "dragon_volant"))
	return dragon.get_node_or_null("Combat") if dragon != null else null


# Le combat du lac n'émet rien quand il avance : on regarde si la ligne a changé.
func _suivre_le_lac() -> void:
	var suite := _suite_au_lac()
	if suite == _suite_dite:
		return
	_suite_dite = suite
	change.emit()
	if suite.begins_with("Sa vie est bloquée"):
		var ciblage := _joueur.get_node_or_null("Ciblage")
		if ciblage != null:
			ciblage.message(suite, 4.0)


# --- Commandes et titres --------------------------------------------------------------

func _declarer_commandes() -> void:
	super()
	if not ResourceLoader.exists(Commandes):
		return
	var table: GDScript = load(Commandes)
	table.ajouter("vague", "vague de Luthien (N : la vague N, porte : la foule devant la porte, stop : arrêter)", commande)
	table.ajouter("chateau", "vie du château, de 1 à 100 : /chateau 10", _commande_chateau)
	table.ajouter("dragon", "le combat du dragon vert, tout de suite : Cethiel vaincu, juste avant le sommet", _commande_dragon)
	table.ajouter("fin", "montrer l'écran de fin, sans rien perdre : foule, seul, dragon, mur, gardien, mini_boss, chute, chateau, record, victoire", _commande_fin)


func _commande_chateau(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].is_valid_int() or int(arguments[0]) < 1 or int(arguments[0]) > 100:
		return load(Commandes).refuser("Usage : /chateau 10, de 1 à 100")
	_assaut.essai = true
	_assaut.vie = int(arguments[0]) / 100.0
	_montrer_le_chateau()
	return "Château à %d %%" % int(arguments[0])


func _commande_dragon(_arguments: PackedStringArray) -> String:
	commande(PackedStringArray(["10"]))
	_monter_au_dragon()
	return "Le dragon vert, au sommet des îles. Pour un vrai combat : /niveau 14 d'abord."


# La vague part quelques images plus tard, et les îles se construisent ensuite. Les
# gardiens sont battus aussi : tombé de l'île, on n'a qu'à courir pour remonter.
func _monter_au_dragon() -> void:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	await vague_commencee
	await get_tree().physics_frame
	evenement.passer_au_dragon()
	var iles: Node3D = evenement._acteur("iles")
	while not iles.presentes or not iles.is_visible_in_tree():
		await get_tree().physics_frame
	var gardiens: Node = iles.get_node("Gardiens")
	while not gardiens.en_garde:  # après une victoire, veiller() les remet d'abord en place
		await get_tree().physics_frame
	gardiens.tout_gagner()
	var pont: Array = iles.trajets[-1]
	_joueur.global_position = iles.to_global(pont[1].lerp(pont[2], 0.6)) + HAUT * 0.2
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


func _commande_fin(arguments: PackedStringArray) -> String:
	var genre := arguments[0].to_lower() if not arguments.is_empty() else "foule"
	var causes := {"foule": "Squelette guerrier", "seul": "Squelette guerrier", "dragon": "souffle de Cethiel", "mur": "mur de feu du dragon vert",
		"gardien": "Ogre des cimes", "mini_boss": "Ogre des cimes", "chute": "une chute", "chateau": CHUTE, "record": "Squelette guerrier", "victoire": ""}
	if not causes.has(genre):
		return load(Commandes).refuser("Usage : /fin foule, seul, dragon, mur, gardien, mini_boss, chute, chateau, record ou victoire")
	if _ecran != null or not _bilan.is_empty():
		return load(Commandes).refuser("Un écran est déjà là.")
	var autour := 9 if genre in ["foule", "record"] else 1 if genre == "seul" else 0
	var bilan := {"victoire": genre == "victoire", "vague": 10 if genre == "victoire" else 7, "tues": 84, "temps_s": 750.0,
		"cause": causes[genre], "genre": genre if genre != "record" else "foule", "autour": autour, "essai": genre != "record",
		"cethiel_battu": 1 if genre == "victoire" else 0, "foule": 15}
	_ecran = EcranBilan.new()
	add_child(_ecran)
	var ancien := {} if genre == "record" else _record()
	_ecran.montrer(bilan, ancien, Assaut.phrase("moqueries.record" if genre == "record" else "ecran_victoire" if genre == "victoire"
		else "moqueries." + genre, {"vague": 7, "nombre": autour}), func() -> void:
			_ecran.queue_free()
			_ecran = null)
	return "Exemple : rien n'est perdu ni gardé."


# La foule en cours, posée devant la porte : pour essayer l'entrée dans la cour.
func _mettre_a_la_porte() -> String:
	if _vivants.is_empty():
		return load(Commandes).refuser("Aucune foule en route : lance une vague, attends qu'elle parte.")
	_assaut.essai = true
	var porte: Array = Assaut.reglages()["porte"]
	var seuil := Vector3(porte[0][0], 0.0, porte[0][1])
	var dehors := (seuil - Vector3(porte[1][0], 0.0, porte[1][1])).normalized()
	for i in _vivants.size():
		var place := _place_dans_le_groupe(i)
		_vivants[i].global_position = _navigation.au_plus_pres(_au_sol(seuil + dehors * (3.0 + place.x) + HAUT.cross(dehors) * place.y * 3.0)) + HAUT * 0.05
		_vivants[i].reset_physics_interpolation()
		_vivants[i].marche.reprendre_au_plus_pres()
	return "%d squelettes devant la porte" % _vivants.size()


func commande(arguments: PackedStringArray) -> String:
	if not arguments.is_empty() and arguments[0].to_lower() == "stop":
		var rien := not en_cours() and (_epreuves == null or not _epreuves.ouverte())
		_fermer_le_coin()
		return load(Commandes).refuser(super(arguments)) if rien else super(arguments)
	if not arguments.is_empty() and arguments[0].to_lower() == "porte":
		return _mettre_a_la_porte()
	var voulue := int(arguments[0]) if not arguments.is_empty() and arguments[0].is_valid_int() else _assaut.prochaine if arguments.is_empty() else 0
	var derniere := Assaut.derniere() if Assaut.derniere() > 0 else 999
	if voulue < 1 or voulue > derniere:
		return load(Commandes).refuser("De 1 à %d" % derniere)
	_fermer_le_coin()
	_assaut.essai = true
	if en_cours():
		arreter()
	_assaut.prochaine = voulue
	_assaut.gagnee = false
	_quetes.passer(INTRODUCTION)
	_quetes.abandonner(Assaut.QUETE)
	_quetes.accepter(Assaut.QUETE)
	return "Vague %d" % voulue


func _preparer_annonce() -> void:
	super()
	_sous_titre = Label.new()
	_sous_titre.add_theme_font_size_override("font_size", 28)
	_sous_titre.add_theme_constant_override("outline_size", 8)
	_sous_titre.add_theme_color_override("font_outline_color", Color.BLACK)
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sous_titre.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)  # il suit le titre et son fondu
	_titre.add_child(_sous_titre)


func _annoncer(mots: String) -> void:
	_sous_titre.text = ""
	super(mots)
