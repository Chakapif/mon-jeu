extends RefCounted
## =============================================================================
## signes_duel.gd — Ce que la pierre dit pendant qu'un coup du duelliste est levé
## =============================================================================
##     var signe := Signes.esquiver(carte, coup, pied, sens)   le pavé se fend et se soulève, bord de braise
##     var signe := Signes.parer(carte, heros, d_ou)           une lumière d'or monte sous le héros
##     signe.suivre(part)                                      à chaque image, de 0 à 1
##     signe.accompagner(heros, part)                          la même, pour la lumière
##     signe.lacher(carte, il_frappe)                          le coup est tombé, ou annulé
## Les deux sont les annonces en relief du jeu (effets_zone/annonce.gd), matière « pierre » :
## le bord montré est celui qui blesse.

const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const Calques := preload("res://scripts/calques.gd")
const MATIERE := "pierre"
## Les couleurs de sa lame : comme le bord des annonces.
const BRAISE := Color("d8561c")
const OR := Color("f2cf90")


static func esquiver(carte: Node3D, coup: Dictionary, pied: Vector3, sens: Vector3) -> Node3D:
	var effet: Node3D = ANNONCE.instantiate()
	effet.boss = MATIERE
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
	return Annonce.sous(carte, MATIERE, heros, depuis)
