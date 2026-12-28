extends "res://scripts/boss_final/foudre/cible.gd"
## =============================================================================
## pylone.gd — Un pylône bleu ou violet, sur un socle trop haut pour y sauter
## =============================================================================
## Seul le courant y amène : il faut porter la couleur contraire et sauter vers
## lui. Une fois dessus, n'importe quel coup l'éteint. Il se rallume tout seul au
## bout de « rallume_s » secondes. Frappé d'en bas, il ne fait que des étincelles.
## Le socle se décharge sous qui s'y attarde.

signal eteint
signal rallume
signal electrocute(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Calques := preload("res://scripts/calques.gd")

var couleur := "bleu"
## joueur -> aimant, tenu par la plateforme.
var aimants := {}
## Vrai : il reste éteint (les quatre le sont, ou la phase est finie).
var fige := false

var _r: Dictionary = Formes.reglages()["pylones"]
var _rallume_dans := 0.0
var _perches := {}  # joueur -> secondes passées sur le socle
var _colonne: StandardMaterial3D
var _signes: Array[MeshInstance3D] = []
var _lampe: OmniLight3D
var _dessus: MeshInstance3D


func _init(la_couleur := "bleu") -> void:
	super("Pylône", 1)
	couleur = la_couleur
	rayon_corps = 0.5
	hauteur_visee = 2.5


func _ready() -> void:
	var hauteur := float(_r["socle_hauteur_m"])
	var rayon := float(_r["socle_rayon_m"])
	position.y = hauteur
	var tronc := CylinderShape3D.new()
	tronc.radius = 0.45
	tronc.height = 4.0
	var forme := CollisionShape3D.new()
	forme.shape = tronc
	forme.position.y = 2.0
	add_child(forme)

	var socle := StaticBody3D.new()
	# La caméra le traverse, comme un arbre : dos au socle, elle se collait à la tête
	# du joueur. Ce qui est tout près d'elle s'efface.
	socle.collision_layer = Calques.ARBRES
	socle.collision_mask = 0
	var pied := CylinderShape3D.new()
	pied.radius = rayon
	pied.height = hauteur
	var forme_du_socle := CollisionShape3D.new()
	forme_du_socle.shape = pied
	socle.add_child(forme_du_socle)
	socle.position.y = -hauteur / 2.0
	add_child(socle)
	var roche := StandardMaterial3D.new()
	roche.albedo_color = Color(0.16, 0.17, 0.24)
	roche.metallic = 0.6
	roche.roughness = 0.4
	roche.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	roche.distance_fade_min_distance = 2.5
	roche.distance_fade_max_distance = 5.5
	socle.add_child(Formes.maille(_cylindre(rayon, rayon * 1.15, hauteur), roche))

	_dessus = Formes.maille(_cylindre(rayon * 0.95, rayon * 0.95, 0.05), Formes.lumineuse(Color(1, 1, 1, 0.01)))
	_dessus.position.y = 0.04
	add_child(_dessus)
	_colonne = Formes.lumineuse(Color.WHITE)
	apparence = Formes.maille(_cylindre(0.22, 0.42, 4.0), _colonne)
	apparence.position.y = 2.0
	add_child(apparence)
	# Un anneau pour le bleu, deux pour le violet, comme aux pieds du joueur.
	for i in 2 if couleur == "violet" else 1:
		var signe := Formes.anneau(1.0, 0.16, Formes.lumineuse(Formes.couleur(couleur)))
		signe.position.y = 4.4 + 0.6 * i
		add_child(signe)
		_signes.append(signe)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Formes.couleur(couleur)
	_lampe.omni_range = 13.0
	_lampe.position.y = 4.5
	add_child(_lampe)
	coup_dans_le_vide.connect(func() -> void:
		EffetsSorts.etincelle(self, global_position + Vector3.UP * 1.5))
	_montrer()


func allume() -> bool:
	return est_vivant()


## Où se pose celui que le courant amène de [param depuis].
func place_d_accroche(depuis: Vector3) -> Vector3:
	var vers := depuis - global_position
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.1 else Vector3.BACK
	return global_position + vers * float(_r["accroche_m"]) + Vector3.UP * 0.05


## Vrai si [param joueur] est monté sur le socle.
func porte(joueur: Node3D) -> bool:
	return Formes.a_plat(joueur.global_position, global_position) <= float(_r["prise_m"]) \
		and joueur.global_position.y > global_position.y - 0.3


func subir_degats(montant: int) -> void:
	if montant <= 0 or not allume():
		return
	for joueur: Node3D in aimants:
		if is_instance_valid(joueur) and porte(joueur) and aimants[joueur].couleur != couleur:
			eteindre()
			return
	coup_dans_le_vide.emit()


func eteindre() -> void:
	if not allume():
		return
	etat = Etat.MORT
	_rallume_dans = float(_r["rallume_s"])
	_montrer()
	Formes.son(self, "eteint", global_position)
	eteint.emit()


func rallumer() -> void:
	if allume():
		return
	etat = Etat.ATTAQUE
	_montrer()
	rallume.emit()


func _physics_process(delta: float) -> void:
	if not allume() and not fige:
		_rallume_dans -= delta
		if _rallume_dans <= 0.0:
			rallumer()
	var plus_long := 0.0
	touchable = false
	for joueur: Node3D in aimants:
		if not is_instance_valid(joueur) or not porte(joueur) or aimants[joueur].intouchable():
			_perches.erase(joueur)
			continue
		touchable = true
		_perches[joueur] = _perches.get(joueur, 0.0) + delta
		if _perches[joueur] >= float(_r["socle_decharge_s"]):
			_perches[joueur] = 0.0
			Formes.son(self, "decharge", global_position)
			electrocute.emit(joueur)
		plus_long = maxf(plus_long, _perches[joueur])
	(_dessus.material_override as StandardMaterial3D).albedo_color.a = \
		0.01 + 0.6 * plus_long / float(_r["socle_decharge_s"])


func _montrer() -> void:
	var teinte := Formes.couleur(couleur) if allume() else Color(0.12, 0.12, 0.16)
	_colonne.albedo_color = teinte
	for signe in _signes:
		signe.visible = allume()
	_lampe.visible = allume()


func _cylindre(haut: float, bas: float, hauteur: float) -> CylinderMesh:
	var forme := CylinderMesh.new()
	forme.top_radius = haut
	forme.bottom_radius = bas
	forme.height = hauteur
	forme.radial_segments = 24
	return forme
