extends Node3D
## =============================================================================
## eclatement.gd — Un filon qui va éclater : zone rouge, mèche, puis la roche vole
## =============================================================================
## Créé par prospecteur.gd quand le joueur a gardé le clic jusqu'au bout. Tout le monde
## est pris : le héros s'il n'est pas sorti, les ennemis qu'il a attirés là. Un mur
## protège. Réglages : data/metiers.json, « eclat ».

signal fini(heros_touche: bool)

const Effets := preload("res://scripts/effets_danger.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const HAUTEUR := 3.0
const TRANCHES := 28
const RECHERCHE_SOL := 5.0
const NOM_DU_COUP := "filon"

var filon: StaticBody3D
var reglages := {}
var fissure := PackedVector3Array()
var rayon := 4.0
var temps := 0.0


func _ready() -> void:
	name = "Eclatement"
	top_level = true
	global_position = filon.global_position
	Effets.disque(self, rayon, ROUGE, RECHERCHE_SOL)
	var bord := PackedVector3Array()
	for i in TRANCHES:
		bord.append(global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / TRANCHES) * rayon)
	Effets.lisere(self, bord, 0.6, ROUGE, RECHERCHE_SOL)


func _physics_process(delta: float) -> void:
	temps += delta
	var part := clampf(temps / float(reglages["meche_s"]), 0.0, 1.0)
	filon.fissurer(fissure, Vector3.ZERO, 0.0, part)
	if part >= 1.0:
		set_physics_process(false)
		_eclater()


func dans_la_zone(point: Vector3) -> bool:
	var ecart := point - global_position
	return Vector2(ecart.x, ecart.z).length() <= rayon and absf(ecart.y) < HAUTEUR


func _eclater() -> void:
	filon.eclater(rayon)
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	get_node("/root/Sons").jouer("bombe_feu_impact", global_position)
	var heros_touche := false
	var ennemis := 0
	for groupe in ["joueur", "ennemis"]:
		for cible: Node3D in get_tree().get_nodes_in_group(groupe):
			if not dans_la_zone(cible.global_position) or not _a_decouvert(cible):
				continue
			if groupe == "joueur":
				heros_touche = true
				_blesser_le_heros(cible)
			elif cible.has_method("est_vivant") and cible.est_vivant():
				ennemis += 1
				get_node("/root/Debug").annoncer_coup(NOM_DU_COUP)
				var heros: Personnage = get_node("/root/Joueur").personnage
				Explosion.blesser(cible, heros.degats_portes(int(reglages["degats"]), 0), false)
			Bousculade.bousculer(cible, _fuite(cible), float(reglages["recul_m"]))
	get_node("/root/Debug").noter("metier", "filon éclaté : héros %s, %d ennemi(s) touché(s)" % [
		"touché" if heros_touche else "à l'abri", ennemis])
	fini.emit(heros_touche)
	queue_free()


func _a_decouvert(cible: Node3D) -> bool:
	return Explosion.voit(self, global_position + Vector3.UP, cible.global_position + Explosion.HAUTEUR_CORPS, cible) \
		or Explosion.voit(self, global_position + Vector3.UP, cible.global_position + Explosion.HAUTEUR_TETE, cible)


func _fuite(cible: Node3D) -> Vector3:
	var sens := cible.global_position - global_position
	sens.y = 0.0
	return sens if sens.length() > 0.05 else Vector3.FORWARD


# Zone rouge, comme une météorite : le bouclier n'y peut rien.
func _blesser_le_heros(cible: Node3D) -> void:
	get_node("/root/Debug").annoncer_attaque(NOM_DU_COUP, "éclatement")
	cible.get_node("CombatJoueur").recevoir_degats(
		roundi(get_node("/root/Joueur").personnage.obtenir_pv_max() * float(reglages["part_de_vie"])), true, "un filon qui éclate")
