extends Node3D
## =============================================================================
## aimant.gd — Le joueur est un aimant, chargé en bleu ou en violet
## =============================================================================
## Un par joueur. Aucune touche nouvelle : SAUTER vers un pôle allumé suffit.
##   couleur contraire : tiré jusqu'à lui à 40 m/s, en éclair, intouchable ;
##   même couleur, de près : repoussé dans les airs, et l'on choisit où retomber.
## Une parade réussie change la charge : changer() est appelé par la plateforme.
##
## La charge se voit aux pieds : un anneau bleu, ou deux anneaux violets.
##
## Un pôle a : couleur, allume(), place_d_accroche(depuis) et global_position.

signal couleur_changee(couleur: String)
signal attire(pole: Node3D)
## Pas « arrive » : sons_jeu.gd prend pour un projectile tout nœud qui a ce signal.
signal accroche(pole: Node3D)
signal repousse(pole: Node3D)

enum Etat { LIBRE, ATTIRE, REPOUSSE }

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

var joueur: CharacterBody3D
var arene: Node3D
var couleur := ""
var etat := Etat.LIBRE
## Les pôles du moment (tenus par la plateforme).
var poles: Array = []

var _r: Dictionary = Formes.reglages()["aimant"]
var _au_sol := false
var _pole: Node3D
var _depart := Vector3.ZERO
var _arrivee := Vector3.ZERO
var _part := 0.0
var _duree := 1.0
var _elan := Vector3.ZERO
var _anneaux: Array[MeshInstance3D] = []
var _lampe: OmniLight3D


func _init(le_joueur: CharacterBody3D = null, l_arene: Node3D = null) -> void:
	joueur = le_joueur
	arene = l_arene
	couleur = _r["couleur_au_depart"]
	top_level = true
	process_physics_priority = 10  # après player.gd : le saut vient de partir


func _ready() -> void:
	for rayon: float in [0.75, 1.05]:
		var anneau := Formes.anneau(rayon, 0.09, Formes.lumineuse(Color.WHITE))
		anneau.position.y = 0.1
		add_child(anneau)
		_anneaux.append(anneau)
	_lampe = OmniLight3D.new()
	_lampe.omni_range = 5.0
	_lampe.light_energy = 1.5
	_lampe.position.y = 1.0
	add_child(_lampe)
	_montrer()


func _exit_tree() -> void:
	lacher()


## L'autre couleur.
func changer() -> void:
	prendre_couleur(Formes.contraire(couleur))


func prendre_couleur(nouvelle: String) -> void:
	if nouvelle == couleur:
		return
	couleur = nouvelle
	_montrer()
	Formes.son(self, "change", joueur.global_position)
	couleur_changee.emit(couleur)


## En éclair, rien ne le touche.
func intouchable() -> bool:
	return etat == Etat.ATTIRE


## Tire le joueur jusqu'à [param pole], quelle que soit sa couleur.
func tirer_vers(pole: Node3D) -> bool:
	if etat != Etat.LIBRE or not Conduite.prendre(joueur):
		return false
	etat = Etat.ATTIRE
	_pole = pole
	_depart = joueur.global_position
	_arrivee = pole.place_d_accroche(_depart)
	_part = 0.0
	_duree = maxf(_depart.distance_to(_arrivee) / float(_r["vitesse_ms"]), 0.05)
	Formes.eclair(self, _depart + Vector3.UP, _arrivee + Vector3.UP)
	Formes.son(self, "attire", _depart)
	attire.emit(pole)
	return true


## Rend la main au joueur, où qu'il soit.
func lacher() -> void:
	if etat == Etat.LIBRE:
		return
	etat = Etat.LIBRE
	_pole = null
	Conduite.rendre(joueur)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(joueur):
		return
	if etat != Etat.LIBRE and not Conduite.vivant(joueur):
		lacher()
	match etat:
		Etat.LIBRE:
			_guetter_le_saut()
		Etat.ATTIRE:
			_glisser(delta)
		Etat.REPOUSSE:
			_voler(delta)
	_au_sol = joueur.is_on_floor()
	global_position = joueur.global_position


func _guetter_le_saut() -> void:
	if not _au_sol or joueur.is_on_floor() or joueur.velocity.y < 1.0 \
			or not Conduite.libre(joueur) or Etourdissement.est_etourdi(joueur):
		return
	var sens: Vector3 = joueur.direction_demandee()
	var pole := pole_vise(sens if sens != Vector3.ZERO else joueur.devant())
	if pole == null:
		return
	if pole.couleur == couleur:
		_repousser(pole)
	else:
		tirer_vers(pole)


## Le pôle vers lequel mène [param sens], ou null : le mieux aligné.
func pole_vise(sens: Vector3) -> Node3D:
	var choisi: Node3D = null
	var meilleur := cos(deg_to_rad(float(_r["demi_angle"])))
	for pole: Node3D in poles:
		if not is_instance_valid(pole) or not pole.allume():
			continue
		var vers := pole.global_position - joueur.global_position
		vers.y = 0.0
		var portee := float(_r["portee_repousse_m" if pole.couleur == couleur else "portee_m"])
		if vers.length() > portee or vers.length() < 0.5:
			continue
		var accord := vers.normalized().dot(sens.normalized())
		if accord >= meilleur:
			meilleur = accord
			choisi = pole
	return choisi


# Un arc un peu bombé : il passe au-dessus du bord du socle.
func _glisser(delta: float) -> void:
	_part = minf(_part + delta / _duree, 1.0)
	joueur.global_position = _depart.lerp(_arrivee, _part) \
		+ Vector3.UP * sin(_part * PI) * float(_r["fleche_m"])
	if _part < 1.0:
		return
	var pole := _pole
	lacher()
	accroche.emit(pole)


func _repousser(pole: Node3D) -> void:
	if not Conduite.prendre(joueur):
		return
	etat = Etat.REPOUSSE
	var loin := joueur.global_position - pole.global_position
	loin.y = 0.0
	loin = loin.normalized() if loin.length() > 0.1 else -joueur.devant()
	var haut := float(_r["repousse_haut_ms"])
	var plat := float(_r["repousse_ms"])
	# Vers le milieu plutôt que dans le vide.
	var chute: Vector3 = joueur.global_position + loin * plat * haut * 2.0 / joueur.gravite
	if arene != null and arene.morceau_sous(chute) < 0:
		loin = arene.global_position - joueur.global_position
		loin.y = 0.0
		loin = loin.normalized()
	_elan = loin * plat + Vector3.UP * haut
	Formes.eclair(self, pole.global_position + Vector3.UP * 2.0, joueur.global_position + Vector3.UP)
	Formes.son(self, "repousse", joueur.global_position)
	repousse.emit(pole)


# Il vole, mais dirige sa chute avec ses touches de course.
func _voler(delta: float) -> void:
	_elan.y -= joueur.gravite * delta
	joueur.velocity = _elan + joueur.direction_demandee() * float(_r["pilotage_ms"])
	joueur.move_and_slide()
	if joueur.is_on_floor() and _elan.y <= 0.0 \
			or _elan.y < -float(_r["repousse_haut_ms"]) * 1.5:
		lacher()


func _montrer() -> void:
	if _anneaux.is_empty():
		return
	var teinte := Formes.couleur(couleur)
	for anneau in _anneaux:
		(anneau.material_override as StandardMaterial3D).albedo_color = teinte
	_anneaux[1].visible = couleur == "violet"
	_lampe.light_color = teinte
