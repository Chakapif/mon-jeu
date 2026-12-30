extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_portes.gd — 1 : sept portes, et le passage que chacune ouvre
## =============================================================================
## Devant une porte (porte.gd), l'Élémentaire attaque de temps en temps. La porte
## ouverte, il laisse faire le passage (dossier passages/), sauf celui du mur, où il est
## l'outil. Le premier arrivé de l'autre côté y attire tous les autres.

const Porte := preload("res://scripts/boss_final/foudre/porte.gd")
const PASSAGES := {
	"pont": preload("res://scripts/boss_final/foudre/passages/pont.gd"),
	"obstacles": preload("res://scripts/boss_final/foudre/passages/obstacles.gd"),
	"memoire": preload("res://scripts/boss_final/foudre/passages/memoire.gd"),
	"mur": preload("res://scripts/boss_final/foudre/passages/mur.gd"),
	"balayage": preload("res://scripts/boss_final/foudre/passages/balayage.gd"),
	"labyrinthe": preload("res://scripts/boss_final/foudre/passages/labyrinthe.gd"),
	"echiquier": preload("res://scripts/boss_final/foudre/passages/echiquier.gd"),
}
## Chaque passage est le thème d'un miniboss : son esprit en dit un mot.
const ESPRITS := {"obstacles": "air", "memoire": "eau", "mur": "terre", "balayage": "feu"}
const HAUTEUR := 6.0

## La plateforme où l'on est, de 0 à 6.
var etape := 0
var porte: Node3D
var passage: Node3D
var _prochain: Node3D  # le passage de cette porte, pas encore ouvert

var _r: Dictionary = Formes.reglages()["chemin"]


func commencer() -> void:
	for ligne in _r["suite"]:
		_suite.append([ligne, _r["attaque_chaque_s"]])
	aller_a(0)


## Commence à cette plateforme ; sert aussi à essayer un passage seul.
func aller_a(nouvelle: int) -> void:
	_tout_retirer()
	etape = nouvelle
	porte = Porte.new(p.chemin.etapes[etape][0])
	porte.transform = p.chemin.reperes[etape]
	porte.joueurs = p.joueurs
	porte.aimants = p.aimants
	porte.combat = p
	porte.reussie.connect(_sur_reussie)
	porte.ratee.connect(_sur_ratee)
	p.chemin.add_child(porte)
	var nom: String = p.chemin.etapes[etape][1]
	_prochain = PASSAGES[nom].new()
	_prochain.p = p
	_prochain.debut = p.chemin.rayon()
	_prochain.fin = _prochain.debut + p.chemin.longueur(nom)
	_prochain.arrive = _est_arrive
	_prochain.transform = porte.transform
	_prochain.preparer()
	_attente = float(_r["premiere_attaque_s"])
	# À droite de la porte, au-dessus du vide : on le voit sans tourner la vue.
	p.elementaire.bondir(porte.to_global(Vector3(p.chemin.rayon() + 3.0, HAUTEUR, -p.chemin.rayon())))
	p.noter("plateforme %d, porte « %s »" % [etape + 1, porte.nom])


func point_de_retour(joueur: Node3D) -> Vector3:
	return passage.point_sur(joueur) if passage != null else p.chemin.centre(etape)


func apres_retour(joueur: Node3D) -> void:
	if passage != null:
		passage.apres_retour(joueur)


func fin_de_punition(joueur: Node3D) -> void:
	if passage != null:
		passage.fin_de_punition(joueur)


func sur_le_sol(point: Vector3, marge: float) -> Vector3:
	return p.chemin.ramener(etape, point, marge)


func _exit_tree() -> void:
	_tout_retirer()


func _tout_retirer() -> void:
	for ancien: Node3D in [porte, passage, _prochain]:
		if ancien != null:
			ancien.queue_free()
	porte = null
	passage = null
	_prochain = null


func _physics_process(delta: float) -> void:
	if passage != null:
		return
	var proche: Node3D = p.le_plus_proche(p.elementaire.global_position)
	if proche != null:
		p.elementaire.regarder(proche.global_position)
	# La leçon se fait au calme.
	if etape >= int(_r["attaque_des_la_porte"]):
		_derouler(delta, p.elementaire)


func _sur_reussie() -> void:
	p.attaques.effacer()
	p.calmer_le_ciel()
	var nom: String = p.chemin.etapes[etape][1]
	p.noter("porte « %s » ouverte, passage « %s »" % [porte.nom, nom])
	if ESPRITS.has(nom):
		p.punitions.voix.dire(ESPRITS[nom], "circuit", 1)
	passage = _prochain
	_prochain = null
	passage.prete.connect(porte.lever_le_rideau)
	passage.traverse.connect(_sur_traverse, CONNECT_DEFERRED)
	p.chemin.add_child(passage)
	# Les charges restent à la porte : dans le labyrinthe, on part sans rien.
	for joueur in p.aimants:
		p.aimants[joueur].prendre(Formes.RIEN)
	passage.commencer()


# Les mauvaises charges : une décharge à esquiver, et on peut recommencer tout de suite.
func _sur_ratee(point: Vector3) -> void:
	p.noter("porte « %s » : mauvaises charges" % porte.nom)
	p.ciel.annoncer(point, float(Formes.reglages()["porte"]["decharge_m"]))


# Les deux pieds sur la plateforme suivante, ou au sanctuaire.
func _est_arrive(joueur: Node3D) -> bool:
	if etape == p.chemin.etapes.size() - 1:
		return p.arene.dedans(joueur.global_position, 0.5)
	return Formes.a_plat(joueur.global_position, p.chemin.centre(etape + 1)) < p.chemin.rayon() - 0.5


func _sur_traverse(joueur: Node3D) -> void:
	if passage == null:
		return
	p.noter("passage « %s » traversé" % p.chemin.etapes[etape][1])
	var derniere: bool = etape == p.chemin.etapes.size() - 1
	var la: Vector3 = p.arene.ramener(joueur.global_position, 4.0) if derniere else p.chemin.centre(etape + 1)
	for autre: Node3D in p.joueurs_debout():
		if autre != joueur:
			p.aimants[autre].tirer_vers(la + Vector3.UP * 0.1)
	if derniere:
		finie.emit()
	else:
		aller_a(etape + 1)
