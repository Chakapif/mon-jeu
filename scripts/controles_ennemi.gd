extends Node
## =============================================================================
## controles_ennemi.gd — Repousser, étourdir, ralentir, interrompre un ennemi
## =============================================================================
## Un état réutilisable (sort, objet à lancer, piège...), le pendant
## d'etourdissement.gd, qui est celui du héros :
##     const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
##     var controles := ControlesEnnemi.de(ennemi)   # null : pas concerné
##     if controles != null:
##         controles.repousser(direction, 5.0)
## ou, plus court : ennemi.repousser(direction, 5.0), ennemi.etourdir(1.5).
## Chaque appel dit si le contrôle a pris. Répété sur la même cible, il dure
## moins, puis ne prend plus. Un boss ou un gardien (ennemi.repoussable()) refuse
## tout : « Résiste ».
## Un petit recul (« petit_recul_m ») n'est pas un contrôle : il ne compte pas, ne
## retient pas l'ennemi et n'arrête pas son coup.
##
## Ici, ce qui décide ; ce qu'on voit et entend est dans signes_controles.gd, qui
## suit les signaux. Réglages : data/controles.json, système « controles ».
##
## ennemi.gd ne connaît que tenir() (au début de chaque image) et
## encaisse_sans_broncher() (quand il est blessé). Tué étourdi, il en garde la marque
## MORT_ETOURDI (equarrisseur.gd). Code maison : Godot fournit le
## déplacement (move_and_slide) et la carte des chemins, pas ces états.

## Un contrôle vient de prendre : "repousser", "etourdir" ou "ralentir".
signal commence(quoi: String, duree: float)
signal fini(quoi: String)
## Projeté contre [param contre] (un ennemi ou le décor).
signal choc(contre: Node)
## Son gros coup annoncé a été arrêté à temps.
signal interrompu
signal refuse
## Projeté en l'air, puis retombé (mise_a_terre.gd).
signal envole
signal atterri

const NOM := "Controles"
const MORT_ETOURDI := &"mort_etourdi"
const Signes := preload("res://scripts/signes_controles.gd")
const Calques := preload("res://scripts/calques.gd")
const MiseATerre := preload("res://scripts/mise_a_terre.gd")
const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
## Les contrôles qui se lisent au-dessus de la barre de l'ennemi : le nom montré, l'icône.
const EFFETS_MONTRES := {"etourdir": ["Étourdi", "etourdi"], "ralentir": ["Ralenti", "ralenti"]}
## Il reste de quoi diviser et comparer : ralenti à zéro, il est arrêté.
const PRESQUE_ARRETE := 0.001
const PAR_IMAGE := 4         # projetés par image : le souffle va du centre au bord, sans figer le jeu
const PRESQUE_AU_SOL := 1.5  # m d'écart en hauteur : la carte des chemins est grossière
const CHUTE_MAX := 3.0       # secondes en l'air avant d'être reposé
## « suite » d'immobiliser() : temps permis après la fin du ralentissement.
const SUITE_MAX := 0.5

var _ennemi: CharacterBody3D
var _regles: Dictionary
var _repetitions := {}  # contrôle -> [fois, secondes avant l'oubli]
var _depuis_refus := INF

var _pousse := 0.0      # secondes de projection restantes
var _petit := false     # ce n'est qu'un petit recul
var _direction := Vector3.ZERO
var _metres := 0.0
var _duree_pousse := 0.0  # de toute la projection : plus longue sur la glace
var _choc_permis := false
var _en_chute := 0.0    # depuis combien de temps il retombe
var _sol_a_verifier := false
var _dernier_sur := Vector3.ZERO  # là où il se tenait avant d'être poussé
var _retour := 0.0      # secondes restantes pour regagner le sol praticable
var _but := Vector3.ZERO

var _etourdi := 0.0
var _ralenti := 0.0
var _depuis_ralenti := INF
var _part_ralenti := 0.0   # ce que la répétition a laissé au dernier ralentissement
var _vitesse_normale := 0.0
var _vitesse_ralentie := 0.0

var _terre: MiseATerre  # null tant que rien ne l'a projeté en l'air


## Les contrôles de [param ennemi], créés à la première demande. null : système
## éteint, ou rien à contrôler (héros, dragon volant, mannequin qui ne marche pas).
static func de(ennemi: Node) -> Node:
	if ennemi == null or not "gestes" in ennemi or ennemi.donnees["vitesse"] <= 0.0 \
			or not Catalogue.systeme_actif("controles"):
		return null
	var controles := ennemi.get_node_or_null(NOM)
	if controles == null:
		controles = (load("res://scripts/controles_ennemi.gd") as GDScript).new()
		controles.name = NOM
		ennemi.add_child(controles)
	return controles


## Ce qu'un sort fait subir en plus de ses dégâts : les champs « recul » (m),
## « etourdit_s » et « interrompt » de sa fiche (capacites.json) ; « etourdit_annonce_s »
## remplace « etourdit_s » contre celui qui préparait un gros coup. [param direction]
## va de la source vers l'ennemi.
static func appliquer(ennemi: Node, fiche: Dictionary, direction: Vector3) -> void:
	if not fiche.has("recul") and not fiche.has("etourdit_s") and not fiche.get("interrompt", false):
		return
	var controles := de(ennemi)
	if controles == null:
		return
	var etourdit: float = fiche.get("etourdit_s", 0.0)
	if fiche.has("etourdit_annonce_s") and ennemi.gestes.any(func(geste: Node) -> bool:
			return "annonce" in geste and geste.annonce > 0.0):
		etourdit = fiche["etourdit_annonce_s"]
	# D'abord : refusé par la répétition, un coup puissant arrête quand même.
	if fiche.get("interrompt", false):
		controles.interrompre()
	controles.repousser(direction, fiche.get("recul", 0.0))
	controles.etourdir(etourdit)


## Un souffle parti de [param point] : chacun de [param touches] ([ennemi, dégâts,
## distance]) s'envole, d'autant plus haut et plus loin qu'il était près. [param sinon] :
## le sens de celui qui était en plein dessus. Système « mise_a_terre ».
static func souffler(touches: Array, point: Vector3, metres: float, rayon: float, sinon := Vector3.ZERO) -> void:
	var regles: Dictionary = Catalogue.reglages_controles()["a_terre"]
	var partants := []  # [contrôles, angle, distance au centre]
	for touche: Array in touches:
		var controles := de(touche[0]) if touche[0].est_vivant() else null
		if controles != null:
			var sens: Vector3 = touche[0].global_position - point
			if Vector2(sens.x, sens.z).length() <= 0.1:
				sens = sinon
			partants.append([controles, atan2(sens.x, sens.z), touche[2]])
	_ecarter(partants, deg_to_rad(regles["ecart_degres"]))
	partants.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	for rang in partants.size():
		var controles: Node = partants[rang][0]
		var force := 1.0 - clampf(partants[rang][2] / rayon, 0.0, 1.0)
		var envol: Callable = controles.projeter.bind(Vector3(sin(partants[rang][1]), 0.0, cos(partants[rang][1])),
			metres * lerpf(regles["part_au_bord"], 1.0, force), force)
		var images := rang / PAR_IMAGE
		if images == 0:
			envol.call()
		else:  # lié à l'ennemi : la suite disparaît avec lui
			controles.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS) \
				.tween_callback(envol).set_delay(images / 60.0)


# Deux voisins ne retombent pas l'un sur l'autre : leurs directions s'écartent d'au moins
# [param ecart] (moins s'ils sont trop nombreux pour tenir sur un tour). Chacun part au plus
# près de la direction où le souffle le poussait : ceux qui se gênent se partagent la place
# autour de leur direction moyenne.
static func _ecarter(partants: Array, ecart: float) -> void:
	var combien := partants.size()
	if combien < 2:
		return
	ecart = minf(ecart, TAU / combien * 0.95)
	partants.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	# Le tour s'ouvre là où il y a le plus de place.
	var premier := 0
	var place: float = partants[0][1] + TAU - partants[-1][1]
	for i in range(1, combien):
		if partants[i][1] - partants[i - 1][1] > place:
			place = partants[i][1] - partants[i - 1][1]
			premier = i
	for i in premier:
		partants.append(partants.pop_front())
		partants[-1][1] += TAU
	var groupes := []  # [direction du premier, combien]
	for partant: Array in partants:
		groupes.append([partant[1], 1])
		while groupes.size() > 1 and groupes[-2][0] + groupes[-2][1] * ecart > groupes[-1][0]:
			var b: Array = groupes.pop_back()
			var a: Array = groupes[-1]
			a[0] = (a[0] * a[1] + (b[0] - a[1] * ecart) * b[1]) / (a[1] + b[1])
			a[1] += b[1]
	var rang := 0
	for groupe: Array in groupes:
		for i: int in groupe[1]:
			partants[rang][1] = groupe[0] + i * ecart
			rang += 1
	# À force de se pousser, ils ont pu faire plus d'un tour : les vides se resserrent.
	var trop: float = partants[-1][1] - partants[0][1] - (TAU - ecart)
	if trop > 0.0:
		var vides: float = partants[-1][1] - partants[0][1] - (combien - 1) * ecart
		var garde := 1.0 - trop / vides
		var avant: float = partants[0][1]
		partants[0][1] += trop / 2.0
		for i in range(1, combien):
			var vide: float = partants[i][1] - avant - ecart
			avant = partants[i][1]
			partants[i][1] = partants[i - 1][1] + ecart + vide * garde


## Vrai si une blessure ne doit pas l'arrêter : il est déjà tenu, ou son coup est
## parti. Seul un contrôle l'arrête alors.
static func encaisse_sans_broncher(ennemi: Node) -> bool:
	return Catalogue.systeme_actif("controles") and (ennemi._impact_dans >= 0.0
		or ennemi.gestes.any(func(geste: Node) -> bool: return geste.tient()))


func _ready() -> void:
	_ennemi = get_parent()
	_regles = Catalogue.reglages_controles()
	# Devant les autres gestes : un contrôle passe avant un coup annoncé.
	_ennemi.gestes.push_front(self)
	_ennemi.mort.connect(_tout_arreter)
	add_child(Signes.new())
	# Le journal de partie : une ligne par contrôle, jamais une par image.
	commence.connect(func(quoi: String, duree: float) -> void: _noter({
		"repousser": "repoussé de %.1f m" % _metres,
		"etourdir": "étourdi %.1f s" % duree,
		"ralentir": "ralenti %.1f s" % duree}[quoi]))
	choc.connect(func(contre: Node) -> void: _noter("projeté contre " + get_node("/root/Debug").id_de(contre)))
	# Au-dessus de sa barre : l'effet et le temps qui reste (ligne_effets.gd).
	commence.connect(func(quoi: String, duree: float) -> void:
		if EFFETS_MONTRES.has(quoi):
			LigneEffets.montrer(_ennemi, EFFETS_MONTRES[quoi][0], EFFETS_MONTRES[quoi][1], duree))
	fini.connect(func(quoi: String) -> void:
		if EFFETS_MONTRES.has(quoi):
			LigneEffets.retirer(_ennemi, EFFETS_MONTRES[quoi][0]))
	interrompu.connect(_noter.bind("arrêté dans son gros coup"))
	refuse.connect(_noter.bind("résiste"))


# --- Les contrôles -----------------------------------------------------------

## Projeté de [param metres]. Contre un obstacle ou un autre ennemi, il est
## étourdi, l'autre aussi ; [param choc_permis] à false : il passe.
func repousser(direction: Vector3, metres: float, choc_permis := true) -> bool:
	if metres <= 0.0 or a_terre():
		return false
	if metres <= _regles["repousser"]["petit_recul_m"]:
		return _reculer(direction, metres, choc_permis)
	var part := _accepter("repousser")
	if part <= 0.0:
		return false
	_projeter(direction, metres * part, choc_permis)
	return true


## Projeté en l'air à [param metres] de là, puis à terre ; un grand chancelle, un boss
## tressaille. [param force], de 0 à 1 : la hauteur. Faux : rien n'a pris.
func projeter(direction: Vector3, metres: float, force: float) -> bool:
	if not _ennemi.est_vivant() or a_terre():
		return false
	if _terre == null:
		_terre = MiseATerre.new()
		add_child(_terre)
	direction.y = 0.0
	if direction.length() < 0.01:
		direction = -_ennemi.modele_racine.global_basis.z
	direction = direction.normalized()
	if _ennemi.is_in_group("boss"):
		_terre.tressaillir(direction)
		return true
	if _terre.est_grand():
		_terre.chanceler()
		return true
	if _terre.en_repit():
		return repousser(direction, metres)
	_noter_le_sol_sur()
	_oublier_le_reste()
	_direction = direction
	_prendre_la_main()
	_terre.projeter(direction, metres, force)
	envole.emit()
	_noter("projeté en l'air, force %d %%" % roundi(force * 100.0))
	return true


# Sonné ou déjà repoussé : la projection prend la suite.
func _oublier_le_reste() -> void:
	var etait_pousse := _pousse > 0.0
	var etait_sonne := _etourdi > 0.0
	_pousse = 0.0
	_etourdi = 0.0
	_retour = 0.0
	_sol_a_verifier = false
	if etait_pousse:
		fini.emit("repousser")
	if etait_sonne:
		fini.emit("etourdir")


## Vrai s'il est en l'air, au sol ou en train de se relever.
func a_terre() -> bool:
	return _terre != null and _terre.occupe()


func etourdir(secondes: float) -> bool:
	if secondes <= 0.0 or a_terre():
		return false
	var part := _accepter("etourdir")
	if part <= 0.0:
		return false
	_sonner(secondes * part)
	return true


## [param part] : ce qui lui reste de sa vitesse (0,5 = moitié moins vite).
func ralentir(part: float, secondes: float) -> bool:
	_part_ralenti = _accepter("ralentir")
	if _part_ralenti <= 0.0:
		return false
	_freiner(part, secondes * _part_ralenti)
	return true


## Un boss ou un gardien, que rien ne retient : il va seulement moins vite un instant.
func alourdir(part: float, secondes: float) -> void:
	if _ennemi.est_vivant() and "vitesse" in _ennemi and _ralenti <= 0.0:
		_freiner(part, secondes)


## Il ne marche plus, mais peut frapper ce qui est à sa portée. [param suite] :
## second temps d'un ralentissement accepté juste avant, avec lequel il compte
## pour un seul.
func immobiliser(secondes: float, suite := false) -> bool:
	if not suite:
		return ralentir(0.0, secondes)
	if _part_ralenti <= 0.0 or _depuis_ralenti > SUITE_MAX or not _ennemi.est_vivant():
		return false
	_freiner(0.0, secondes * _part_ralenti)
	_part_ralenti = 0.0  # une seule suite
	return true


## Arrête le coup en cours. Vrai s'il y en avait un.
func interrompre() -> bool:
	if not _ennemi.est_vivant():
		return false
	if resiste():
		montrer_resiste()
		return false
	var coup_simple: bool = _ennemi._impact_dans >= 0.0
	if not _couper_les_gestes() and not coup_simple:
		return false
	_changer(_ennemi.duree_reaction)
	_ennemi._jouer(_ennemi.anim_touche, true)
	return true


## Boss et gardiens : aucun contrôle ne prend.
func resiste() -> bool:
	return not _ennemi.repoussable()


## « Résiste » au-dessus de lui, pas plus d'une fois toutes les quelques secondes.
func montrer_resiste() -> void:
	if _depuis_refus < _regles["signes"]["resiste_rappel_s"]:
		return
	_depuis_refus = 0.0
	refuse.emit()


func etourdi() -> bool:
	return _etourdi > 0.0


func ralenti() -> bool:
	return _ralenti > 0.0


func repousse() -> bool:
	return _pousse > 0.0 and not _petit


## Vrai tant qu'un contrôle décide de ses mouvements à sa place.
func tient() -> bool:
	return repousse() or _sol_a_verifier or _etourdi > 0.0 or _retour > 0.0 or a_terre()


# La part de la durée demandée qui prend : 1, puis moins, puis 0.
func _accepter(quoi: String) -> float:
	if not _ennemi.est_vivant():
		return 0.0
	var parts: Array = _regles["parts"]
	var fois: int = _repetitions.get(quoi, [0])[0]
	if resiste() or fois >= parts.size():
		montrer_resiste()
		return 0.0
	_repetitions[quoi] = [fois + 1, float(_regles["oublie_s"])]
	return parts[fois]


# --- Projeté -----------------------------------------------------------------

func _projeter(direction: Vector3, metres: float, choc_permis: bool) -> void:
	_lancer(direction, metres, choc_permis)
	_petit = false
	_retour = 0.0
	_sol_a_verifier = true
	_prendre_la_main()
	commence.emit("repousser", _pousse)


# Il glisse sans perdre la main. Déjà projeté, ou planté pour un gros coup, il ne
# bouge pas.
func _reculer(direction: Vector3, metres: float, choc_permis: bool) -> bool:
	if not _ennemi.est_vivant() or resiste() or repousse() or _sol_a_verifier or _retour > 0.0 \
			or _ennemi.gestes.any(func(geste: Node) -> bool: return geste != self and geste.tient()):
		return false
	_lancer(direction, metres, choc_permis and metres >= _regles["choc"]["recul_min_m"])
	_petit = true
	_noter("reculé de %.1f m" % metres)
	return true


func _lancer(direction: Vector3, metres: float, choc_permis: bool) -> void:
	direction.y = 0.0
	if direction.length() < 0.01:
		direction = -_ennemi.modele_racine.global_basis.z
	_direction = direction.normalized()
	if choc_permis:
		_direction = _vers_un_voisin(_direction, metres)
	# Sur la glace vive, il part plus loin et glisse plus longtemps (1 ailleurs).
	var glisse := SolGlissant.facteur(_ennemi)
	_metres = metres * glisse
	_duree_pousse = float(_regles["repousser"]["duree_s"]) * maxf(1.0, sqrt(glisse))
	_choc_permis = choc_permis
	_noter_le_sol_sur()
	_pousse = _duree_pousse
	_en_chute = 0.0


func _noter_le_sol_sur() -> void:
	if tient():
		return
	_dernier_sur = _ennemi.global_position
	if not _ennemi.is_on_floor():
		_dernier_sur = _ennemi._navigation.point_praticable(_dernier_sur)


# En plein champ, c'est surtout contre un autre ennemi qu'on projette : un voisin
# presque dans l'axe attire la trajectoire vers lui.
func _vers_un_voisin(direction: Vector3, metres: float) -> Vector3:
	var limite := cos(deg_to_rad(_regles["repousser"]["aide_visee_degres"]))
	var portee: float = metres + _regles["choc"]["distance_m"]
	var choisie := direction
	for voisin: Node3D in _voisins():
		var ecart := voisin.global_position - _ennemi.global_position
		ecart.y = 0.0
		if ecart.length() < portee and ecart.normalized().dot(direction) > limite:
			portee = ecart.length()  # le plus proche
			choisie = ecart.normalized()
	return choisie


func _voisins() -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(voisin: Node) -> bool:
		return voisin != _ennemi and voisin.has_method("distance_bord") and voisin.est_vivant() \
			and absf(voisin.global_position.y - _ennemi.global_position.y) < PRESQUE_AU_SOL)


# Vif au départ, puis il freine ; une petite cloche en hauteur. La vitesse vient
# de la position voulue à l'image suivante : la distance est exacte.
func _glisser(delta: float) -> void:
	var duree := _duree_pousse
	var avant := 1.0 - _pousse / duree
	_pousse = maxf(_pousse - delta, 0.0)
	var apres := 1.0 - _pousse / duree
	var avance := _metres * (apres * (2.0 - apres) - avant * (2.0 - avant)) / delta
	var hauteur: float = 0.0 if _petit else 4.0 * _regles["repousser"]["hauteur_m"]
	var la_sienne := _ennemi.velocity
	_ennemi.velocity = _direction * avance
	_ennemi.velocity.y = hauteur * (apres * (1.0 - apres) - avant * (1.0 - avant)) / delta
	_ennemi.move_and_slide()
	if _petit:
		_ennemi.velocity = la_sienne  # il continue ce qu'il faisait
	if _choc_permis:
		_chercher_un_choc()
	if _pousse <= 0.0:
		_sol_a_verifier = true
		fini.emit("repousser")


func _chercher_un_choc() -> void:
	var regle: Dictionary = _regles["choc"]
	var touches := _voisins().filter(func(voisin: Node3D) -> bool:
		var vers := voisin.global_position - _ennemi.global_position
		return voisin.distance_bord(_ennemi.global_position) <= regle["distance_m"] \
			and Vector3(vers.x, 0.0, vers.z).dot(_direction) > 0.0)
	var contre: Node = touches[0] if not touches.is_empty() else _obstacle_de_face()
	if contre == null:
		return
	_pousse = 0.0
	choc.emit(contre)
	if _repetitions.get("etourdir", [0])[0] < _regles["parts"].size():
		etourdir(regle["etourdi_s"])
	for voisin in touches:
		var controles := de(voisin)
		if controles != null and not controles.resiste():
			controles._prendre_le_choc(_direction)


# Un ennemi projeté dans le dos d'un autre : celui-là recule d'un pas, sonné. Ce
# pas ne compte pas comme une répétition.
func _prendre_le_choc(direction: Vector3) -> void:
	if a_terre():
		return
	var regle: Dictionary = _regles["choc"]
	_projeter(direction, regle["recul_voisin_m"], false)
	if _repetitions.get("etourdir", [0])[0] < _regles["parts"].size():
		etourdir(regle["etourdi_s"])


# Mur, arbre ou rocher heurté de face : le frôler ne compte pas.
func _obstacle_de_face() -> Node:
	for i in _ennemi.get_slide_collision_count():
		var contact := _ennemi.get_slide_collision(i)
		for k in contact.get_collision_count():
			var corps := contact.get_collider(k) as CollisionObject3D
			var normale := contact.get_normal(k)
			if corps != null and not corps.is_in_group("joueur") \
					and corps.collision_layer & Calques.OBSTACLES != 0 \
					and absf(normale.y) < 0.7 and normale.dot(_direction) < -0.5:
				return corps
	return null


# --- Retour sur un sol praticable --------------------------------------------

func _praticable(point: Vector3) -> bool:
	var navigation: Node = _ennemi._navigation
	if not navigation.est_prete():
		return true  # pas encore de carte des chemins : rien à en dire
	var sol: Vector3 = navigation.point_praticable(point)
	return Vector2(sol.x - point.x, sol.z - point.z).length() <= _regles["sol"]["ecart_max_m"] \
		and absf(sol.y - point.y) <= PRESQUE_AU_SOL


# Le haut d'un rocher ou un trou sont « praticables » eux aussi : il faut encore
# qu'un chemin mène de là au dernier point sûr, ou au héros qu'il poursuit (tombé
# d'un rempart, il continue le combat en bas).
func _sait_revenir() -> bool:
	var navigation: Node = _ennemi._navigation
	var ici := _ennemi.global_position
	if not navigation.est_prete():
		return true
	return _praticable(ici) and (navigation.mene_a(ici, _dernier_sur) \
		or is_instance_valid(_ennemi._joueur) and navigation.mene_a(ici, _ennemi._joueur.global_position))


func _verifier_le_sol() -> void:
	_sol_a_verifier = false
	if _sait_revenir():
		return
	# Le bout du chemin vers le dernier point sûr ; aucun chemin : ce point-là, droit devant.
	var route: PackedVector3Array = _ennemi._navigation.chemin(_dernier_sur, _ennemi.global_position)
	_retour = _regles["sol"]["retour_max_s"]
	_but = route[-1] if not route.is_empty() else _dernier_sur
	_ennemi._jouer(_ennemi.anim_poursuite)


# À pied vers le sol praticable ; trop long, il y est reposé.
func _regagner_le_sol(delta: float) -> void:
	_retour = maxf(_retour - delta, 0.0)
	var ecart := _but - _ennemi.global_position
	ecart.y = 0.0
	if ecart.length() < 0.3 or _retour <= 0.0:
		_retour = 0.0
		if _sait_revenir():
			_noter("revenu à pied")
		else:
			_reposer()
		return
	_ennemi.velocity.x = ecart.normalized().x * _ennemi.vitesse
	_ennemi.velocity.z = ecart.normalized().z * _ennemi.vitesse
	_ennemi._regarder(ecart)
	_retomber(delta)


func _reposer() -> void:
	_ennemi.global_position = _dernier_sur + Vector3.UP * 0.05
	_ennemi.velocity = Vector3.ZERO
	_ennemi.reset_physics_interpolation()
	_sol_a_verifier = false
	_retour = 0.0
	_noter("reposé au dernier point sûr")


func _retomber(delta: float) -> void:
	_ennemi.velocity.y = 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta
	_ennemi.move_and_slide()


# --- Étourdi, ralenti --------------------------------------------------------

func _sonner(secondes: float) -> void:
	_etourdi = maxf(_etourdi, secondes)
	_prendre_la_main()
	commence.emit("etourdir", _etourdi)


func _freiner(part: float, secondes: float) -> void:
	_rendre_sa_vitesse()
	_vitesse_normale = _ennemi.vitesse
	_vitesse_ralentie = maxf(_vitesse_normale * part, PRESQUE_ARRETE)
	_ennemi.vitesse = _vitesse_ralentie
	_ralenti = secondes
	_depuis_ralenti = 0.0
	_accorder_ses_pas()
	commence.emit("ralentir", secondes)


# Une autre règle a changé sa vitesse entre-temps : c'est elle qui a raison.
func _rendre_sa_vitesse() -> void:
	if _ralenti > 0.0 and is_equal_approx(_ennemi.vitesse, _vitesse_ralentie):
		_ennemi.vitesse = _vitesse_normale
		_accorder_ses_pas()


func _accorder_ses_pas() -> void:
	if String(_ennemi.lecteur.current_animation).ends_with("/" + _ennemi.anim_poursuite):
		_ennemi._jouer(_ennemi.anim_poursuite)


# --- Prise en main -----------------------------------------------------------

func _prendre_la_main() -> void:
	_couper_les_gestes()
	_ennemi.lecteur.active = true  # il dormait peut-être, loin du joueur
	_changer(0.0)


# Vrai si un gros coup annoncé a été arrêté.
func _couper_les_gestes() -> bool:
	var arrete := false
	for geste: Node in _ennemi.gestes:
		if geste != self and geste.annuler():
			arrete = true
	if arrete:
		interrompu.emit()
	return arrete


# Il perd son coup en cours, puis repart en chasse. Celui qui rentre à son poste
# continue de rentrer.
func _changer(reaction: float) -> void:
	_ennemi._impact_dans = -1.0
	if _ennemi.etat != _ennemi.Etat.RETOUR:
		_ennemi._changer_etat(_ennemi.Etat.TOUCHE)
		_ennemi._reaction = reaction


## Appelé par ennemi.gd au début de chaque image. Vrai : l'ennemi ne décide de
## rien cette fois.
func tenir(delta: float) -> bool:
	if _terre != null and _terre.tenir(delta):
		return true
	if _pousse > 0.0:
		_glisser(delta)
		if not _petit:
			return true
	if _sol_a_verifier and not _ennemi.is_on_floor():
		_en_chute += delta
		_ennemi.velocity.x = 0.0
		_ennemi.velocity.z = 0.0
		_retomber(delta)
		if _en_chute > CHUTE_MAX:
			_reposer()
		return true
	if _sol_a_verifier:
		_verifier_le_sol()
	if _etourdi > 0.0:
		_etourdi = maxf(_etourdi - delta, 0.0)
		_ennemi.velocity.x = 0.0
		_ennemi.velocity.z = 0.0
		_retomber(delta)
		if _etourdi <= 0.0:
			fini.emit("etourdir")
		return true
	if _retour > 0.0:
		_regagner_le_sol(delta)
		return true
	return false


func _physics_process(delta: float) -> void:
	_depuis_refus += delta
	for quoi in _repetitions.keys():
		_repetitions[quoi][1] -= delta
		if _repetitions[quoi][1] <= 0.0:
			_repetitions.erase(quoi)
	if _ralenti <= 0.0:
		_depuis_ralenti += delta
	elif _ralenti <= delta:
		_rendre_sa_vitesse()
		_ralenti = 0.0
		fini.emit("ralentir")
	else:
		_ralenti -= delta


func _tout_arreter() -> void:
	set_physics_process(false)
	if _terre != null:
		_terre.arreter()
	_rendre_sa_vitesse()
	_pousse = 0.0
	if _etourdi > 0.0:
		_ennemi.set_meta(MORT_ETOURDI, true)
	_etourdi = 0.0
	_ralenti = 0.0
	_retour = 0.0
	_sol_a_verifier = false
	for quoi in ["repousser", "etourdir", "ralentir"]:
		fini.emit(quoi)


func _noter(ce_qui_se_passe: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("combat", "contrôle : %s %s, en %s" % [debug.id_de(_ennemi), ce_qui_se_passe,
		debug.lieu(_ennemi.global_position)])
