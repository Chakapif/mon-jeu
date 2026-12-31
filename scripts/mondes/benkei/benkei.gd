extends Node3D
## =============================================================================
## benkei.gd — Le moine du pont : ses armes cassent, et l'on choisit la suivante
## =============================================================================
## Le combat du pont des mille sabres (pont_des_sabres.gd l'installe). Une statue de bronze, de
## dos, au milieu. Le héros monte sur le pont : elle se retourne et jette ses armes autour d'elle.
##
##   lance          le seul moment imposé : un grand cercle, puis un coup doré
##   choix, choix   son arme casse, il prend la plus proche : sabre, masse ou hache
##   sans défense   plus rien ne tient dans sa main : 8 secondes pour frapper
##   mains nues     il veut la millième arme, celle du héros
##
## Une famille d'armes cassée ne revient pas : aucun moment ne se refait. Une arme s'use quand
## il frappe dans le vide, et deux fois plus quand on pare son coup doré.
##
## Chaque attaque prévient par le sol (scenes/effets_zone/) : braise, il faut sortir ; or, il
## faut parer, ou s'écarter. Le combat est un essai (essai_benkei.gd) : rien n'est perdu ni
## gagné, et à 1 point de vie il recommence. Tout ce qui se règle est dans
## data/mondes/pont_des_sabres/benkei.json.
##
##     commencer("masse")     un moment seul : lance, sabre, masse, hache, sans_defense, mains_nues
##     commencer()            tout, depuis le réveil

signal attaque_commence(nom: String)
## [param touche] : le héros l'a prise ; [param paree] : au bouclier.
signal attaque_finie(nom: String, touche: bool, paree: bool)
signal change_de_moment(rang: int, arme: String)
signal arme_cassee(famille: String)
signal arme_volee
signal arme_rendue(pourquoi: String)
signal vaincu

enum Etat { STATUE, REVEIL, SEME, ECART, ANNONCE, ELAN, RUEE, REPRISE, DESARME, OUVERT, CHERCHE, RAMASSE, MORT }

const Corps := preload("res://scripts/mondes/benkei/corps_benkei.gd")
const Cible := preload("res://scripts/mondes/benkei/cible_benkei.gd")
const Essai := preload("res://scripts/mondes/benkei/essai_benkei.gd")
const ArmesPlantees := preload("res://scripts/mondes/benkei/armes_plantees.gd")
const ArmeVolee := preload("res://scripts/mondes/benkei/arme_volee.gd")
const Vague := preload("res://scripts/mondes/benkei/vague_de_planches.gd")
const HacheLancee := preload("res://scripts/mondes/benkei/hache_lancee.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const DONNEES := "res://scripts/bdd/data/mondes/pont_des_sabres/benkei.json"
const NOM_JOURNAL := "benkei"
const MONDE := "pont_des_sabres"   # son nom dans mondes.json
const MATIERE := "planches"        # sa ligne dans effets_zone.json
const MOMENTS := ["lance", "sabre", "masse", "hache", "sans_defense", "mains_nues"]
const LONG := 17.0                 # le pont, en demi-longueur et demi-largeur (m)
const LARGE := 2.42
const SOUS_LE_PONT := 1.2          # m sous les planches : il est tombé
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

## Ce que /benkei demande avant d'arriver : un nom de MOMENTS, "tout", ou "" pour rien.
static var a_l_arrivee := ""

var etat := Etat.STATUE
var reglages: Dictionary
var cible: Cible
var corps: Corps
var barre: BarreBoss
var essai: Essai
var armes: ArmesPlantees
var volee := ArmeVolee.new()
var moment := 0                    # son rang dans « moments »
var famille := ""                  # celle de l'arme en main ; "mains", "volee"
var usure := 0.0
var attaque := ""                  # celle en cours
## Pour les tests et le journal : combien de fois chaque chose est arrivée.
var compte := {}
var tirage := RandomNumberGenerator.new()
## Où le héros revient quand on quitte l'essai (demandé par essai_mj.gd).
var sortie := Transform3D.IDENTITY

var _monde: Node3D
var _seul := ""                    # le moment joué seul, "" pour tout le combat
var _usees: Array = []             # les familles déjà cassées
var _ici := Vector2.ZERO
var _cap := 0.0
var _temps := 0.0                  # dans cet état
var _duree := 0.0                  # de l'état, quand il est compté
var _depuis_or := INF
var _etape := 0                    # dans la suite de l'attaque
var _forme: Array[PackedVector2Array] = []  # la zone annoncée, à plat dans ce monde
var _vers := Vector2.LEFT
var _glisse_de := Vector2.ZERO
var _glisse_a := Vector2.ZERO
var _touches: Array = []
var _paree := false
var _effet: Node3D
var _hache: HacheLancee
var _vague: Vague
var _but := ""                     # l'arme qu'il va chercher : un nom, "sabre du pont"
var _sabre := -1
var _semees := false
var _volee_depuis := 0.0
var _neuve := false                # sa nouvelle arme n'a pas encore frappé
var _coups_de_l_arme := 0
var _lampe: OmniLight3D


## Par pont_des_sabres.gd, quand le héros arrive.
func installer(monde: Node3D) -> void:
	name = "Benkei"
	_monde = monde
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	tirage.randomize()
	corps = Corps.new(reglages["corps"])
	add_child(corps)
	armes = ArmesPlantees.new(monde, reglages["armes"])
	monde.add_child(armes)
	var fiche: Dictionary = reglages["benkei"]
	cible = Cible.new({"nom": fiche["nom"], "niveau": get_node("/root/Joueur").personnage.obtenir_niveau(), "famille": "benkei",
		"points_de_vie": _vie(float(fiche["vie_s"])), "rayon_corps": fiche["rayon_m"]})
	cible.monde = monde
	cible.toujours_ciblable = false
	cible.au_sol = true
	cible.top_level = false  # il la porte
	cible.hauteur_visee = 1.6
	add_child(cible)
	cible.personnage.pv_change.connect(_sur_pv)
	cible.mort.connect(_mourir)
	cible.lame_recue.connect(_sur_lame)
	barre = BarreBoss.new()
	add_child(barre)
	barre.definir(fiche["nom"], cible.personnage.obtenir_pv_max())
	var lampe: Dictionary = reglages["lampe"]
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(str(lampe["couleur"]))
	_lampe.light_energy = lampe["force"]
	_lampe.omni_range = lampe["portee_m"]
	add_child(_lampe)
	essai = Essai.new(self)
	add_child(essai)
	essai.vaincu.connect(func() -> void: _reprendre_le_combat.call_deferred())
	_redevenir_statue()
	if a_l_arrivee != "":
		var voulu := "" if a_l_arrivee == "tout" else a_l_arrivee
		a_l_arrivee = ""
		commencer.call_deferred(voulu)


## Le héros repart : il retrouve tout ce qu'il avait, son arme d'abord.
func sortir(_heros: Node3D) -> void:
	_rendre_l_arme("le héros quitte le pont")
	_effacer_l_annonce()
	etat = Etat.STATUE
	essai.finir()


# La carte se ferme, le jeu s'arrête : l'arme revient quand même.
func _exit_tree() -> void:
	volee.rendre()


## Demandé par essai_mj.gd : la partie se sauvegarde à l'endroit d'où l'on est parti.
func en_cours() -> bool:
	return PassageMonde.de(self).ailleurs()


func est_vivant() -> bool:
	return etat != Etat.MORT


## Vrai quand il ne se défend plus.
func vulnerable() -> bool:
	return etat in [Etat.OUVERT, Etat.DESARME]


func ici() -> Vector2:
	return _ici


## Depuis le réveil, ou un seul moment (MOMENTS).
func commencer(seul := "") -> void:
	_seul = seul
	_remettre_a_neuf()
	_entrer_en_scene()
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		OutilsJoueur.poser(joueur, _place_du_heros())
	if seul == "":
		_se_reveiller()
		return
	corps.montrer_le_dos(reglages["armes"].keys(), false)
	corps.desarmer()
	_usees = ["lance"] if seul != "lance" else []
	armes.semer(corps, global_position, Vector2(-9.5, 0.0), 0.0, 0.0, _usees)
	_semees = true
	match seul:
		"lance":
			_armer_de_la_lance()
			_entrer_dans(0)
		"sans_defense":
			armes.vider()
			_entrer_dans(3)
		"mains_nues":
			armes.vider()
			_entrer_dans(4)
		_:
			moment = 1
			_prendre_une_arme(seul)


func _place_du_heros() -> Transform3D:
	var x := -10.0
	var point: Vector3 = _monde.to_global(Vector3(x, _monde.tablier(x) + 0.1, 0.0))
	return Transform3D(Basis.looking_at(Vector3.RIGHT), point)


func _redevenir_statue() -> void:
	_remettre_a_neuf()
	corps.poser("statue")
	barre.visible = false


func _remettre_a_neuf() -> void:
	_rendre_l_arme("le combat recommence")
	_effacer_l_annonce()
	for reste in [_hache, _vague]:
		if is_instance_valid(reste):
			reste.queue_free()
	_hache = null
	_vague = null
	attaque = ""
	compte.clear()
	_usees.clear()
	_depuis_or = 0.0
	usure = 0.0
	moment = 0
	_semees = false
	_neuve = true
	_coups_de_l_arme = 0
	armes.vider()
	_monde.lames.replanter()
	cible.etat = cible.Etat.ATTAQUE
	cible.plancher = 0
	cible.personnage.modifier_pv(cible.personnage.obtenir_pv_max())
	corps.montrer_le_dos(reglages["armes"].keys(), true)
	corps.armer_du_naginata()
	famille = "lance"
	_ici = Vector2(float(reglages["benkei"]["depart_x"]), 0.0)
	_cap = 0.0  # vers l'est : de dos pour qui arrive
	_passer(Etat.STATUE)
	_se_poser()


# Dès qu'il bouge : le portail se ferme, les bouts du pont aussi, et rien ne s'enregistre plus.
func _entrer_en_scene() -> void:
	sortie = PassageMonde.de(self)._sortie
	essai.commencer()
	_monde.retenir()
	_monde.barrer(not _monde.peut_repartir())
	_monde.calmer_les_morts()
	_monde.garder_sa_place(_place_du_heros().origin)
	barre.actualiser(cible.personnage.obtenir_pv())
	barre.visible = true
	_noter("le combat commence%s, %d PV" % ["" if _seul == "" else " (moment seul : %s)" % _seul, cible.personnage.obtenir_pv()])


# Le héros est à bout : rien n'est perdu, le combat recommence.
func _reprendre_le_combat() -> void:
	if etat in [Etat.MORT, Etat.STATUE] or get_node("/root/Joueur").personnage.obtenir_pv() > Essai.PLANCHER:
		return
	_noter("le héros est à bout : le combat recommence (Benkei à %d %%, %s)" % [roundi(_part_de_vie() * 100.0), famille])
	_rendre_l_arme("le héros est à bout")
	_monde.heros_tombe()
	get_node("/root/Debug").annoncer_soin(get_node("/root/Joueur").personnage, "essai")
	get_node("/root/Joueur").personnage.restaurer_tout()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		OutilsJoueur.relever(joueur)
	commencer(_seul)


func _physics_process(delta: float) -> void:
	_temps += delta
	if etat == Etat.MORT:
		return
	var proie := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
	if proie == null:
		return
	if etat == Etat.STATUE:
		var la := _plan(proie)
		if _monde.sur_le_pont(la.x, la.y) and absf(la.x) < float(reglages["benkei"]["reveil_x"]) \
				and _monde.to_local(proie.global_position).y > _monde.tablier(la.x) - 0.3:
			_seul = ""
			_entrer_en_scene()
			_se_reveiller()
		return
	_depuis_or += delta
	_garder_sur_le_pont(proie)
	_surveiller_l_arme_volee(delta)
	match etat:
		Etat.REVEIL:
			_se_retourner(delta, proie)
		Etat.SEME:
			_semer(proie)
		Etat.ECART:
			_se_tenir_a_distance(delta, proie)
		Etat.ANNONCE:
			_annoncer(delta, proie)
		Etat.ELAN:
			_porter_le_coup_dore(proie)
		Etat.RUEE:
			_se_ruer(delta)
		Etat.REPRISE:
			if _temps >= _duree:
				_souffler()
		Etat.OUVERT:
			if _temps >= _duree:
				_se_reprendre()
		Etat.DESARME:
			_rester_a_genoux()
		Etat.CHERCHE:
			_aller_chercher(delta)
		Etat.RAMASSE:
			_ramasser()
	if etat != Etat.MORT:
		_se_poser()
		_regler_la_cible()


# --- Le réveil ----------------------------------------------------------------------

func _se_reveiller() -> void:
	_passer(Etat.REVEIL)
	corps.poser("marche")
	_monde.lames.son("coup_annonce", global_position)
	_noter("la statue se réveille")


func _se_retourner(delta: float, proie: Node3D) -> void:
	_tourner(_plan(proie) - _ici, delta, 150.0)
	if _temps >= float(reglages["reveil"]["tourne_s"]):
		_passer(Etat.SEME)
		corps.poser("lance")


func _semer(proie: Node3D) -> void:
	var fiche: Dictionary = reglages["reveil"]
	if not _semees and _temps >= float(fiche["sort_s"]):
		_semees = true
		corps.montrer_le_dos(reglages["armes"].keys(), false)
		armes.semer(corps, global_position + Vector3.UP * 1.8, _plan(proie), float(fiche["vol_s"]), float(fiche["loin_du_heros_m"]))
		_noter("il jette ses sept armes autour de lui")
	if _temps >= float(fiche["jette_s"]):
		_entrer_dans(0)


# --- Les moments --------------------------------------------------------------------

func _entrer_dans(rang: int) -> void:
	moment = rang
	var fiche: Dictionary = reglages["moments"][rang]
	cible.plancher = ceili(cible.personnage.obtenir_pv_max() * float(fiche["plancher"])) if _seul == "" else 0
	usure = 0.0
	if fiche["nom"] == "sans_defense":
		_tomber_a_genoux()
		return
	if fiche["nom"] == "mains_nues":
		corps.desarmer()
		famille = "mains"
		_coups_de_l_arme = 0
	_noter("moment %d : %s, à %d %% de vie" % [rang + 1, famille, roundi(_part_de_vie() * 100.0)])
	change_de_moment.emit(rang, famille)
	_souffler()


func _souffler() -> void:
	var pauses: Array = reglages["moments"][moment].get("pause_s", [0.7, 1.0])
	_duree = tirage.randf_range(pauses[0], pauses[1])
	_passer(Etat.ECART)


# Entre deux coups, il garde la distance de son arme, et tourne un peu autour du héros.
func _se_tenir_a_distance(delta: float, proie: CharacterBody3D) -> void:
	var ecart := _plan(proie) - _ici
	var garde := float(reglages["familles"][famille]["garde_m"])
	_tourner(ecart, delta, float(reglages["benkei"]["tourne_deg_s"]))
	var trop := ecart.length() - garde
	if absf(trop) > 0.35:
		var allure := float(reglages["benkei"]["course" if trop > 2.0 else "marche"])
		_avancer(ecart.normalized() * signf(trop), minf(allure * delta, absf(trop)))
		corps.poser("course" if trop > 2.0 else "marche")
	else:
		corps.poser("attente")
	if _temps >= _duree and (trop < 1.6 or _temps > _duree + 2.0):
		_choisir_un_coup(proie)


func _choisir_un_coup(proie: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["familles"][famille]
	var deja := _coups_de_l_arme
	_coups_de_l_arme += 1
	# Le premier coup d'une arme est toujours le sien : on apprend à la lire d'abord.
	var en_serie: bool = reglages["moments"][moment]["enchaine"] and reglages["attaques"][fiche["coups"][0]]["suite"].size() > 1
	if deja > 0 and _or_repose() and not en_serie:
		_lancer_l_or(proie)
		return
	var coups: Array = fiche["coups"]
	var nom: String = coups[0]
	if coups.size() > 1:
		if reglages["attaques"][nom].has("loin_de_m"):
			nom = coups[0] if _plan(proie).distance_to(_ici) > float(reglages["attaques"][nom]["loin_de_m"]) else coups[1]
		else:
			nom = coups[deja % coups.size()]
	_lancer(nom, proie)


func _or_repose() -> bool:
	return _depuis_or >= float(reglages["attaques"]["or"]["tous_les_s"])


# --- Annoncer, frapper ----------------------------------------------------------------

func _lancer(nom: String, proie: Node3D) -> void:
	attaque = nom
	_etape = 0
	_paree = false
	_touches.clear()
	_compter(nom)
	var dans_s := 0.3
	for coup: Dictionary in reglages["attaques"][nom]["suite"]:
		dans_s += float(coup["annonce_s"]) + 0.1
	get_node("/root/Debug").noter_attaque(self, nom, dans_s)
	attaque_commence.emit(nom)
	_annoncer_l_etape(proie)


func _coup() -> Dictionary:
	return reglages["attaques"][attaque]["suite"][_etape]


# Il se tourne, fait son pas ; la zone est celle d'où il sera, et ne bouge plus.
func _annoncer_l_etape(proie: Node3D) -> void:
	var coup := _coup()
	var ecart := _plan(proie) - _ici
	_vers = ecart.normalized() if ecart.length() > 0.2 else Vector2.from_angle(_cap)
	_cap = _vers.angle()
	_glisse_de = _ici
	_glisse_a = _borner(_ici + _vers * minf(float(coup["avance_m"]), maxf(ecart.length() - 0.8, 0.0)))
	_forme = _zone(coup, _glisse_a, ecart.length())
	_montrer_la_zone()
	_passer(Etat.ANNONCE)
	corps.poser("attente" if coup["geste"] != "garde" else "garde")


func _annoncer(delta: float, proie: CharacterBody3D) -> void:
	if attaque == "or":
		_annoncer_l_or(delta, proie)
		return
	var coup := _coup()
	var annonce := float(coup["annonce_s"])
	_ici = _glisse_de.lerp(_glisse_a, clampf(_temps / 0.2, 0.0, 1.0))
	if _effet != null:
		_effet.suivre(clampf(_temps / annonce, 0.0, 1.0))
	_partir_a_temps(coup["geste"], annonce)
	if _temps < annonce:
		return
	_ici = _glisse_a
	if attaque == "saisie":
		_partir_en_ruee()
	elif attaque == "hache":
		_jeter_la_hache()
	else:
		_abattre()


# L'arme arrive en même temps que le coup : un long élan part d'avance, un court est retenu.
func _partir_a_temps(geste: String, annonce: float) -> void:
	if corps.geste == geste:
		return
	var reste := annonce - _temps
	if reste <= maxf(corps.touche_de(geste), 0.1) or annonce < corps.touche_de(geste):
		corps.poser(geste, maxf(reste, 0.1) if corps.touche_de(geste) > 0.0 else 0.0)


func _abattre() -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	_premier_coup()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if not joueur in _touches and _dans_la_zone(joueur):
			_touches.append(joueur)
			Coups.rouge(joueur, float(fiche["part"]), self, attaque)
	var partis: int = _monde.lames.faucher(_dedans)
	if partis > 0:
		compte["sabres fauchés"] = int(compte.get("sabres fauchés", 0)) + partis
	if _effet != null:
		_effet.lacher(_monde)
		_effet = null
	_monde.lames.son("coup_annonce_impact", global_position)
	if fiche.has("vague"):
		_soulever_les_planches(fiche["vague"])
	_etape += 1
	if _etape < fiche["suite"].size():
		var proie := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
		if proie != null:
			# Au dernier moment à choix, un coup doré remplace la fin de la série.
			if _etape == fiche["suite"].size() - 1 and reglages["moments"][moment]["enchaine"] and _or_repose():
				_user(float(reglages["usure"]["vide" if _touches.is_empty() else "touche"]))
				_clore()
				if not _cassee():
					_lancer_l_or(proie)
			else:
				_annoncer_l_etape(proie)
			return
	_reprendre_son_souffle(float(fiche["reprise_s"]))


func _soulever_les_planches(fiche: Dictionary) -> void:
	_vague = Vague.new(_monde, _centre_de_la_zone().x, fiche, _touches)
	_vague.touche.connect(func(joueur: Node3D) -> void:
		_noter("la vague de planches touche le héros")
		Coups.rouge(joueur, float(fiche["part"]), self, "vague de planches"))
	_monde.add_child(_vague)


# Le coup est fini. Selon ce qu'il a donné, son arme s'use plus ou moins.
func _reprendre_son_souffle(duree: float) -> void:
	var valeurs: Dictionary = reglages["usure"]
	_user(float(valeurs["pare"] if _paree else valeurs["vide"] if _touches.is_empty() else valeurs["touche"]))
	_clore()
	if _cassee():
		return
	_duree = duree
	_passer(Etat.REPRISE)


# Au tout premier coup d'une arme neuve : les autres de la famille d'avant volent en éclats. Au
# deuxième choix, tout ce qui reste y passe : il n'aura plus rien à prendre.
func _premier_coup() -> void:
	if not _neuve:
		return
	_neuve = false
	var brisees := armes.briser("" if moment >= 2 else _usees[-1] if not _usees.is_empty() else "lance")
	if brisees > 0:
		_noter("%d de ses armes plantées volent en éclats" % brisees)


# --- Le coup doré ---------------------------------------------------------------------

func _lancer_l_or(proie: Node3D) -> void:
	attaque = "or"
	_paree = false
	_touches.clear()
	_depuis_or = 0.0
	_compter("or")
	var fiche: Dictionary = reglages["attaques"]["or"]
	get_node("/root/Debug").noter_attaque(self, "coup doré", float(fiche["annonce_s"]) + float(fiche["elan_s"]) + 0.2)
	attaque_commence.emit("or")
	_vers = _plan(proie) - _ici
	_effet = Annonce.sous(_monde, MATIERE, proie, global_position)
	_passer(Etat.ANNONCE)
	corps.poser("attente")


func _annoncer_l_or(_delta: float, proie: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["attaques"]["or"]
	var part := clampf(_temps / float(fiche["annonce_s"]), 0.0, 1.0)
	corps.allumer(minf(part * 2.0, 1.0))
	if _effet != null:
		_effet.accompagner(proie, part)
	if _temps < float(fiche["annonce_s"]) - float(fiche["fixe_s"]):
		_vers = _plan(proie) - _ici
		_cap = _vers.angle()
	_partir_a_temps(reglages["familles"][famille]["or"], float(fiche["annonce_s"]) + float(fiche["elan_s"]))
	if part >= 1.0:
		_glisse_de = _ici
		_glisse_a = _borner(_ici + _vers.normalized() * clampf(_vers.length() - 1.4, 0.0, 4.5))
		_passer(Etat.ELAN)


func _porter_le_coup_dore(_proie: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["attaques"]["or"]
	var part := clampf(_temps / float(fiche["elan_s"]), 0.0, 1.0)
	_ici = _glisse_de.lerp(_glisse_a, part)
	if part < 1.0:
		return
	_premier_coup()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if _plan(joueur).distance_to(_ici) < float(fiche["portee_m"]):
			if Coups.jaune(joueur, float(fiche["part"]), self, "coup doré"):
				_paree = true
			else:
				_touches.append(joueur)
	if _effet != null:
		_effet.lacher(_monde)
		_effet = null
	corps.allumer(0.0)
	if etat == Etat.MORT:
		return  # la parade l'a tué (« Riposte », sicaire.gd) : il reste mort, debout
	if not _paree:
		_reprendre_son_souffle(float(fiche["reprise_s"]))
		return
	_compter("or paré")
	_monde.lames.son("interrompu", global_position)
	if volee.tenue:
		_rendre_l_arme("coup doré paré")
	_user(float(reglages["usure"]["pare"]))
	_clore()
	if not _cassee():
		_s_ouvrir(float(fiche["ouvert_s"]))


# --- La hache, et la ruée à mains nues ---------------------------------------------------

func _jeter_la_hache() -> void:
	var fiche: Dictionary = reglages["attaques"]["hache"]
	_premier_coup()
	var vue := corps.copie("masakari")
	corps.desarmer()
	_hache = HacheLancee.new(_monde, vue, _ici + _vers * 0.8, _vers, float(_coup()["m"]), float(fiche["vol"]), float(reglages["benkei"]["bout_m"]))
	_hache.passe.connect(_sur_passage_de_la_hache)
	_hache.plantee.connect(func(_ou: Vector2) -> void:
		if attaque == "hache":
			_fermer_la_zone()
			_attendre_la_hache())
	_monde.add_child(_hache)
	_duree = INF
	_passer(Etat.REPRISE)


func _sur_passage_de_la_hache(de: Vector2, vers: Vector2) -> void:
	if attaque != "hache":
		return
	var fiche: Dictionary = reglages["attaques"]["hache"]
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var la := _plan(joueur)
		if not joueur in _touches and Geometry2D.get_closest_point_to_segment(la, de, vers).distance_to(la) < float(_coup()["demi_m"]) \
				and _sur_les_planches(joueur, 2.2):
			_touches.append(joueur)
			Coups.rouge(joueur, float(fiche["part"]), self, "hache lancée")
	_monde.lames.faucher(func(p: Vector2) -> bool: return Geometry2D.get_closest_point_to_segment(p, de, vers).distance_to(p) < 0.6)


# Plantée au loin : il court la reprendre, sans rien dans les mains.
func _attendre_la_hache() -> void:
	_user(float(reglages["usure"]["vide"] if _touches.is_empty() else reglages["usure"]["touche"]))
	_clore()
	_but = "sa hache"
	_passer(Etat.CHERCHE)


func _partir_en_ruee() -> void:
	_glisse_de = _ici
	_glisse_a = _borner(_ici + _vers * (float(_coup()["m"]) - 1.0))
	_passer(Etat.RUEE)
	corps.poser("course")


func _se_ruer(delta: float) -> void:
	var fiche: Dictionary = reglages["attaques"]["saisie"]
	_ici = _ici.move_toward(_glisse_a, float(fiche["vitesse"]) * delta)
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if not joueur in _touches and _dans_la_zone(joueur) and _plan(joueur).distance_to(_ici) < 1.2:
			_touches.append(joueur)
			Coups.rouge(joueur, float(fiche["part"]), self, "saisie")
			_arracher_l_arme(joueur)
			_fermer_la_zone()
			_reprendre_son_souffle(0.8)
			return
	if _ici.distance_to(_glisse_a) > 0.05:
		return
	# Dans le vide : il s'étale, c'est le moment.
	_fermer_la_zone()
	_clore()
	_s_ouvrir(float(fiche["reprise_s"]))


# --- L'arme du héros --------------------------------------------------------------------

func _arracher_l_arme(joueur: Node3D) -> void:
	var lame: Node3D = _monde.lame_du_heros
	if lame != null and lame.tenue:  # il tenait un sabre du pont : c'est lui qui y passe
		lame.lacher()
		_noter("il arrache au héros son sabre du pont, qui casse")
		return
	if not volee.prendre(joueur, corps):
		return
	famille = "volee"
	_volee_depuis = 0.0
	_compter("arme volée")
	_noter("il arrache l'arme du héros")
	arme_volee.emit()


func _surveiller_l_arme_volee(delta: float) -> void:
	if not volee.tenue:
		return
	_volee_depuis += delta
	if _volee_depuis > float(reglages["arme_volee"]["garde_s"]) and etat == Etat.ECART:
		_rendre_l_arme("elle ne lui obéit pas")


func _sur_lame() -> void:
	_noter("frappé avec un sabre du pont, trois fois plus fort")
	if volee.tenue:
		_rendre_l_arme("un sabre du pont l'a frappé")
		_fermer_la_zone()
		_clore()
		_s_ouvrir(float(reglages["arme_volee"]["ouvert_s"]))


## Sans effet s'il ne l'a pas.
func _rendre_l_arme(pourquoi: String) -> void:
	if not volee.rendre():
		return
	corps.desarmer()
	famille = "mains"
	_noter("le héros reprend son arme : %s" % pourquoi)
	arme_rendue.emit(pourquoi)


# --- Son arme casse, il en prend une autre --------------------------------------------------

func _user(combien: float) -> void:
	usure += combien
	corps.user(usure / float(reglages["familles"][famille]["tient"]) if not volee.tenue else 0.0)


func _cassee() -> bool:
	if usure < float(reglages["familles"][famille]["tient"]):
		return false
	_monde.lames.eclater(corps.casser())
	_monde.lames.son("interrompu", global_position)
	_noter("son arme casse : %s" % famille)
	_usees.append(famille)
	arme_cassee.emit(famille)
	_s_ouvrir(float(reglages["usure"]["casse_s"]))
	return true


func _s_ouvrir(duree: float) -> void:
	_duree = duree
	_passer(Etat.OUVERT)
	corps.poser("touche")


func _se_reprendre() -> void:
	if corps.arme == "" and not famille in ["mains", "volee"]:
		_passer_a_la_suite()
	else:
		_souffler()


func _passer_a_la_suite() -> void:
	if _seul != "":  # un moment seul se rejoue avec la même arme
		_noter("moment seul fini : il reprend la même arme")
		_usees.erase(famille)
		if famille == "lance":
			_armer_de_la_lance()
			_entrer_dans(0)
		else:
			_prendre_une_arme(famille)
		return
	moment += 1
	if reglages["moments"][moment]["nom"] != "choix":
		_entrer_dans(moment)
		return
	# La plus proche : une des siennes, ou un sabre du pont. C'est le héros qui l'a amené ici.
	_but = armes.la_plus_proche(_ici, _usees)
	_sabre = -1
	if not "sabre" in _usees:
		_sabre = _monde.lames.la_plus_proche(global_position, float(reglages["usure"]["cherche_m"]))
	if _sabre >= 0:
		var du_pont: Vector3 = _monde.to_local(_monde.lames.place(_sabre))
		if _but == "" or Vector2(du_pont.x, du_pont.z).distance_to(_ici) + float(reglages["usure"]["prefere_m"]) < armes.ou(_but).distance_to(_ici):
			_but = "sabre du pont"
	if _but == "":
		_entrer_dans(3)
		return
	_noter("il va prendre la plus proche : %s" % _but)
	_passer(Etat.CHERCHE)


func _place_du_but() -> Vector2:
	if _but == "sa hache":
		return _hache.ou if is_instance_valid(_hache) else _ici
	if _but == "sabre du pont":
		var place: Vector3 = _monde.to_local(_monde.lames.place(_sabre))
		return Vector2(place.x, place.z)
	return armes.ou(_but)


func _aller_chercher(delta: float) -> void:
	if _but == "sabre du pont" and not _monde.lames.plantee(_sabre):
		_noter("le héros a pris ce sabre avant lui")
		moment -= 1
		_passer_a_la_suite()
		return
	var ecart := _borner(_place_du_but()) - _ici
	_tourner(ecart, delta, float(reglages["benkei"]["tourne_deg_s"]))
	corps.poser("course")
	_avancer(ecart.normalized(), minf(float(reglages["benkei"]["course"]) * delta, ecart.length()))
	if ecart.length() < 0.7:
		_passer(Etat.RAMASSE)
		corps.poser("ramasse")


func _ramasser() -> void:
	if _temps < corps.touche_de("ramasse"):
		return
	match _but:
		"sa hache":
			if is_instance_valid(_hache):
				_hache.queue_free()
			_hache = null
			corps.armer("masakari", corps.copie("masakari"))
			corps.user(usure / float(reglages["familles"]["hache"]["tient"]))
			if not _cassee():
				_duree = float(reglages["attaques"]["hache"]["reprise_s"])
				_passer(Etat.REPRISE)
		"sabre du pont":
			_monde.lames.arracher(_sabre)
			corps.armer("sabre", _monde.lames.en_main(_sabre, 1.5))
			_avoir_en_main("sabre")
		_:
			var nom := _but
			var sienne: String = armes.famille(nom)
			armes.prendre(nom)
			corps.armer(nom, corps.copie(nom))
			_avoir_en_main(sienne)


func _avoir_en_main(laquelle: String) -> void:
	famille = laquelle
	_neuve = true
	_coups_de_l_arme = 0
	_entrer_dans(moment)


# Pour un moment seul : l'arme est déjà dans sa main.
func _prendre_une_arme(laquelle: String) -> void:
	for nom: String in reglages["armes"]:
		if reglages["armes"][nom]["famille"] == laquelle:
			if armes.plantees.has(nom):
				armes.prendre(nom)
			corps.armer(nom, corps.copie(nom))
			break
	_avoir_en_main(laquelle)


func _armer_de_la_lance() -> void:
	corps.armer("naginata", corps.copie("naginata_main"))
	famille = "lance"
	_neuve = true


# --- Sans défense -------------------------------------------------------------------------

# Il saisit encore un vieux sabre : la lame s'effrite entre ses doigts.
func _tomber_a_genoux() -> void:
	var dernier: int = _monde.lames.la_plus_proche(global_position, 4.0)
	if dernier >= 0:
		_monde.lames.arracher(dernier)
		_monde.lames.eclater(_monde.lames.place(dernier) + Vector3.UP * 0.8)
	corps.desarmer()
	famille = "mains"
	_noter("moment 4 : plus rien à prendre, %.0f s sans défense, à %d %% de vie" % [float(reglages["moments"][3]["duree_s"]), roundi(_part_de_vie() * 100.0)])
	change_de_moment.emit(3, "")
	_passer(Etat.DESARME)
	corps.poser("genou")


func _rester_a_genoux() -> void:
	if _temps < float(reglages["moments"][3]["duree_s"]):
		return
	if _seul == "sans_defense":
		_noter("moment seul fini : il se remet à genoux")
		_entrer_dans(3)
	else:
		_entrer_dans(4)


# --- Sa vie -------------------------------------------------------------------------------

func _part_de_vie() -> float:
	return float(cible.personnage.obtenir_pv()) / cible.personnage.obtenir_pv_max()


func _sur_pv(pv: int, _pv_max: int) -> void:
	barre.actualiser(pv)


# Il meurt debout. Rien ne tombe ; les bouts du pont se rouvrent.
func _mourir() -> void:
	_rendre_l_arme("Benkei est vaincu")
	_effacer_l_annonce()
	if is_instance_valid(_vague):
		_vague.queue_free()
	if is_instance_valid(_hache):
		_hache.queue_free()
	attaque = ""
	etat = Etat.MORT
	corps.desarmer()
	corps.poser("debout")
	cible.touchable = false
	barre.visible = false
	_monde.barrer(false)
	_monde.liberer()
	_noter("vaincu, mort debout ; %s" % str(compte))
	vaincu.emit()


# --- La zone annoncée ------------------------------------------------------------------------

# À plat dans ce monde, coupée au bord du pont : le bord dessiné est le bord qui blesse.
func _zone(coup: Dictionary, de: Vector2, loin: float) -> Array[PackedVector2Array]:
	var brutes: Array[PackedVector2Array] = []
	match coup["forme"]:
		"anneau":
			for cote: float in [-1.0, 1.0]:
				var points := _arc(de, float(coup["m"]), cote * PI / 2.0 - PI / 2.0, cote * PI / 2.0 + PI / 2.0)
				var dedans := _arc(de, float(coup["de_m"]), cote * PI / 2.0 - PI / 2.0, cote * PI / 2.0 + PI / 2.0)
				dedans.reverse()
				points.append_array(dedans)
				brutes.append(points)
		"part":
			var demi := deg_to_rad(float(coup["angle_deg"])) / 2.0
			var part := _arc(de, float(coup["m"]), _vers.angle() - demi, _vers.angle() + demi)
			part.append(de)
			brutes.append(part)
		"rond":
			var devant := minf(float(coup["devant_m"]), loin)
			brutes.append(Annonce.disque(_borner(de + _vers * devant), float(coup["m"]), 32))
		"bande":
			var travers := _vers.orthogonal() * float(coup["demi_m"])
			var fin := de + _vers * float(coup["m"])
			brutes.append(PackedVector2Array([de - travers, de + travers, fin + travers, fin - travers]))
	var pont := PackedVector2Array([Vector2(-LONG, -LARGE), Vector2(LONG, -LARGE), Vector2(LONG, LARGE), Vector2(-LONG, LARGE)])
	var zone: Array[PackedVector2Array] = []
	for brute in brutes:
		zone.append_array(Geometry2D.intersect_polygons(brute, pont))
	return zone


static func _arc(centre: Vector2, rayon: float, de: float, a: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var parts := maxi(ceili((a - de) / 0.2), 2)
	for i in parts + 1:
		points.append(centre + Vector2.from_angle(lerpf(de, a, float(i) / parts)) * rayon)
	return points


func _montrer_la_zone() -> void:
	_effacer_l_annonce()
	if _forme.is_empty():
		return
	_effet = ANNONCE.instantiate()
	_effet.boss = MATIERE
	_effet.geste = "esquiver"
	_effet.trace_s = 0.8
	_effet.relief = Annonce.relief_du_monde(self)
	_monde.add_child(_effet)
	var pose: Vector3 = _monde.to_global(Vector3(_glisse_a.x, _monde.tablier(_glisse_a.x), _glisse_a.y))
	var boucles: Array[PackedVector2Array] = []
	for boucle in _forme:
		boucles.append(Transform2D(0.0, -_glisse_a) * boucle)
	_effet.annoncer_contour(Transform3D(Basis.IDENTITY, pose), boucles, pose)


func _dedans(point: Vector2) -> bool:
	return _forme.any(func(boucle: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(point, boucle))


func _dans_la_zone(joueur: Node3D) -> bool:
	return _dedans(_plan(joueur)) and _sur_les_planches(joueur, 2.0)


func _sur_les_planches(joueur: Node3D, haut: float) -> bool:
	var la: Vector3 = _monde.to_local(joueur.global_position)
	return absf(la.y - _monde.tablier(la.x)) < haut


func _centre_de_la_zone() -> Vector2:
	var somme := Vector2.ZERO
	for point in _forme[0]:
		somme += point / _forme[0].size()
	return somme


func _effacer_l_annonce() -> void:
	if is_instance_valid(_effet):
		_effet.annuler()
	_effet = null
	if corps != null:
		corps.allumer(0.0)


# Le coup est passé : ce qui reste de l'annonce finit tout seul.
func _fermer_la_zone() -> void:
	if is_instance_valid(_effet):
		_effet.lacher(_monde)
	_effet = null


func _clore() -> void:
	_effacer_l_annonce()
	if attaque == "":
		return
	var nom := attaque
	attaque = ""
	_noter("attaque %s finie : %s%s, en (%.1f, %.1f)" % [nom, "touche" if not _touches.is_empty() else "manquée",
		", parée" if _paree else "", global_position.x, global_position.z])
	attaque_finie.emit(nom, not _touches.is_empty(), _paree)


# --- Se déplacer, garder le héros sur le pont ---------------------------------------------------

func _passer(nouvel: Etat) -> void:
	etat = nouvel
	_temps = 0.0


func _tourner(vers: Vector2, delta: float, deg_s: float) -> void:
	if vers.length() > 0.05:
		_cap = rotate_toward(_cap, vers.angle(), deg_to_rad(deg_s) * delta)


func _avancer(sens: Vector2, pas: float) -> void:
	_ici = _borner(_ici + sens * pas)


func _borner(point: Vector2) -> Vector2:
	var bout := float(reglages["benkei"]["bout_m"])
	var bord := float(reglages["benkei"]["bord_m"])
	return Vector2(clampf(point.x, -bout, bout), clampf(point.y, -bord, bord))


func _garder_sur_le_pont(proie: CharacterBody3D) -> void:
	var la: Vector3 = _monde.to_local(proie.global_position)
	if _monde.sur_le_pont(la.x, la.z) and la.y > _monde.tablier(la.x) - SOUS_LE_PONT:
		if proie.is_on_floor() and absf(la.x) < float(reglages["benkei"]["bout_m"]) and absf(la.z) < 1.8:
			_monde.garder_sa_place(proie.global_position)
	elif la.y < _monde.tablier(clampf(la.x, -LONG, LONG)) - SOUS_LE_PONT or absf(la.x) > LONG + 1.0 and not _monde.peut_repartir():
		_monde.repecher(float(reglages["rive"]["part"]), "la rivière")


func _plan(noeud: Node3D) -> Vector2:
	var p: Vector3 = _monde.to_local(noeud.global_position)
	return Vector2(p.x, p.z)


func _se_poser() -> void:
	position = Vector3(_ici.x, _monde.tablier(_ici.x), _ici.y)
	rotation.y = PI / 2.0 - _cap  # le corps regarde vers +Z
	_lampe.position = Vector3(0.8, float(reglages["lampe"]["haut_m"]), 2.0)  # devant lui, au-dessus du héros


func _regler_la_cible() -> void:
	var facteurs: Dictionary = reglages["benkei"]["facteurs"]
	cible.touchable = not etat in [Etat.STATUE, Etat.REVEIL, Etat.SEME]
	cible.facteur = float(facteurs["ouvert" if vulnerable() else "mains_nues" if moment == 4 else "garde"])
	if volee.tenue:
		cible.facteur *= float(facteurs["arme_volee"])


func _compter(quoi: String) -> void:
	compte[quoi] = int(compte.get(quoi, 0)) + 1


# Comme ExamenDegats.vie_pour(), mais toujours au niveau du héros : sur la carte d'essai, le
# combat final est posé hors combat, et vie_pour() prendrait le niveau du vrai combat contre
# Sauron (60).
func _vie(duree_s: float) -> int:
	var heros: Personnage = get_node("/root/Joueur").personnage
	var joueurs := maxi(get_tree().get_nodes_in_group("joueur").size(), 1)
	return maxi(roundi(joueurs * ExamenDegats._degats(heros, duree_s, ReglagesBossFinal.MINIBOSS,
		ExamenDegats.VieSelonNiveau.reglage("part_reelle"), ExamenDegats.VieSelonNiveau.reglage("part_contact"), {})
		* VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur"))), 1)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter(NOM_JOURNAL, message)
