extends RefCounted
## =============================================================================
## signes_duel.gd — Ce que la pierre dit pendant qu'un coup du duelliste est levé
## =============================================================================
##     var signe := Signes.esquiver(carte, coup, pied, sens)   le pavé se fend et se soulève, de la braise dans les fentes
##     var signe := Signes.parer(carte, heros, d_ou)           une lumière d'or monte sous le héros
##     signe.suivre(part)                                      à chaque image, de 0 à 1
##     signe.accompagner(heros, part)                          la même, pour la lumière
##     signe.lacher(carte, il_frappe)                          le coup est tombé, ou annulé
## Les deux sont les annonces en relief du jeu, matière « pierre », au bord cassé
## (annonce_fendue.gd) : la cassure longe ce qui blesse, sans jamais y entrer.

const Annonce := preload("res://scripts/lieux/annonce_fendue.gd")
const Calques := preload("res://scripts/calques.gd")
const MATIERE := "pierre"
## Les couleurs de sa lame : comme le bord des annonces.
const BRAISE := Color("d8561c")
const OR := Color("f2cf90")
## La poussière et les cailloux du pavé.
const PAVE := Color("4b423b")


static func esquiver(carte: Node3D, coup: Dictionary, pied: Vector3, sens: Vector3) -> Node3D:
	var effet := Annonce.new()
	effet.boss = MATIERE
	effet.teinte_du_sol = PAVE
	effet.geste = "esquiver"
	effet.relief = Annonce.relief_du_monde(carte, Calques.DECOR)
	carte.add_child(effet)
	var portee := float(coup["portee_m"])
	var zone: Array
	match coup["forme"]:
		"bande": zone = Annonce.bande(Vector3.ZERO, sens, float(coup["largeur_m"]), portee)
		"rond": zone = Annonce.rond(portee)
		_: zone = Annonce.cone(Vector3.ZERO, sens, float(coup["demi_angle_deg"]) * 2.0, portee)
	effet.annoncer(Transform3D(Basis.IDENTITY, pied), zone[0], zone[1], pied)
	return effet


static func parer(carte: Node3D, heros: Node3D, depuis: Vector3) -> Node3D:
	var effet := Annonce.new()
	effet.boss = MATIERE
	effet.teinte_du_sol = PAVE
	effet.geste = "parer"
	carte.add_child(effet)
	var zone := Annonce.rond(Annonce.PARER_M)
	effet.annoncer(Transform3D(Basis.IDENTITY, heros.global_position), zone[0], zone[1], depuis)
	return effet
