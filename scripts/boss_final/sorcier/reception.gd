extends Node3D
## =============================================================================
## reception.gd — Après une bascule on tombe de haut : un dash au bon moment, et rien
## =============================================================================
## Dasher dans les « fenetre_s » avant de toucher annule la chute. Sinon elle coûte
## « part_vie », quelle que soit la hauteur : le prix d'une erreur majeure. La règle commune
## aux chutes du jeu (degats_de_chute.gd) ne s'y ajoute pas.
##
## Un cercle de pierres arrachées à la dalle montre où l'on tombe. Il se resserre pendant la
## chute ; ses lueurs sont violettes, puis de braise quand le dash compte. Ce dash-là s'arrête au bord du sol : il ne jette personne dans un trou.

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const AnneauDePierres := preload("res://scripts/boss_final/sorcier/anneau_de_pierres.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const JAMAIS := INF

## [param a_temps] : il a dashé dans la fenêtre.
signal touche_le_sol(joueur: Node3D, a_temps: bool)

## Le terrain (terrain.gd) et sa fiche « reception » de sorcier.json.
var terrain: Node3D
var reglages: Dictionary

var _chutes := {}   # joueur -> Chute


class Chute:
	var anneau: AnneauDePierres
	var haut := 1.0           # d'où il tombe
	var a_temps := false
	var appui := Vector3.INF  # le dernier point du dash qui a du sol dessous


func _init(le_terrain: Node3D, les_reglages: Dictionary) -> void:
	terrain = le_terrain
	reglages = les_reglages
	process_physics_priority = 10  # après les joueurs et les dégâts de chute


## Le demi-tour vient de les lâcher.
func suivre(joueurs: Array) -> void:
	for joueur: CharacterBody3D in joueurs:
		var combat := OutilsJoueur.combat(joueur)
		if not combat.capacite_lancee.is_connected(_sur_un_sort):
			combat.capacite_lancee.connect(_sur_un_sort.bind(joueur))
		_oublier(joueur)
		# Le demi-tour l'a emporté sur un grand arc, parfois à 27 m : la chute se compte d'ici.
		get_tree().call_group("degats_de_chute", "se_rattraper", joueur)
		var chute := Chute.new()
		chute.haut = maxf(_au_dessus_du_sol(joueur), 0.1)
		chute.anneau = AnneauDePierres.new()
		chute.anneau.visible = false
		add_child(chute.anneau)
		_chutes[joueur] = chute


## Secondes avant que ce joueur touche le sol ; INF s'il ne tombe pas d'une bascule.
func avant_de_toucher(joueur: CharacterBody3D) -> float:
	if not _chutes.has(joueur):
		return JAMAIS
	var reste := maxf(_au_dessus_du_sol(joueur), 0.0)
	var v: float = -joueur.velocity.y
	return (sqrt(v * v + 2.0 * joueur.gravite * reste) - v) / joueur.gravite


func _au_dessus_du_sol(joueur: Node3D) -> float:
	return joueur.global_position.y - terrain.hauteur_du_sol(joueur.global_position)


func arreter() -> void:
	for joueur in _chutes.keys():
		_oublier(joueur)


func _sur_un_sort(capacite: Dictionary, joueur: CharacterBody3D) -> void:
	if capacite.get("effet", "") in CombatsDynamiques.ESQUIVES and avant_de_toucher(joueur) <= float(reglages["fenetre_s"]):
		_chutes[joueur].a_temps = true


func _physics_process(_delta: float) -> void:
	for joueur in _chutes.keys():
		if not is_instance_valid(joueur) or not OutilsJoueur.vivant(joueur) or terrain.en_retournement \
				or _au_dessus_du_sol(joueur) < -terrain.SOUS_LE_SOL_M:
			_oublier(joueur)
			continue
		var chute: Chute = _chutes[joueur]
		get_tree().call_group("degats_de_chute", "se_rattraper", joueur)  # cette chute a son prix à elle
		if chute.a_temps:
			_retenir_au_bord(joueur, chute)
		if not joueur.is_on_floor():
			_montrer(joueur, chute)
		elif chute.a_temps and OutilsJoueur.combat(joueur).dashe():
			chute.anneau.visible = false  # il finit sa roulade
		else:
			Punitions.noter("chute de la bascule : %s" % ("dash à temps" if chute.a_temps else "pas de dash"))
			_oublier(joueur)
			if not chute.a_temps:
				_payer(joueur)
			touche_le_sol.emit(joueur, chute.a_temps)


# Comme une punition (commun/punitions.gd) : ni armure ni objet n'y changent rien.
func _payer(joueur: CharacterBody3D) -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	Punitions.annoncer("chute", "chute")
	OutilsJoueur.combat(joueur).stats.blesser(ceili(personnage.pv_max_sans_equipement() * float(reglages["part_vie"])))


func _retenir_au_bord(joueur: CharacterBody3D, chute: Chute) -> void:
	if terrain.porte(joueur.global_position):
		chute.appui = joueur.global_position
	elif chute.appui != Vector3.INF:
		joueur.global_position = Vector3(chute.appui.x, joueur.global_position.y, chute.appui.z)
		OutilsJoueur.combat(joueur).arreter_le_dash()


func _montrer(joueur: CharacterBody3D, chute: Chute) -> void:
	var ici := joueur.global_position
	var part := clampf(_au_dessus_du_sol(joueur) / chute.haut, 0.0, 1.0)
	var rayon := lerpf(float(reglages["anneau_m"][1]), float(reglages["anneau_m"][0]), part)
	chute.anneau.visible = terrain.porte(ici)
	chute.anneau.global_position = Vector3(ici.x, terrain.hauteur_du_sol(ici), ici.z)
	chute.anneau.serrer(rayon, Color(
		reglages["couleur_dash"] if avant_de_toucher(joueur) <= float(reglages["fenetre_s"]) else reglages["couleur"]))


func _oublier(joueur: Variant) -> void:
	if _chutes.has(joueur):
		_chutes[joueur].anneau.queue_free()
		_chutes.erase(joueur)
