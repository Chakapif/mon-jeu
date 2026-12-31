extends SorcierCombat
## =============================================================================
## sorcier_neant.gd — Le Sorcier dans le Néant : l'ombre, le vide et le néant
## =============================================================================
## Racine de scenes/boss_final/sorcier/sorcier.tscn. Ici, seulement QUAND : le rythme
## des attaques, l'horloge de la bascule, le tour des grands sorts, et ce qui lui
## arrive quand un grand sort se retourne contre lui. COMMENT chaque attaque marche
## est dans sa magie (ombre.gd, vide.gd, neant.gd).
##
## Toutes ses attaques servent dans tous les duels ; ce qui change : « phases » et
## « rythme » de sorcier.json. Une phase = le nombre d'éléments posés dans le Néant.
##
##   COMBAT    il attaque et marche vers le joueur
##   RETOMBE   il se pose après une bascule
##   A_TERRE   8 s pour le frapper : un examen des dégâts
##
## Ses attaques de zone détruisent le sol où elles tombent : le joueur choisit, par sa
## place, ce qu'il perd (terrain.gd). La bascule revient sans cesse, sur l'autre dalle.

enum Moment { COMBAT, RETOMBE, A_TERRE }

## Il est à terre, puis il se relève ([param reussi] : l'examen des dégâts).
signal a_terre
signal releve(reussi: bool)
## Une attaque vient d'effacer du sol : son nom, et la part de la dalle partie.
signal sol_efface(attaque: String, part: float)

const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const Arches := preload("res://scripts/boss_final/sorcier/arches.gd")
const Saut := preload("res://scripts/boss_final/sorcier/saut.gd")
const Gestes := preload("res://scripts/gestes_boss.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Bouffee := preload("res://scripts/boss_final/sorcier/bouffee.gd")
const MAGIES := {
	"ombre": preload("res://scripts/boss_final/sorcier/ombre.gd"),
	"vide": preload("res://scripts/boss_final/sorcier/vide.gd"),
	"neant": preload("res://scripts/boss_final/sorcier/neant.gd"),
}
const LE_TEMPS_DE_TOMBER_S := 1.5  # après une attaque qui efface le sol, avant que la chute compte
const JAMAIS := 1000.0
const REESSAI_S := 0.1       # rien n'était possible : pas la peine de recalculer à chaque image
const MARGE_S := 0.1         # la jaune d'après la bascule s'annonce une image plus tard : de quoi tenir encore
const UN_PAS_M := 1.0        # d'un coup, au-delà, c'est une téléportation
const CHEMIN_S := 0.25       # il revoit alors son chemin
const SAUT_S := 0.5          # nulle part où sauter : il cherche de nouveau après ce temps
const FILET_S := 0.5         # sans sol sous lui, il revient, et le journal le signale

var reglages: Dictionary = ReglagesBossFinal.lire("sorcier")
var terrain: Terrain
## Celles des cinq esprits, sur les deux dalles : combat_final.gd les allume.
var arches: Arches
## Celui qui le mène d'un morceau de sol à l'autre.
var saut: Saut
## Les zones remplacées, faute d'issue pour le joueur : attaque -> dans combien de passages.
var sans_issue := {}
var magies := {}
var examen := ExamenDegats.new()
var moment := Moment.COMBAT
## La magie de l'attaque d'avant celle en cours : c'est elle qu'un sceau paré efface.
var magie_d_avant := ""
## Combien de coups de l'attaque en cours sont déjà tombés (« temps » dans sa fiche).
var coup := 0

var _magie_en_cours := ""
var _sorte := ""             # couleur de l'attaque annoncée, "" sinon
var _attaque := ""           # son nom, dans sorcier.json
var _magie_de := {}          # nom d'une attaque -> sa magie
var _faites := {}            # nom -> combien de fois
var _reste := 0.0            # avant que son prochain coup touche
var _attente := 0.0          # avant la prochaine
var _cycle: Array = []       # la suite prévue : [[attaque, sorte], ...]
var _sacs := {}              # couleur -> les attaques pas encore sorties
var _derniere := {}          # sorte -> la dernière sortie du sac
var _lancee := {}            # sorte -> la dernière vraiment lancée
var _suite := {}             # la jaune qui suit une zone : « attaque », « reste », « annoncee »
var _sac_des_zones: Array = []
var _zones_dues := 0         # combien de fois il doit encore casser le sol
var _zones_ici := 0          # combien de fois il l'a cassé depuis la bascule
var _attaques_du_passage := 0
var _refusees: Array = []     # les zones sans issue de ce passage
var _depuis_jaune := JAMAIS  # depuis que la dernière jaune a touché
var _depuis_fantome := JAMAIS  # la même chose, pour celles des fantômes
var _avant_bascule := 0.0
var _avant_grand := 0.0
var _grand_retenu := false   # un grand sort attend qu'il retombe sur la dalle
var _rang_grand := 0
var _scelles := {}           # magie -> secondes sans elle
var _temps := 0.0            # ce qui reste du moment en cours
var _cap_couche := 0.0
var _conseils := {}          # erreur sans prix -> combien de fois
var _sol_parti := ""
var _depuis_sol_parti := JAMAIS
var _pose: Tween
# Le sien : chaque nuage de particules de Godot tire dans le hasard commun. Sans lui, une
# retouche d'allure changerait ses attaques.
var _hasard := RandomNumberGenerator.new()
var _chemin: Array = []       # les points par où il passe pour contourner les trous
var _chemin_de := []         # [la dalle, ses changements] : le sol de ce chemin
var _avant_chemin := 0.0     # il le refait quand le joueur a bougé
var _avant_saut := 0.0
var _place_vue := []         # [la dalle, ses changements, son rayon, sa place] : déjà vérifiés
var _sans_sol_s := 0.0
var _reculs := {}            # joueur -> mètres ajoutés à sa caméra
var _vue_m := 0.0            # la vue recule au moins comme s'il avait cette taille
## Une seule attaque, refaite en boucle (/boucle, essai_mj.gd) : ni bascule, ni grand sort.
## Le sol tombe comme en vrai ; combat_final.gd refait la dalle ensuite. Vide : le vrai combat.
var entrainement := ""
var _doree_due := false      # une jaune d'abord, juste après la bascule (« apres_bascule »)
var _lente := {}             # attaque -> son annonce allongée, s'il y en a une


func _init() -> void:
	_hasard.seed = randi()  # avant super() : son corps a des particules
	super()


func _ready() -> void:
	super()
	add_child(examen)
	for nom: String in MAGIES:
		var magie: Node3D = MAGIES[nom].new()
		magie.name = nom.capitalize()
		magie.sorcier = self
		magie.reglages = reglages[nom]
		magies[nom] = magie
		add_child(magie)
		for attaque: String in magie.attaques("rouge") + magie.attaques("jaune"):
			_magie_de[attaque] = nom


func preparer(les_joueurs: Array, vie: int, les_punitions: Punitions) -> void:
	super(les_joueurs, vie, les_punitions)
	# On passe au travers de lui : il ne pousse personne dans un trou, et qui se tient
	# sur lui n'est pas lancé en l'air quand il change de place.
	for joueur in joueurs:
		add_collision_exception_with(joueur)
	terrain = Terrain.new(reglages_du_geste("bascule"))
	terrain.name = "Terrain"
	terrain.joueurs = joueurs
	terrain.marge_du_corps = float(reglages["deplacement"]["marge_m"])
	get_parent().add_child(terrain)
	terrain.installer(get_parent())
	punitions.emporte = terrain.transporte  # aucun coup, de lui ni des fantômes, pendant le demi-tour
	arches = Arches.new(terrain, reglages["arches"])
	get_parent().add_child(arches)
	saut = Saut.new(self, reglages["deplacement"]["saut"])
	terrain.retournees.connect(_apres_la_bascule)
	terrain.tombe.connect(_punir_la_chute)
	terrain.ilot_detache.connect(func(ilot: Node3D) -> void: noter("un îlot de %.0f m² se détache" % ilot.surface))
	magies["neant"].ecouter(joueurs)


## Les nombres du geste d'essai, sauf ceux que « terrain » ou « regard » remplacent.
func reglages_du_geste(nom: String) -> Dictionary:
	var propres: Dictionary = reglages["terrain" if nom == "bascule" else nom]
	return Gestes.lire_reglages(nom).merged(propres, true)


# --- Ce que le combat final demande ---------------------------------------------

func se_battre() -> void:
	super()
	_relever()
	magies["ombre"].renvoyer_les_ombres()
	var fantomes := _fantomes()
	if fantomes != null:
		fantomes.permis = _fantome_permis
	_sac_des_zones.clear()
	_zones_dues = 0
	_entrer_sur_la_dalle()
	_attente = reglages["rythme"]["debut_s"]
	_avant_bascule = bascule_s()
	_avant_grand = reglages["rythme"]["grand_apres_s"]
	# Le dernier duel part à l'instant de l'explosion, qu'on vient de parer.
	_depuis_jaune = 0.0 if phase() == reglages["phases"].size() - 1 else JAMAIS
	_sacs.clear()
	_cycle = _fiche_de_la_phase().get("ouverture", []).map(func(nom: String) -> Array: return [nom, sorte_de(nom)])


func _cesser() -> void:
	_relever()
	magies["ombre"].renvoyer_les_ombres()
	_scelles.clear()
	terrain.eteindre()
	terrain.finir_le_tour()
	se_placer(terrain.global_position)


# À terre après l'explosion : là où l'on peut venir le frapper.
func tomber() -> void:
	super()
	se_placer(terrain.global_position)


# Debout, sans attaque en cours.
func _relever() -> void:
	_tout_couper()
	if _pose != null:
		_pose.kill()
	examen.annuler()
	moment = Moment.COMBAT


func _interrompre_l_attaque() -> void:
	_sorte = ""
	_suite = {}
	for magie in magies.values():
		magie.interrompre()


func _tout_couper() -> void:
	_sorte = ""
	_suite = {}
	for magie in magies.values():
		magie.couper()
	if saut.couper():
		se_placer(global_position)  # arrêté en plein vol : au sol le plus proche


func phase() -> int:
	return mini(elements.size(), reglages["phases"].size() - 1)


## L'étendue de ses attaques dans ce duel (magie.gd, a_sa_taille).
func ampleur() -> float:
	return float(reglages["ampleur"][phase()])


func _fiche_de_la_phase() -> Dictionary:
	return reglages["phases"][phase()]


## D'une bascule à la suivante, dans ce duel ; 0 : aucune.
func bascule_s() -> float:
	if entrainement != "":
		return 0.0
	return float(reglages["bascule"]["toutes_les_s"][phase()])


## Vrai si le son est parti (un son provisoire n'existe que sur la carte d'essai).
func sonner(cle: String, point: Vector3) -> bool:
	var evenement: String = reglages["sons"].get(cle, "")
	var sons := get_node("/root/Sons")
	if evenement == "" or not sons.evenements.has(evenement):
		return false
	return sons.jouer(evenement, point) != null


## Une ligne dans le journal de partie : « [boss final] Sorcier, phase 3 : neant rouge ».
func noter(texte: String) -> void:
	Punitions.noter("Sorcier, phase %d : %s" % [phase() + 1, texte])


## Une erreur qui ne coûte pas de vie : l'esprit l'explique, s'il est là, avec un
## indice de plus en plus clair. [param erreur] : [esprit, nom], comme pour punir.
func conseiller(erreur: Array) -> void:
	if not erreur[0] in elements:
		return
	_conseils[erreur] = _conseils.get(erreur, 0) + 1
	punitions.voix.dire(erreur[0], erreur[1], _conseils[erreur])


## Pourquoi un joueur vient de tomber, avec les noms des phrases de l'Esprit du vent :
## « bascule », « rayon », « regard », « sol_efface » ou « bord » ; et « implosion ».
func cause_de_chute(joueur: Node3D) -> String:
	if _depuis_sol_parti < float(reglages["cause_de_chute_s"]):
		return _sol_parti
	var ici := (joueur.global_position - terrain.global_position) * Vector3(1, 0, 1)
	return "sol_efface" if ici.length() < float(terrain.reglages["rayon_dalle_m"]) else "bord"


func nom_de_la_chute(joueur: Node3D) -> String:
	var cause := cause_de_chute(joueur)
	var nom := Punitions.nom_de("air", cause)
	return "chute mortelle" if nom == "air/" + cause else "chute mortelle, " + nom


# Un peu avant le combat final, qui le repose au bord : l'Esprit du vent dit ainsi
# pourquoi il est tombé. Sans l'air, tomber tue : c'est le combat final qui s'en charge.
func _punir_la_chute(joueur: Node3D) -> void:
	if "air" in elements:
		punitions.appliquer(joueur, "air", cause_de_chute(joueur), self)


## Le sol prévu par une attaque de zone disparaît.
func effondrer(plan: Terrain.Effondrement, cause := "sol_efface") -> void:
	var part := terrain.effondrer(plan)
	var reste := terrain.parts()
	noter("%.0f %% de la dalle s'effondre, il reste %.0f %% en bas, %.0f %% en haut"
		% [part * 100.0, reste[0] * 100.0, reste[1] * 100.0])
	noter("%s efface %d morceau(x) de sol : %s" % [_attaque, plan.numeros.size(), Array(plan.numeros)])
	sol_parti(cause)
	sol_efface.emit(_attaque, part)


## Du sol vient de disparaître. Si un joueur était dessus : voir cause_de_chute().
func sol_parti(cause: String) -> void:
	for joueur in joueurs:
		if OutilsJoueur.vivant(joueur) and not terrain.porte(joueur.global_position):
			_sol_parti = cause
			_depuis_sol_parti = 0.0


func briser_le_sol(centre: Vector3, duree: float) -> void:
	terrain.eteindre()
	terrain.bas.voler_en_eclats(centre, duree)
	terrain.haut.voler_en_eclats(centre, duree)


func tenir_le_geste() -> void:
	apparence.tenir_le_geste()


# --- Le combat -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if terrain != null:
		terrain.elements = elements  # aussi pendant un passage, quand un élément se pose
		terrain.lourds = [] if moment == Moment.RETOMBE or saut.en_l_air() else [[self, taille * float(reglages["terrain"]["poids_par_metre"])]]
		_reculer_les_vues(delta)
	super(delta)
	if terrain != null:
		_garder_du_sol(delta)  # une de ses attaques vient peut-être de l'emporter


func _exit_tree() -> void:
	for joueur: Node3D in _reculs.keys():
		if is_instance_valid(joueur):
			_poser_le_recul(joueur, 0.0)


func tenir_la_vue(oui: bool) -> void:
	_vue_m = taille if oui else 0.0


# Seulement pour qui est ici : sur une plateforme, la vue reprend sa place.
func _reculer_les_vues(delta: float) -> void:
	var fiche: Dictionary = reglages["camera"]
	for joueur: Node3D in joueurs:
		var ici := joueur.global_position.distance_to(terrain.global_position) < Terrain.LOIN_M
		var voulu := maxf(0.0, maxf(taille, _vue_m) - float(fiche["des_m"])) * float(fiche["recul_par_metre"]) if ici else 0.0
		var avant: float = _reculs.get(joueur, 0.0)
		if avant != voulu:
			_poser_le_recul(joueur, move_toward(avant, voulu, float(fiche["vitesse"]) * delta))


func _poser_le_recul(joueur: Node3D, recul: float) -> void:
	var de_plus: float = recul - _reculs.get(joueur, 0.0)
	joueur.camera_rig.spring_arm.spring_length += de_plus
	joueur.camera_rig.recul_ajoute += de_plus
	_reculs[joueur] = recul


func _attaquer(delta: float) -> void:
	_depuis_jaune += delta
	_depuis_fantome = 0.0 if _fantomes_jaunes().any(func(f: Fantome) -> bool: return f.en_attaque()) \
		else _depuis_fantome + delta
	_depuis_sol_parti += delta
	for nom in _scelles.keys():
		_scelles[nom] -= delta
		if _scelles[nom] <= 0.0:
			_scelles.erase(nom)
	if moment in [Moment.COMBAT, Moment.RETOMBE] and bascule_s() > 0.0:
		_avant_bascule -= delta
	match moment:
		Moment.COMBAT:
			if not terrain.en_retournement:
				_combattre(delta)
		Moment.A_TERRE:
			apparence.rotation.y = _cap_couche
			_temps -= delta
			if _temps <= 0.0:
				_se_relever()


func _combattre(delta: float) -> void:
	_suivre_la_bascule()
	if terrain.en_retournement or magies["neant"].l_occupe():
		return
	_avant_saut -= delta
	if saut.en_cours():
		saut.suivre(delta)
	elif _sorte == "" or not _fiche_de(_attaque).get("immobile", false):
		_marcher(delta)
	_avant_grand -= delta
	if _sorte != "":
		_reste -= delta
		magies[_magie_en_cours].suivre(_attaque, clampf(1.0 - _reste / _temps_de(_attaque)[coup], 0.0, 1.0), delta)
		if not _suite.is_empty():
			_suivre_la_suite(delta)
		if _reste <= 0.0:
			_porter_le_coup()
		return  # ce coup a pu tuer le dernier joueur : la suite à l'image d'après
	_attente -= delta
	if _attente <= 0.0 and moment == Moment.COMBAT and se_bat and not saut.en_cours():
		_choisir()


# Une attaque en plusieurs coups reste « en cours » jusqu'au dernier.
func _porter_le_coup() -> void:
	var temps := _temps_de(_attaque)
	if coup + 1 >= temps.size():
		finir_l_attaque()
	magies[_magie_en_cours].frapper(_attaque)
	coup += 1
	if _sorte != "":  # ce coup n'a rien coupé
		_reste = temps[coup]
	elif not _suite.is_empty():
		_passer_a_la_suite()


## Celle en cours n'aura pas d'autre coup.
func finir_l_attaque() -> void:
	_sorte = ""
	_attente = _souffle()


# Le répit entre deux attaques, plus court à chaque duel. Aucun s'il ne laissait plus le
# temps d'attaquer avant la bascule : on resterait trop longtemps sans rien à faire.
func _souffle() -> float:
	var souffle := float(_fiche_de_la_phase()["souffle_s"])
	return souffle if temps_libre() >= souffle + float(reglages["rythme"]["annonce_s"]) else 0.0


# --- Une jaune à la suite d'une zone -------------------------------------------------------
# Quand la gravité se retourne trop vite, il n'a le temps que d'une attaque, et le sol passe
# toujours d'abord : plus rien ne serait à parer. Alors une jaune s'annonce pendant la fin de la
# zone, et tombe juste après elle : on court, puis on pare.

# Laquelle, choisie quand la zone s'annonce : une autre magie, qui a le temps de finir. De près
# ou de loin, pas la même d'abord ; mais toutes sortent avant de revenir.
func _prevoir_la_suite() -> void:
	var fiche: Dictionary = reglages["rythme"]["suite"]
	var joueur := OutilsJoueur.plus_proche(joueurs, global_position)
	# Juste après une bascule (« apres_bascule ») : elle s'annonce en même temps que la zone, plus longtemps.
	var doree := _doree_due
	_doree_due = false
	var lente := float(reglages["rythme"]["apres_bascule"]["annonce_s"]) if doree else 0.0
	if not (fiche["duels"][phase()] or doree) or _temps_de(_attaque).size() > 1 or joueur == null:
		if doree:
			noter("rien à parer après la bascule : %s ne laisse pas la place" % _attaque)
		return
	var sac: Array = _sacs.get_or_add("jaune", [])
	if sac.is_empty():
		sac.append_array(_attaques("jaune"))
		_melanger(sac)
	var pres: bool = Terrain._a_plat(global_position, joueur.global_position) <= float(fiche["pres_m"])
	var d_abord: Array = fiche["de_pres" if pres else "de_loin"]
	var ensuite: Array = fiche["de_loin" if pres else "de_pres"]
	var place := func(nom: String) -> int: return 0 if nom in d_abord else 2 if nom in ensuite else 1
	var reste := temps_libre() + float(reglages["bascule"]["retard_max_s"]) - (0.0 if doree else float(fiche["apres_s"]))
	# Dorée : son annonce, aussi longue que le temps le permet ; jamais moins que celle d'une autre
	# jaune, et son coup après celui de la zone. Un second coup (deux griffes) fait attendre la bascule.
	var sienne := func(nom: String) -> float:
		return minf(lente, reste - MARGE_S) if doree else float(_temps_de(nom)[0])
	var loge := func(nom: String) -> bool:
		if not doree:
			return duree_de(nom) <= reste
		return sienne.call(nom) >= maxf(float(_temps_de(nom)[0]), _reste + float(fiche["ecart_s"]))
	var choisie := ""
	# La dorée a sa place réservée : si le sac n'en a plus d'une autre magie que la zone, elle
	# prend une des autres du duel.
	for parmi: Array in [sac, _hors_du_sac(sac) if doree else []]:
		for nom: String in parmi:
			if _magie_de[nom] != _magie_de[_attaque] and loge.call(nom) \
					and (choisie == "" or place.call(nom) < place.call(choisie)):
				choisie = nom
		if choisie != "":
			break
	if choisie != "":
		sac.erase(choisie)
		if doree:
			_lente = {choisie: sienne.call(choisie)}
		_suite = {"attaque": choisie, "reste": _temps_de(choisie)[0], "annoncee": false, "doree": doree}
	elif doree:
		noter("rien à parer après la bascule : aucune n'a le temps (avec %s, %.1f s avant la lueur, sac %s)" % [_attaque, reste, sac])


# Elle s'annonce le plus tard possible, pour finir juste avant la lueur de la bascule.
func _suivre_la_suite(delta: float) -> void:
	var fiche: Dictionary = reglages["rythme"]["suite"]
	var nom: String = _suite["attaque"]
	if not _suite["annoncee"]:
		if not _suite["doree"] and (_temps_de(_attaque)[0] - _reste < float(fiche["apres_s"]) or temps_libre() > duree_de(nom)):
			return
		if not _jaune_permise(float(_suite["reste"]) if _suite["doree"] else -1.0) or not _possible(nom) \
				or float(_suite["reste"]) < _reste + float(fiche["ecart_s"]):
			_sacs["jaune"].push_front(nom)  # ce n'est que partie remise
			if _suite["doree"]:
				noter("rien à parer après la bascule : %s" % ("bouclier pas revenu" if not _jaune_permise(float(_suite["reste"])) else "pas le temps"))
			_suite = {}
			return
		_annoncer_la_suite(nom)
		if _suite["doree"]:
			noter("à parer après la bascule : %s, annoncée %.1f s, avec %s" % [nom, float(_suite["reste"]), _attaque])
	_suite["reste"] -= delta
	magies[_magie_de[nom]].suivre(nom, clampf(1.0 - float(_suite["reste"]) / _temps_de(nom)[0], 0.0, 1.0), delta)


# Le temps de l'annoncer, c'est elle l'attaque en cours : la magie et son geste la lisent ainsi.
func _annoncer_la_suite(nom: String) -> void:
	var zone := [_attaque, _reste, _magie_en_cours, magie_d_avant]
	_annoncer(nom)
	_suite["annoncee"] = true
	_attaque = zone[0]
	_sorte = _fiche_de(_attaque)["couleur"]
	_reste = zone[1]
	_magie_en_cours = zone[2]
	magie_d_avant = zone[3]
	_derniere["jaune"] = nom
	_lancee["jaune"] = nom
	_attaques_du_passage += 1


# La zone vient de tomber : il n'y a plus qu'elle.
func _passer_a_la_suite() -> void:
	if _suite["annoncee"]:
		_attaque = _suite["attaque"]
		_retenir(_magie_de[_attaque])
		_sorte = "jaune"
		coup = 0
		_reste = _suite["reste"]
	else:
		_sacs["jaune"].push_front(_suite["attaque"])
	_suite = {}


## L'attaque à parer qui se voit en ce moment, et les secondes avant son coup : [nom, secondes].
## Vide : aucune.
func jaune_annoncee() -> Array:
	if _sorte == "jaune":
		return [_attaque, _reste]
	return [_suite["attaque"], _suite["reste"]] if _suite.get("annoncee", false) else []


func attaque_en_cours() -> String:
	return _attaque


## Secondes avant que son prochain coup touche.
func avant_le_coup() -> float:
	return _reste


func delai_du_coup() -> float:
	if _sorte == "":
		return 0.0
	if _reste > 0.0:
		return _reste
	var temps := _temps_de(_attaque)  # un coup tombe à cette image : le geste vise le suivant
	return temps[coup + 1] if coup + 1 < temps.size() else 0.0


func _fiche_de(attaque: String) -> Dictionary:
	return reglages[_magie_de[attaque]][attaque]


## Les secondes avant chacun de ses coups.
func _temps_de(attaque: String) -> Array:
	var temps: Array = _fiche_de(attaque).get("temps", [reglages["rythme"]["annonce_s"]])
	if _lente.has(attaque):
		temps = temps.duplicate()
		temps[0] = maxf(float(temps[0]), float(_lente[attaque]))
	return temps


func duree_de(attaque: String) -> float:
	return _temps_de(attaque).reduce(func(total: float, s: float) -> float: return total + s, 0.0)


## Le temps qu'il reste avant que la lueur de la prochaine bascule s'allume.
func temps_libre() -> float:
	if bascule_s() <= 0.0:
		return JAMAIS
	return _avant_bascule - float(reglages["bascule"]["annonce_s"])


# Un seul danger à la fois : rien ne part si ça doit finir pendant l'annonce d'une
# bascule. Un grand sort la fait attendre.
func _choisir() -> void:
	if entrainement != "":
		_choisir_l_entrainement()
		return
	# Juste après une bascule, la jaune passe avant un grand sort : il attend la suite du passage.
	if terrain.eclaire() or not _doree_due and _avant_grand <= 0.0 and _au_sol() and _lancer_un_grand():
		return
	_lente = {}
	if _doree_due and not _doit_casser():
		_doree_due = false
		if _lancer_la_doree():
			return
	if _cycle.is_empty():
		_cycle = _tirer_un_cycle()
	if _doit_casser() and _cycle[0][1] != "zone":
		_cycle.push_front(_tirer_une("zone"))
	var voulue: Array = _cycle.pop_front()
	for sorte: String in [voulue[1], "rouge", "jaune", "zone"]:
		if sorte == "jaune" and not _jaune_permise() or sorte == "zone" and not _peut_casser():
			continue
		var nom: String = voulue[0] if sorte == voulue[1] and _possible(voulue[0]) else _une_autre(sorte)
		if nom != "":
			if nom != voulue[0]:  # ce n'est que partie remise
				if sorte == voulue[1] or voulue[1] == "zone":
					_sacs.get_or_add(voulue[1], []).push_front(voulue[0])
					_derniere[voulue[1]] = _lancee.get(voulue[1], "")  # elle n'est pas sortie
				else:
					_cycle.erase([nom, sorte])  # si elle venait juste après, elles changent de place
					_cycle.push_front(voulue)
			_annoncer(nom)
			_derniere[sorte_de(nom)] = nom
			_lancee[sorte_de(nom)] = nom
			_attaques_du_passage += 1
			if sorte_de(nom) == "zone":
				_zones_dues -= 1
				_zones_ici += 1
			return
	_cycle.push_front(voulue)
	_attente = REESSAI_S


# Toujours la même, avec les mêmes règles : une jaune attend le bouclier, une zone attend
# qu'on puisse en sortir.
func _choisir_l_entrainement() -> void:
	if not _magie_de.has(entrainement) or sorte_de(entrainement) == "jaune" and not _jaune_permise() \
			or not _possible(entrainement):
		_attente = REESSAI_S
		return
	_annoncer(entrainement)


# Juste après une bascule, dans les duels où elle revient vite : une jaune d'abord, annoncée
# plus longtemps, le temps de se retrouver à l'envers. La zone vient ensuite. Rien de permis
# (le bouclier pas revenu, un fantôme jaune trop près, plus le temps) : le passage commence
# comme d'habitude.
func _lancer_la_doree() -> bool:
	var fiche: Dictionary = reglages["rythme"]["apres_bascule"]
	var sac: Array = _sacs.get_or_add("jaune", [])
	if sac.is_empty():
		sac.append_array(_attaques("jaune"))
		_melanger(sac)
	if _jaune_permise(float(fiche["annonce_s"])):
		for nom: String in sac + _hors_du_sac(sac):
			_lente = {nom: float(fiche["annonce_s"])}
			if _possible(nom):
				sac.erase(nom)
				_annoncer(nom)
				_derniere["jaune"] = nom
				_lancee["jaune"] = nom
				_attaques_du_passage += 1
				noter("à parer après la bascule : %s, annoncée %.1f s" % [nom, _temps_de(nom)[0]])
				return true
	_lente = {}
	noter("rien à parer après la bascule : %s" % ("bouclier pas revenu" if not _jaune_permise(float(fiche["annonce_s"]))
		else "aucune n'a le temps (%.1f s avant la lueur)" % temps_libre()))
	return false


# Les jaunes du duel qui ne sont plus dans le sac, sauf la dernière parue : celle d'après la
# bascule passe avant le sac.
func _hors_du_sac(sac: Array) -> Array:
	return _attaques("jaune").filter(func(nom: String) -> bool: return nom not in sac and nom != _lancee.get("jaune", ""))


# Une à esquiver et une à parer, qui ne cassent rien. Celles qui cassent le sol viennent en
# plus, à leur heure : _doit_casser().
func _tirer_un_cycle() -> Array:
	var cycle := [_tirer_une("rouge"), _tirer_une("jaune")]
	_melanger(cycle)
	return cycle


# Un passage commence, d'une bascule à la suivante. Ce qu'il n'a pas cassé au précédent reste
# dû : le nombre de zones du duel ne change pas, seulement la dalle où elles tombent.
func _entrer_sur_la_dalle() -> void:
	var rythme: Dictionary = reglages["rythme"]
	_attente = 0.0
	_attaques_du_passage = 0
	_zones_ici = 0
	_refusees.clear()
	_zones_dues = mini(_zones_dues + _tirer(_sac_des_zones, rythme["zones_par_passage"][phase()], -1), int(rythme["zones_dues_max"]))


# Les deux dalles s'usent autant : si celle-ci est déjà plus cassée que l'autre, il attend la
# bascule, et la prochaine zone tombe sur l'autre.
func _peut_casser() -> bool:
	var rythme: Dictionary = reglages["rythme"]
	if _zones_dues <= 0 or _zones_ici >= int(rythme["zones_max"]):
		return false
	var restes := terrain.parts()
	return bascule_s() <= 0.0 or restes[0] >= restes[1] - float(rythme["ecart_max"])


# Il casse d'abord le sol où l'on arrive. S'il doit le casser deux fois, une autre attaque
# passe entre les deux, sauf si la bascule est trop proche.
func _doit_casser() -> bool:
	var pour_deux := 2.0 * float(reglages["rythme"]["annonce_s"]) - float(reglages["bascule"]["retard_max_s"])
	return _peut_casser() and (_attaques_du_passage % 2 == 0 or temps_libre() < pour_deux)


func _tirer_une(sorte: String) -> Array:
	var contenu := []
	for nom: String in _attaques(sorte):
		for fois in int(_fiche_de(nom).get("fois", 1)):
			contenu.append(nom)
	_derniere[sorte] = _tirer(_sacs.get_or_add(sorte, []), contenu, _derniere.get(sorte, ""))
	return [_derniere[sorte], sorte]


func _melanger(liste: Array) -> void:
	for i in range(liste.size() - 1, 0, -1):
		var j := _hasard.randi_range(0, i)
		var lui: Variant = liste[i]
		liste[i] = liste[j]
		liste[j] = lui


# Au sort, sans remise : tout sort avant de revenir. Pas deux fois de suite la même
# chose : s'il ne reste qu'elle dans le sac, on le remplit déjà.
func _tirer(sac: Array, contenu: Array, avant: Variant) -> Variant:
	if not sac.any(func(chose: Variant) -> bool: return chose != avant):
		var neufs := contenu.duplicate()
		_melanger(neufs)
		sac.append_array(neufs)
	for i in sac.size():
		if sac[i] != avant:
			return sac.pop_at(i)
	return sac.pop_front()


## « zone » (elle casse le sol), « rouge » (elle ne le casse pas là où elle tombe) ou « jaune ».
func sorte_de(attaque: String) -> String:
	return "zone" if _fiche_de(attaque).get("efface", false) else _fiche_de(attaque)["couleur"]


## Celles de cette sorte dont il se sert dans ce duel.
func _attaques(sorte: String) -> Array:
	return _magie_de.keys().filter(func(nom: String) -> bool:
		return _magie_de[nom] in _fiche_de_la_phase()["magies"] and sorte_de(nom) == sorte)


func _annoncer(attaque: String) -> void:
	_attaque = attaque
	_retenir(_magie_de[attaque])
	_sorte = _fiche_de(attaque)["couleur"]
	coup = 0
	_reste = _temps_de(attaque)[0]
	_retenir_la_bascule(duree_de(attaque))
	if _sorte == "jaune":
		_depuis_jaune = -_reste
	_faites[attaque] = _faites.get(attaque, 0) + 1
	sonner(_sorte, global_position)
	noter("%s (%s, %s)" % [nom_lisible(attaque), _magie_en_cours, _sorte])
	var fiche := _fiche_de(attaque)
	# Pris dans un trou, c'est l'Esprit du vent qui punit : la chute porte le nom de l'attaque.
	if fiche.get("chute", not fiche.has("erreur")):
		_suivre_au_journal(["air", attaque], duree_de(attaque) + LE_TEMPS_DE_TOMBER_S)
	else:
		_suivre_au_journal(fiche["erreur"], duree_de(attaque) + 0.5)
	magies[_magie_en_cours].annoncer(attaque)
	if sorte_de(attaque) == "zone":
		_prevoir_la_suite()


# Au journal de partie : lancée, puis touchée ou évitée. Le même nom que la punition (punitions.gd).
func _suivre_au_journal(erreur: Array, dans_s: float) -> void:
	var debug := get_node("/root/Debug")
	if debug.has_method("noter_attaque"):  # sur main depuis #665
		debug.noter_attaque(self, Punitions.nom_de(erreur[0], erreur[1]), dans_s)


## Son nom dans les journaux, s'il en a un (commun.json), sinon son identifiant.
func nom_lisible(attaque: String) -> String:
	var erreur: Array = _fiche_de(attaque).get("erreur", [])
	var nom: String = "" if erreur.is_empty() else Punitions.nom_de(erreur[0], erreur[1])
	return attaque if nom == "" or nom == "%s/%s" % erreur else nom


# Elle ne s'annonce pas avant la fin de ce qui commence.
func _retenir_la_bascule(duree: float) -> void:
	_avant_bascule = maxf(_avant_bascule, duree + float(reglages["bascule"]["annonce_s"]))


func _retenir(nom: String) -> void:
	magie_d_avant = _magie_en_cours if _magie_en_cours != "" else nom
	_magie_en_cours = nom


# Le bouclier dure 2 s et met 5 s à revenir, et les fantômes ont aussi des attaques
# jaunes : trop près d'une autre, avant ou après, personne ne pourrait la parer.
# [param annonce] : la sienne, si elle est plus longue que d'habitude (« apres_bascule »).
func _jaune_permise(annonce := -1.0) -> bool:
	var ecart: float = reglages["rythme"]["entre_deux_jaunes_s"]
	return minf(_depuis_jaune, _depuis_fantome) + (annonce if annonce >= 0.0 else float(reglages["rythme"]["annonce_s"])) >= ecart \
		and _fantomes_jaunes().all(func(fantome: Fantome) -> bool:
			return not fantome.en_attaque() and fantome.get_parent().avant_son_tour(fantome.element) >= ecart)


# --- Ce que ton ombre lit de lui (ton_ombre.gd) ------------------------------------

## Le sol que l'attaque annoncée va emporter, ou null.
func zone_annoncee() -> Terrain.Effondrement:
	return magies[_magie_en_cours].plan_annonce() if _sorte == "rouge" else null


## Secondes avant son prochain coup à parer. INF : aucun n'est annoncé.
func pare_dans() -> float:
	return _reste if _sorte == "jaune" else INF


func jaune_permise() -> bool:
	return _jaune_permise()


## Secondes avant le prochain demi-tour ; 0 pendant ; INF : aucun dans ce duel.
func avant_la_bascule() -> float:
	if bascule_s() <= 0.0:
		return INF
	if terrain.en_retournement:
		return 0.0
	return _avant_bascule + (maxf(_temps, 0.0) if moment == Moment.A_TERRE else 0.0)


## Un coup à parer tombera dans [param secondes] : ses propres jaunes l'attendent.
func retenir_les_jaunes(secondes: float) -> void:
	_depuis_jaune = -secondes


func _fantomes_jaunes() -> Array:
	var fantomes := _fantomes()
	if fantomes == null:
		return []
	return reglages["rythme"]["fantomes_jaunes"].map(fantomes.de).filter(func(f: Fantome) -> bool: return f != null)


func _fantomes() -> Node3D:
	var combat := get_tree().get_first_node_in_group("boss_final")
	return combat.get("fantomes") if combat != null else null


# Pendant le demi-tour, le joueur est emporté : aucun coup ne doit tomber à ce moment.
# Et une attaque jaune attend que le bouclier soit revenu.
func _fantome_permis(element: String) -> bool:
	if se_bat and element in reglages["rythme"]["fantomes_jaunes"] and _depuis_jaune \
			+ float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"]) < float(reglages["rythme"]["entre_deux_jaunes_s"]):
		return false
	if not reglages["bascule"]["fantomes_attendent"] or bascule_s() <= 0.0:
		return true
	var avant := _avant_bascule
	if moment == Moment.A_TERRE:
		avant += maxf(_temps, 0.0)  # d'ici là, la bascule attend
	return not terrain.en_retournement and avant >= float(reglages["bascule"]["fantomes_s"][element])


func _possible(attaque: String) -> bool:
	var nom: String = _magie_de[attaque]
	# Une zone en deux coups (la croix) ne laisse pas de place à la jaune d'après la bascule.
	if _doree_due and sorte_de(attaque) == "zone" and _temps_de(attaque).size() > 1:
		return false
	return not _scelles.has(nom) and temps_libre() + float(reglages["bascule"]["retard_max_s"]) >= _avant_la_lueur(attaque) \
		and (not _fiche_de(attaque).get("sans_le_ver", false) or _ver_loin(duree_de(attaque))) \
		and magies[nom].prete(attaque) and _laisse_une_issue(attaque)


# Ce qui doit tomber avant la lueur de la bascule : tout, sauf pour la jaune d'après la bascule
# (« apres_bascule ») : son premier coup, la bascule attend les autres (les deux griffes).
func _avant_la_lueur(attaque: String) -> float:
	return float(_temps_de(attaque)[0]) if _lente.has(attaque) else duree_de(attaque)


# Dur, mais toujours possible : il ne casse pas tout le sol qu'un joueur peut atteindre. Il
# essaie alors une autre zone, moins large. Sauf au dernier assaut, où certaines sont faites
# pour qu'on ne puisse presque plus en sortir.
func _laisse_une_issue(attaque: String) -> bool:
	var magie: Node3D = magies[_magie_de[attaque]]
	var dernier_assaut: bool = phase() == reglages["phases"].size() - 1
	if dernier_assaut and attaque in reglages["rythme"]["issue"]["sauf_au_dernier_assaut"]:
		return true
	if sorte_de(attaque) != "zone" or magie.vivants().all(magie.laisse_une_issue.bind(attaque)):
		return true
	if not attaque in _refusees:  # il réessaie plusieurs fois par seconde
		_refusees.append(attaque)
		sans_issue[attaque] = sans_issue.get(attaque, 0) + 1
		noter("zone remplacée : le joueur n'aurait pas pu sortir de « %s »" % attaque)
	return false


# Le fantôme du Ver oblige à ne plus bouger ; ces attaques-là obligent à bouger au bon
# moment. Les deux ensemble seraient impossibles à éviter.
func _ver_loin(duree: float) -> bool:
	var fantomes := _fantomes()
	var ver: Fantome = fantomes.de("terre") if fantomes != null else null
	if ver == null:
		return true
	var fin := duree + float(reglages["rythme"]["apres_le_ver_s"])
	return not ver.en_attaque() and fantomes.avant_son_tour("terre") + float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"]) >= fin


# Une autre que celle prévue : si possible pas celle qui vient de servir, et celle qui a
# le moins servi.
func _une_autre(sorte: String) -> String:
	var autres := _attaques(sorte)
	_melanger(autres)
	autres.sort_custom(func(a: String, b: String) -> bool: return _faites.get(a, 0) < _faites.get(b, 0))
	var derniere: String = _lancee.get(sorte, "")
	autres.erase(derniere)
	for nom: String in autres:
		if _possible(nom):
			return nom
	return derniere if derniere in _attaques(sorte) and _possible(derniere) else ""


# Un grand sort ne part que si tous ont les pieds sur la dalle : après une bascule, son annonce
# commence quand le dernier y retombe, pas pendant qu'il tombe.
func _au_sol() -> bool:
	var tombent: Array = joueurs.filter(func(joueur: Node3D) -> bool: return OutilsJoueur.vivant(joueur) and not joueur.is_on_floor())
	if not tombent.is_empty() and not _grand_retenu:
		noter("grand sort retenu : le héros tombe encore, en %s" % tombent[0].global_position.snappedf(0.1))
	_grand_retenu = not tombent.is_empty()
	return tombent.is_empty()


func _lancer_un_grand() -> bool:
	var grands: Array = _fiche_de_la_phase()["grands"]
	for i in grands.size():
		var nom: String = grands[(_rang_grand + i) % grands.size()]
		if not _scelles.has(nom) and magies[nom].lancer_le_grand():
			_rang_grand += i + 1
			_retenir_la_bascule(magies[nom].duree_du_grand())
			_avant_grand = _hasard.randf_range(reglages["rythme"]["grand_toutes_les_s"][0], reglages["rythme"]["grand_toutes_les_s"][1])
			_retenir(nom)
			noter("grand sort : %s" % nom)
			if nom == "neant":
				_suivre_au_journal(["air", "regard"], magies[nom].duree_du_grand() + LE_TEMPS_DE_TOMBER_S)
			return true
	return false


## Vrai tant qu'un sceau paré lui retire cette magie.
func a_perdu(nom: String) -> bool:
	return _scelles.has(nom)


## Un sceau paré : [param nom] lui est retirée 10 s.
func sceller(nom: String) -> void:
	_scelles[nom] = float(reglages["neant"]["sceau"]["duree_s"])
	magies[nom].couper()
	noter("sceau paré, il perd %s" % nom)


# Il vient au contact : c'est ce qui permet de l'attirer là où rien ne luit.
func _marcher(delta: float) -> void:
	var fiche: Dictionary = reglages["deplacement"]
	_avant_chemin -= delta
	if terrain.eclaire() and _avant_bascule <= float(reglages["bascule"]["fige_avant_s"]):
		return
	var but := _ou_aller()
	if but != Vector3.INF:
		_avancer_vers(but, float(fiche["vitesse"]) * delta)


# Devant le joueur le plus proche, à sa distance. INF : il y est déjà, ou il n'y a personne.
func _ou_aller() -> Vector3:
	var fiche: Dictionary = reglages["deplacement"]
	var joueur := OutilsJoueur.plus_proche(joueurs, global_position)
	if joueur == null:
		return Vector3.INF
	var centre := terrain.global_position
	var vers := (joueur.global_position - global_position) * Vector3(1, 0, 1)
	var voulue: float = float(fiche["distance"]) + float(fiche["distance_par_metre"]) * taille
	if vers.length() <= voulue:
		return Vector3.INF
	var but := global_position + vers.normalized() * (vers.length() - voulue)
	return centre + ((but - centre) * Vector3(1, 0, 1)).limit_length(float(fiche["rayon_max"]))


# --- Sa place : du sol sous tout son corps -----------------------------------------------

## Le rayon de sol qu'il cherche : son corps, et un peu de marge pour tourner aux angles. Il
## ne se tient ni au-delà du bord, ni au-dessus d'un trou.
func largeur_au_sol() -> float:
	return rayon_corps + float(reglages["deplacement"]["marge_m"])


## Il se met à la place la plus proche de [param but] où il tient tout entier, à
## [param ecart] m des joueurs si c'est possible. S'il n'y en a plus à sa taille, là où il
## dépasse le moins. [param fixe] : pas sur un îlot qui flotte.
func se_placer(but: Vector3, ecart := 0.0, fixe := false) -> void:
	for essai: Array in [[largeur_au_sol(), ecart], [largeur_au_sol(), 0.0], [rayon_corps, 0.0],
			[rayon_corps * 0.7, 0.0], [rayon_corps * 0.4, 0.0], [0.0, 0.0]]:
		var place := terrain.place_du_corps(but, essai[0], essai[1], Vector3.INF, fixe)
		if place != Vector3.INF:
			_reparaitre(place)
			return


# De tout près, il glisse ; plus loin, il se téléporte.
func _reparaitre(place: Vector3) -> void:
	var loin := global_position.distance_to(place)
	global_position = place
	if loin > UN_PAS_M:
		reset_physics_interpolation()
		Bouffee.souffler(get_parent(), place + Vector3.UP * taille / 2.0, taille, reglages["bouffee"])


# Le sol vient de partir sous lui, ou il a grandi : il se replace aussitôt.
func _garder_du_sol(delta: float) -> void:
	if terrain.en_retournement or en_saut():
		_sans_sol_s = 0.0
		return
	_sans_sol_s = 0.0 if terrain.tient(global_position, 0.0) else _sans_sol_s + delta
	if _sans_sol_s > FILET_S:  # ne doit jamais servir
		_sans_sol_s = 0.0
		noter("ERREUR : plus de sol sous lui, il revient au milieu")
		se_placer(terrain.global_position)
	if moment != Moment.RETOMBE and _place_vue != [terrain.bas, terrain.bas.changements, rayon_corps, global_position]:
		if not terrain.tient(global_position, rayon_corps):
			se_placer(global_position)
		_place_vue = [terrain.bas, terrain.bas.changements, rayon_corps, global_position]


# Tout droit, ou en contournant les trous qu'il y a à cet instant. Sans chemin jusque-là, il
# va où il en serait le plus près : à pied s'il le peut, sinon en sautant.
func _avancer_vers(but: Vector3, pas: float) -> void:
	var sol := [terrain.bas, terrain.bas.changements]
	if _avant_chemin <= 0.0 or sol != _chemin_de:
		_avant_chemin = CHEMIN_S
		_chemin_de = sol
		_chemin = terrain.chemin_du_corps(global_position, but, largeur_au_sol())
		var place := ou_aller_au_plus_pres() if _chemin.is_empty() else Vector3.INF
		if place != Vector3.INF:
			_chemin = terrain.chemin_du_corps(global_position, place, largeur_au_sol())
	if _chemin.is_empty():
		_sauter_le_trou()
		return
	var la: Vector3 = _chemin[0]
	var devant := global_position.move_toward(Vector3(la.x, global_position.y, la.z), pas)
	devant.y = terrain.hauteur_du_sol(devant)
	if terrain.tient(devant, rayon_corps):
		global_position = devant
		if Terrain._a_plat(devant, la) < 0.001 and _chemin.size() > 1:
			_chemin.pop_front()


# Entre deux attaques seulement, et s'il a ensuite le temps d'attaquer avant la bascule.
func _sauter_le_trou() -> void:
	if _sorte != "" or _avant_saut > 0.0:
		return
	_avant_saut = SAUT_S
	var place := ou_aller_au_plus_pres()
	if place != Vector3.INF and temps_libre() >= saut.duree_vers(place) + float(reglages["rythme"]["annonce_s"]):
		saut.commencer()


## Quand un trou les sépare : une place sur le même morceau de sol que le joueur s'il y tient
## tout entier, sinon au plus près. INF : il ne s'en approcherait pas d'au moins « passage_m ».
func ou_aller_au_plus_pres() -> Vector3:
	var but := _ou_aller()
	if but == Vector3.INF:
		return Vector3.INF
	var fiche: Dictionary = reglages["deplacement"]
	var lui := OutilsJoueur.plus_proche(joueurs, global_position).global_position
	for chez: Vector3 in [lui, Vector3.INF]:
		var place := terrain.place_du_corps(but, largeur_au_sol(), rayon_corps + float(fiche["marge_m"]), chez)
		if place != Vector3.INF and Terrain._a_plat(global_position, lui) - Terrain._a_plat(place, lui) >= float(fiche["passage_m"]):
			return place
	return Vector3.INF


## Vrai s'il est en l'air entre deux morceaux de sol : il ne pèse sur aucun.
func en_saut() -> bool:
	return saut.en_l_air()


# --- La bascule --------------------------------------------------------------------

func _suivre_la_bascule() -> void:
	if bascule_s() <= 0.0:
		return
	# Étourdi, un joueur ne peut pas courir vers le violet : elle l'attend.
	if joueurs.any(func(joueur: Node3D) -> bool:
			return OutilsJoueur.vivant(joueur) and Etourdissement.est_etourdi(joueur)):
		_avant_bascule = maxf(_avant_bascule, float(reglages["bascule"]["annonce_s"]))
	if _avant_bascule <= float(reglages["bascule"]["annonce_s"]) and not terrain.eclaire():
		if _scelles.has("vide"):
			_avant_bascule += bascule_s()  # celle-ci n'a pas lieu
			return
		_interrompre_l_attaque()
		terrain.eclairer()
		_retenir("vide")
		sonner("bascule_annonce", global_position)
		jouer("sort")
	if _avant_bascule <= 0.0:
		_avant_bascule = bascule_s()
		sonner("bascule", global_position)
		var emportes: Array = joueurs.filter(OutilsJoueur.vivant)
		var regard: Vector3 = -emportes[0].camera_rig.global_basis.z
		terrain.basculer(emportes + magies["ombre"].ombres + [self], regard)


func _apres_la_bascule() -> void:
	if not se_bat or moment != Moment.COMBAT:
		return
	noter("bascule %d" % terrain.fois)
	magies["ombre"].apres_la_bascule()
	_entrer_sur_la_dalle()
	_doree_due = bool(reglages["rythme"]["apres_bascule"]["duels"][phase()])
	sol_parti("bascule")
	moment = Moment.RETOMBE
	# Sur du sol plein, même s'il n'y en a pas juste en face : lui ne tombe jamais.
	var place := terrain.place_du_corps(global_position, largeur_au_sol())
	if place == Vector3.INF:
		place = Vector3(global_position.x, terrain.hauteur_du_sol(global_position), global_position.z)
	_pose = create_tween()
	_pose.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_pose.tween_property(self, "global_position", place,
		float(reglages["bascule"]["retombe_s"])).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_pose.tween_callback(func() -> void:
		moment = Moment.COMBAT
		jouer("attente"))


# --- À terre, ton ombre retournée contre lui ------------------------------------------------

## À terre, sans défense : l'examen des dégâts.
func se_coucher() -> void:
	_tout_couper()
	moment = Moment.A_TERRE
	_temps = reglages["a_terre"]["duree_s"]
	_cap_couche = apparence.rotation.y
	jouer("a_terre")
	examen.ouvrir(self, _temps, ReglagesBossFinal.SORCIER)
	noter("à terre")
	a_terre.emit()


func _se_relever() -> void:
	var reussi := examen.avance() >= 1.0
	_relever()
	_attente = reglages["rythme"]["debut_s"]
	jouer("attente")
	noter("il se relève, examen %s" % ("réussi" if reussi else "raté"))
	if not reussi:
		conseiller(["feu", "sorcier_debout"])
	releve.emit(reussi)
