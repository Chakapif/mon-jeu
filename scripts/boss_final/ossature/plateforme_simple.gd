extends PlateformeElement
## =============================================================================
## plateforme_simple.gd — À la place d'une plateforme pas encore faite
## =============================================================================
## Un rond de pierre à la couleur de l'élément, un mannequin à abattre, un autel.
## Remplacée toute seule dès que scenes/boss_final/<élément>/plateforme.tscn existe.

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Cible := preload("res://scripts/boss_final/ossature/cible.gd")
const Autel := preload("res://scripts/boss_final/ossature/autel.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Calques := preload("res://scripts/calques.gd")

var mannequin: Cible
var autel: Autel

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")


func _ready() -> void:
	var fiche: Dictionary = _reglages["plateforme_simple"]
	var couleur := Color(_reglages["couleurs"][element])
	var rayon := float(fiche["diametre"]) / 2.0
	var sol := StaticBody3D.new()
	sol.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = rayon
	forme.shape.height = 2.0
	sol.add_child(forme)
	sol.position.y = -1.0
	add_child(sol)
	var disque := CylinderMesh.new()
	disque.top_radius = rayon
	disque.bottom_radius = rayon * 0.6
	disque.height = 2.0
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur.darkened(0.35)
	disque.material = matiere
	Dalle._maille(sol, disque, Vector3.ZERO)
	var repere := Marker3D.new()
	repere.name = ARRIVEE
	repere.position = Vector3(0.0, 0.1, rayon * 0.7)
	add_child(repere)
	autel = Autel.new()
	autel.name = "Autel"
	autel.couleur = couleur
	autel.position = Vector3(0.0, 0.0, -rayon * 0.7)
	autel.touche.connect(func(_joueur: Node3D) -> void: autel_touche.emit(element))
	add_child(autel)


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs, les_acquis)
	var vie := VieSelonNiveau.vie_pour(joueurs[0], float(_reglages["plateforme_simple"]["tient_s"]))
	mannequin = Cible.new({"nom": "Mannequin", "points_de_vie": vie, "rayon_corps": 0.8})
	mannequin.name = "Mannequin"
	var corps := CapsuleMesh.new()
	corps.radius = 0.6
	corps.height = 2.4
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(_reglages["couleurs"][element])
	corps.material = matiere
	add_child(mannequin)
	mannequin.apparence = Dalle._maille(mannequin, corps, Vector3(0.0, 1.2, 0.0))
	mannequin.touchable = true
	mannequin.mort.connect(_sur_mort)


func arreter() -> void:
	super()
	if is_instance_valid(mannequin):
		mannequin.touchable = false


func _sur_mort() -> void:
	mannequin.apparence.rotation.x = PI / 2.0
	mannequin.apparence.position.y = 0.6
	miniboss_vaincu.emit()
	autel.ouvrir()


func _physics_process(_delta: float) -> void:
	if not en_cours:
		return
	for joueur in joueurs:
		if OutilsJoueur.vivant(joueur) \
				and joueur.global_position.y < global_position.y - float(_reglages["plateforme_simple"]["chute"]):
			OutilsJoueur.poser(joueur, arrivee())
			punitions.appliquer(joueur, "air", "chute")
