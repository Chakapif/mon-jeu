extends SorcierCombat
## =============================================================================
## sorcier_neant.gd — Le Sorcier dans le Néant : l'ombre, le vide et le néant
## =============================================================================
## Racine de scenes/boss_final/sorcier/sorcier.tscn. Ici, seulement QUAND : le rythme
## des attaques, l'horloge de la bascule, le tour des grands sorts, et ce qui lui
## arrive quand un grand sort se retourne contre lui. COMMENT chaque attaque marche
## est dans sa magie (ombre.gd, vide.gd, neant.gd).
##
## Quelle magie à quelle phase, à quel rythme : « phases » et « rythme » de
## sorcier.json. Une phase = le nombre d'éléments posés dans le Néant.
##
##   COMBAT    il attaque et marche vers le joueur
##   RETOMBE   il se pose après une bascule
##   CHUTE     il n'avait pas de dalle au-dessus, ou il a été privé de son sol
##   A_TERRE   8 s pour le frapper : un examen des dégâts

enum Moment { COMBAT, RETOMBE, CHUTE, A_TERRE }

## Il est à terre, puis il se relève ([param reussi] : l'examen des dégâts).
signal a_terre
signal releve(reussi: bool)

const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const Gestes := preload("res://scripts/gestes_boss.gd")
const MAGIES := {
	"ombre": preload("res://scripts/boss_final/sorcier/ombre.gd"),
	"vide": preload("res://scripts/boss_final/sorcier/vide.gd"),
	"neant": preload("res://scripts/boss_final/sorcier/neant.gd"),
}
const GRAVITE := 18.0
const JAMAIS := 1000.0

var reglages: Dictionary = ReglagesBossFinal.lire("sorcier")
var terrain: Terrain
var magies := {}
var examen := ExamenDegats.new()
var moment := Moment.COMBAT
## La magie de l'attaque d'avant celle en cours : c'est elle qu'un sceau paré efface.
var magie_d_avant := ""

var _magie_en_cours := ""
var _sorte := ""             # couleur de l'attaque annoncée, "" sinon
var _attaque := ""           # son nom, dans sorcier.json
var _faites := {}            # nom -> combien de fois
var _reste := 0.0            # avant qu'elle touche
var _attente := 0.0          # avant la prochaine
var _cycle: Array = []       # la suite prévue : [[magie, couleur], ...], une jaune à la fin
var _sac_des_magies: Array = []
var _sac_des_rouges: Array = []
var _rouges := 0             # combien de rouges dans le dernier cycle tiré
var _depuis_jaune := JAMAIS  # depuis que la dernière jaune a touché
var _depuis_fantome := JAMAIS  # la même chose, pour celles des fantômes
var _avant_bascule := 0.0
var _avant_grand := 0.0
var _rang_grand := 0
var _scelles := {}           # magie -> secondes sans elle
var _temps := 0.0            # ce qui reste du moment en cours
var _vitesse_de_chute := 0.0
var _cap_couche := 0.0
var _conseils := {}          # erreur sans prix -> combien de fois
var _sol_parti := ""
var _depuis_sol_parti := JAMAIS
var _pose: Tween
var _reculs := {}            # joueur -> mètres ajoutés à sa caméra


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


func preparer(les_joueurs: Array, vie: int, les_punitions: Punitions) -> void:
	super(les_joueurs, vie, les_punitions)
	# On passe au travers de lui : il ne pousse personne dans un trou, et qui se tient
	# sur lui n'est pas lancé en l'air quand il change de place.
	for joueur in joueurs:
		add_collision_exception_with(joueur)
	terrain = Terrain.new(reglages_du_geste("bascule"))
	terrain.name = "Terrain"
	terrain.joueurs = joueurs
	get_parent().add_child(terrain)
	terrain.installer(get_parent())
	terrain.retournees.connect(_apres_la_bascule)
	terrain.tombe.connect(_punir_la_chute)
	magies["neant"].ecouter(joueurs)
	var combat := get_tree().get_first_node_in_group("boss_final")
	if combat != null and combat.has_signal("etape_changee"):
		combat.connect("etape_changee", _garder_le_passage_au_sec.bind(combat), CONNECT_DEFERRED)


## Les nombres du geste d'essai, sauf ceux que « terrain » ou « regard » remplacent.
func reglages_du_geste(nom: String) -> Dictionary:
	var propres: Dictionary = reglages["terrain" if nom == "bascule" else nom]
	return Gestes.lire_reglages(nom).merged(propres, true)


# Le portail de couleur s'ouvre à un endroit fixe : s'il n'y a plus de sol là, ou si le
# joueur ne peut plus y aller, il est mis à la place la plus proche où il le peut.
func _garder_le_passage_au_sec(_etape: int, combat: Node) -> void:
	var passage: Node3D = combat.get("passage")
	var vivants := joueurs.filter(OutilsJoueur.vivant)
	if not is_instance_valid(passage) or passage.is_queued_for_deletion() or vivants.is_empty():
		return
	var la := passage.global_position
	var place := terrain.place_a_portee(la, vivants[0].global_position)
	if place == Vector3.INF or terrain.entoure(terrain.bas, terrain.bas.to_local(la)) \
			and la.distance_to(place) < float(terrain.reglages["saut_sur_m"]) / 2.0:
		return
	passage.global_position = Vector3(place.x, terrain.global_position.y, place.z)
	noter("passage déplacé de %.0f m : le sol manquait" % la.distance_to(place))


# --- Ce que le combat final demande ---------------------------------------------

func se_battre() -> void:
	super()
	_relever()
	_attente = reglages["rythme"]["debut_s"]
	_avant_bascule = reglages["bascule"]["toutes_les_s"]
	_avant_grand = reglages["rythme"]["grand_apres_s"]
	_depuis_jaune = JAMAIS
	_cycle.clear()
	_sac_des_magies.clear()


func _cesser() -> void:
	_relever()
	_scelles.clear()
	terrain.eteindre()
	terrain.finir_le_tour()
	global_position = terrain.global_position


# À terre après l'explosion : là où l'on peut venir le frapper.
func tomber() -> void:
	super()
	var place := terrain.place_sure(terrain.global_position)
	if place != Vector3.INF:
		global_position = Vector3(place.x, terrain.global_position.y, place.z)


# Debout, sans attaque en cours.
func _relever() -> void:
	_tout_couper()
	if _pose != null:
		_pose.kill()
	if moment == Moment.CHUTE and se_bat:
		touchable = true
	examen.annuler()
	moment = Moment.COMBAT


func _tout_couper() -> void:
	_sorte = ""
	for magie in magies.values():
		magie.couper()


func phase() -> int:
	return mini(elements.size(), reglages["phases"].size() - 1)


func sonner(cle: String, point: Vector3) -> void:
	var evenement: String = reglages["sons"].get(cle, "")
	if evenement != "":
		get_node("/root/Sons").jouer(evenement, point)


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
## « bascule », « rayon », « regard », « sol_efface » ou « bord ».
func cause_de_chute(joueur: Node3D) -> String:
	if _depuis_sol_parti < float(reglages["cause_de_chute_s"]):
		return _sol_parti
	var ici := (joueur.global_position - terrain.global_position) * Vector3(1, 0, 1)
	return "sol_efface" if ici.length() < float(terrain.reglages["rayon_dalle_m"]) else "bord"


# Un peu avant le combat final, qui le repose au bord : l'Esprit du vent dit ainsi
# pourquoi il est tombé. Sans l'air, tomber tue : c'est le combat final qui s'en charge.
func _punir_la_chute(joueur: Node3D) -> void:
	if "air" in elements:
		punitions.appliquer(joueur, "air", cause_de_chute(joueur), self)


## Du sol vient de disparaître. Si un joueur était dessus : voir cause_de_chute().
func sol_parti(cause: String) -> void:
	for joueur in joueurs:
		if OutilsJoueur.vivant(joueur) and not terrain.porte(joueur.global_position):
			_sol_parti = cause
			_depuis_sol_parti = 0.0


func tenir_le_geste() -> void:
	apparence.tenir_le_geste()


# --- Le combat -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if terrain != null:
		terrain.elements = elements  # aussi pendant un passage, quand un élément se pose
		_reculer_les_vues(delta)
	super(delta)


func _exit_tree() -> void:
	for joueur: Node3D in _reculs.keys():
		if is_instance_valid(joueur):
			_poser_le_recul(joueur, 0.0)


# Seulement pour qui est ici : sur une plateforme, la vue reprend sa place.
func _reculer_les_vues(delta: float) -> void:
	var fiche: Dictionary = reglages["camera"]
	for joueur: Node3D in joueurs:
		var ici := joueur.global_position.distance_to(terrain.global_position) < Terrain.LOIN_M
		var voulu := maxf(0.0, taille - float(fiche["des_m"])) * float(fiche["recul_par_metre"]) if ici else 0.0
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
	match moment:
		Moment.COMBAT:
			if not terrain.en_retournement:
				_combattre(delta)
		Moment.CHUTE:
			_vitesse_de_chute += GRAVITE * delta
			global_position.y -= _vitesse_de_chute * delta
			_temps -= delta
			if _temps <= 0.0:
				_ressortir()
		Moment.A_TERRE:
			apparence.rotation.y = _cap_couche
			_temps -= delta
			if _temps <= 0.0:
				_se_relever()


func _combattre(delta: float) -> void:
	_suivre_la_bascule(delta)
	if terrain.en_retournement or magies["neant"].l_occupe():
		return
	_marcher(delta)
	_avant_grand -= delta
	if _sorte != "":
		_reste -= delta
		var annonce: float = reglages["rythme"]["annonce_s"]
		magies[_magie_en_cours].suivre(_attaque, clampf(1.0 - _reste / annonce, 0.0, 1.0), delta)
		if _reste > 0.0:
			return
		_sorte = ""
		magies[_magie_en_cours].frapper(_attaque)
		return  # ce coup a pu tuer le dernier joueur : la suite à l'image d'après
	_attente -= delta
	if _attente <= 0.0 and moment == Moment.COMBAT and se_bat:
		_choisir()


## Le temps qu'il reste avant que la lueur de la prochaine bascule s'allume.
func temps_libre() -> float:
	if not reglages["phases"][phase()]["bascule"]:
		return JAMAIS
	return _avant_bascule - float(reglages["bascule"]["annonce_s"])


# Un seul danger à la fois : rien ne part si ça doit finir pendant l'annonce d'une
# bascule.
func _choisir() -> void:
	if _avant_grand <= 0.0 and _lancer_un_grand():
		return
	if temps_libre() < float(reglages["rythme"]["annonce_s"]):
		return
	if _cycle.is_empty():
		_cycle = _tirer_un_cycle()
	var voulue: Array = _cycle.pop_front()
	for sorte: String in [voulue[1], "rouge", "jaune"]:
		if sorte == "jaune" and not _jaune_permise():
			continue
		var nom: String = voulue[0]
		if not _disponible(nom, sorte):
			nom = _magie_pour(sorte)
		if nom != "":
			if sorte != voulue[1]:
				_cycle.push_front(voulue)  # ce n'est que partie remise
			_annoncer(nom, sorte)
			return
	_cycle.push_front(voulue)


# Des rouges, puis une jaune. Jamais autant de rouges que la fois d'avant : deux cycles
# de suite ne se ressemblent donc jamais.
func _tirer_un_cycle() -> Array:
	var poids: Dictionary = reglages["phases"][phase()]["magies"]
	var contenu: Array = []
	for nom: String in poids:
		for i in int(poids[nom]):
			contenu.append(nom)
	_rouges = _tirer(_sac_des_rouges, reglages["rythme"]["rouges_par_cycle"], _rouges)
	var cycle := []
	var avant := ""
	for i in _rouges + 1:
		avant = _tirer(_sac_des_magies, contenu, avant)
		cycle.append([avant, "rouge" if i < _rouges else "jaune"])
	return cycle


# Au sort, sans remise : tout sort avant de revenir. Pas deux fois de suite la même
# chose, si on peut l'éviter.
func _tirer(sac: Array, contenu: Array, avant: Variant) -> Variant:
	if sac.is_empty():
		sac.append_array(contenu)
		sac.shuffle()
	for i in sac.size():
		if sac[i] != avant:
			return sac.pop_at(i)
	return sac.pop_front()


func _annoncer(nom: String, sorte: String) -> void:
	var annonce: float = reglages["rythme"]["annonce_s"]
	_retenir(nom)
	_sorte = sorte
	_reste = annonce
	if sorte == "jaune":
		_depuis_jaune = -annonce
	sonner(sorte, global_position)
	_attaque = _prochaine_attaque(nom, sorte)
	noter("%s (%s, %s)" % [_attaque, nom, sorte])
	magies[nom].annoncer(_attaque)


# Celle qui a le moins servi ; au hasard si plusieurs sont à égalité.
func _prochaine_attaque(nom: String, sorte: String) -> String:
	var choix: Array = magies[nom].attaques(sorte).filter(magies[nom].prete)
	choix.shuffle()
	var choisie: String = choix[0]
	for attaque: String in choix:
		if _faites.get(attaque, 0) < _faites.get(choisie, 0):
			choisie = attaque
	_faites[choisie] = _faites.get(choisie, 0) + 1
	return choisie


func _retenir(nom: String) -> void:
	magie_d_avant = _magie_en_cours if _magie_en_cours != "" else nom
	_magie_en_cours = nom


# Le bouclier dure 2 s et met 5 s à revenir, et les fantômes ont aussi des attaques
# jaunes : trop près d'une autre, avant ou après, personne ne pourrait la parer.
func _jaune_permise() -> bool:
	var ecart: float = reglages["rythme"]["entre_deux_jaunes_s"]
	return minf(_depuis_jaune, _depuis_fantome) + float(reglages["rythme"]["annonce_s"]) >= ecart \
		and _fantomes_jaunes().all(func(fantome: Fantome) -> bool:
			return not fantome.en_attaque() and fantome.get_parent().avant_son_tour(fantome.element) >= ecart)


func _fantomes_jaunes() -> Array:
	var combat := get_tree().get_first_node_in_group("boss_final")
	if combat == null or combat.get("fantomes") == null:
		return []
	return reglages["rythme"]["fantomes_jaunes"].map(combat.fantomes.de).filter(func(f: Fantome) -> bool: return f != null)


func _disponible(nom: String, sorte: String) -> bool:
	return not _scelles.has(nom) and magies[nom].attaques(sorte).any(magies[nom].prete)


# Une autre que celle prévue ; si possible, pas celle qui vient de servir.
func _magie_pour(sorte: String) -> String:
	var possibles: Array = reglages["phases"][phase()]["magies"].keys().filter(_disponible.bind(sorte))
	var autres := possibles.filter(func(nom: String) -> bool: return nom != _magie_en_cours)
	if not autres.is_empty():
		return autres.pick_random()
	return possibles[0] if not possibles.is_empty() else ""


func _lancer_un_grand() -> bool:
	var grands: Array = reglages["phases"][phase()]["grands"]
	for i in grands.size():
		var nom: String = grands[(_rang_grand + i) % grands.size()]
		if not _scelles.has(nom) and temps_libre() > magies[nom].duree_du_grand() and magies[nom].lancer_le_grand():
			_rang_grand += i + 1
			_avant_grand = randf_range(reglages["rythme"]["grand_toutes_les_s"][0], reglages["rythme"]["grand_toutes_les_s"][1])
			_retenir(nom)
			noter("grand sort : %s" % nom)
			return true
	return false


## Un sceau paré : [param nom] lui est retirée 10 s.
func sceller(nom: String) -> void:
	_scelles[nom] = float(reglages["neant"]["sceau"]["duree_s"])
	magies[nom].couper()
	noter("sceau paré, il perd %s" % nom)


# Il vient au contact : c'est ce qui permet de l'attirer là où rien ne luit. Il
# flotte, un trou ne l'arrête pas.
func _marcher(delta: float) -> void:
	var fiche: Dictionary = reglages["deplacement"]
	if terrain.eclaire() and _avant_bascule <= float(reglages["bascule"]["fige_avant_s"]):
		return
	var joueur := OutilsJoueur.plus_proche(joueurs, global_position)
	if joueur == null:
		return
	var centre := terrain.global_position
	var vers := (joueur.global_position - global_position) * Vector3(1, 0, 1)
	var voulue: float = float(fiche["distance"]) + float(fiche["distance_par_metre"]) * taille
	if vers.length() <= voulue:
		return
	var but := global_position + vers.normalized() * (vers.length() - voulue)
	but = centre + ((but - centre) * Vector3(1, 0, 1)).limit_length(float(fiche["rayon_max"]))
	global_position = global_position.move_toward(but, float(fiche["vitesse"]) * delta)


# --- La bascule --------------------------------------------------------------------

func _suivre_la_bascule(delta: float) -> void:
	if not reglages["phases"][phase()]["bascule"]:
		return
	_avant_bascule -= delta
	if _avant_bascule <= float(reglages["bascule"]["annonce_s"]) and not terrain.eclaire():
		if _scelles.has("vide"):
			_avant_bascule += float(reglages["bascule"]["toutes_les_s"])  # celle-ci n'a pas lieu
			return
		_tout_couper()
		terrain.eclairer()
		_retenir("vide")
		sonner("bascule_annonce", global_position)
		jouer("Spell1")
	if _avant_bascule <= 0.0:
		_avant_bascule = reglages["bascule"]["toutes_les_s"]
		sonner("bascule", global_position)
		var emportes: Array = joueurs.filter(OutilsJoueur.vivant)
		var regard: Vector3 = -emportes[0].camera_rig.global_basis.z
		terrain.basculer(emportes + [self], regard)


func _apres_la_bascule() -> void:
	if not se_bat or moment != Moment.COMBAT:
		return
	noter("bascule %d" % terrain.fois)
	sol_parti("bascule")
	if not terrain.porte(global_position):
		perdre_son_sol()
		return
	moment = Moment.RETOMBE
	_pose = create_tween()
	_pose.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_pose.tween_property(self, "global_position:y", terrain.global_position.y,
		float(reglages["bascule"]["retombe_s"])).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_pose.tween_callback(func() -> void:
		moment = Moment.COMBAT
		jouer("Idle_Attacking"))


# --- Un grand sort retourné contre lui ------------------------------------------------

## Il tombe dans le vide, puis ressort sonné.
func perdre_son_sol() -> void:
	_tout_couper()
	moment = Moment.CHUTE
	touchable = false
	_vitesse_de_chute = 0.0
	_temps = reglages["a_terre"]["chute_s"]
	jouer("RecieveHit")
	noter("il tombe dans le vide")


func _ressortir() -> void:
	touchable = true
	var place := terrain.place_sure(terrain.global_position)
	if place == Vector3.INF:
		place = terrain.global_position
	global_position = Vector3(place.x, terrain.global_position.y, place.z)
	reset_physics_interpolation()
	se_coucher()


## À terre, sans défense : l'examen des dégâts.
func se_coucher() -> void:
	_tout_couper()
	moment = Moment.A_TERRE
	_temps = reglages["a_terre"]["duree_s"]
	_cap_couche = apparence.rotation.y
	jouer("Death")
	examen.ouvrir(self, _temps, ReglagesBossFinal.SORCIER)
	noter("à terre")
	a_terre.emit()


func _se_relever() -> void:
	var reussi := examen.avance() >= 1.0
	_relever()
	_attente = reglages["rythme"]["debut_s"]
	jouer("Idle_Attacking")
	noter("il se relève, examen %s" % ("réussi" if reussi else "raté"))
	if not reussi:
		conseiller(["feu", "sorcier_debout"])
	releve.emit(reussi)
