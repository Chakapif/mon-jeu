extends "res://outils/films/film.gd"
## =============================================================================
## combat_esprit.gd — La base des films d'un esprit : le combat entier
## =============================================================================
## Le héros est joué par le pilote de cet esprit, déjà écrit pour les tests
## (scripts/boss_final/<élément>/pilote_*.gd). Le film s'arrête à l'autel, ou s'il tombe.
## Un scénario remplit element et titre dans _init(), puis creer_pilote() et commenter().
## Exemple : scenarios/griffon.gd.

const Heros := preload("res://outils/films/heros_film.gd")

var element := ""     # « air », « eau », « feu », « terre » ou « foudre »
var titre := ""
var arme := "arc"     # « epee » : il a aussi un écu
var limite_s := 240.0
var arene: Node3D     # la plateforme de l'esprit


# --- À remplir dans un scénario ----------------------------------------------------

func creer_pilote() -> RefCounted:
	return null


## Avant le combat : fixer un tirage au sort, par exemple.
func regler() -> void:
	pass


## Appelé à chaque instant du combat : les petits textes, avec une_fois().
func commenter() -> void:
	pass


## Lâche toutes les touches.
func relacher(joue: RefCounted) -> void:
	joue.tout_relacher()


# --- Déroulement --------------------------------------------------------------------

func quel_systeme() -> String:
	return "boss_final"


func preparer() -> void:
	Heros.preparer(donnees, 60, "rare", [arme] + (["ecu"] if arme == "epee" else []) + Heros.TENUE)
	vue_derriere = false  # ces pilotes tournent la vue eux-mêmes
	var boss: Node = get_first_node_in_group("boss_final")
	boss.entrer()
	await secondes(0.3)
	boss.aller_a_la_plateforme(element)
	await physics_frame
	arene = boss.plateforme


func raconter() -> void:
	var fini := [false]
	arene.autel_touche.connect(func(_element: String) -> void: fini[0] = true)
	regler()
	titrer(titre, "Héros de niveau 60, équipement bleu, joué par un pilote")
	var joue := creer_pilote()
	var debut := Engine.get_physics_frames()
	# Dans ces combats, un héros abattu peut rester à 1 point de vie : c'est perdu aussi.
	await attendre(func() -> bool: return fini[0] or donnees.personnage.obtenir_pv() <= 1, limite_s, func() -> void:
		commenter()
		joue.jouer(1.0 / Engine.physics_ticks_per_second))
	relacher(joue)
	verifier("il touche l'autel en %d s, avec %d %% de vie" % [(Engine.get_physics_frames() - debut) / Engine.physics_ticks_per_second,
		100 * donnees.personnage.obtenir_pv() / donnees.personnage.obtenir_pv_max()], fini[0])
	await secondes(4.0)


## Une nouveauté : son texte passe la première fois, puis plus jamais.
func une_fois(nom: String, effet: String, geste: String) -> void:
	if not textes.connu(nom):
		textes.annoncer(nom, effet, geste)
