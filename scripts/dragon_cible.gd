extends CharacterBody3D
## Ce que le joueur vise et frappe sur le dragon volant : même contrat que les
## ennemis (groupe "ennemis"), mais le corps est porté par dragon_combat.gd, qui
## décide aussi quand les coups portent. La scène est dans dragon.gd.

signal butin_pris
signal mort
## Un coup arrive alors que le dragon est hors d'atteinte.
signal coup_dans_le_vide
## Pour le journal : la vie retirée, ou un coup arrêté par le palier.
signal blesse(degats: int)
signal bloque_par_le_palier(degats: int)

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT, RETOUR }

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const TAILLE_SIGNE := 48
const TAILLE_SIGNE_PROCHE := 72

var personnage: Personnage
var etat := Etat.ATTAQUE
var donnees := {}
var niveaux_donnes := 0
var experience_donnee := 0
var rayon_corps := 0.0
var hauteur_visee := 2.0
var butin := {}
## Ce qu'on voit du corps, posé à la mort par dragon_combat.gd (corps_boss.gd).
var apparence: Node3D
var duree_cadavre := 0.0  # INF : jusqu'à la fouille
var touchable := false
## Il se cible même quand les coups ne portent pas (système
## "dragon_toujours_ciblable"), et les sorts mesurent la distance réelle.
var toujours_ciblable := false
## Posé après un piqué (tenu à jour par dragon_combat.gd).
var au_sol := false
## La vie ne descend pas sous ce nombre pour l'instant (paliers du combat).
var plancher := 0
## Ce que vaut un coup du héros en ce moment (tenu à jour par dragon_combat.gd) : bien plus
## quand il vole lui aussi. La jauge du coup ultime ne le compte pas (pouvoirs.gd).
var fois := 1.0
## Vrai : il s'enfuit, à bout de vie. Un coup de trop ne dit rien (coup_donne.gd).
var s_envole := false
## Quand ce palier descendra, pour /kill (tenu à jour par dragon_combat.gd).
var prochaine_etape := "à la prochaine étape du combat"
## La fonction qui termine son combat comme s'il était gagné, pour /kill. Posée par le combat.
var fin_gagnee := Callable()


func _init(fiche: Dictionary = {}) -> void:
	name = "Cible"
	top_level = true
	donnees = fiche
	personnage = Personnage.new(fiche.get("nom", "Dragon"), int(fiche.get("niveau", 1)),
			int(fiche.get("points_de_vie", 1)), 0)
	niveaux_donnes = int(fiche.get("niveaux_donnes", 0))
	rayon_corps = fiche.get("rayon_corps", 1.0)
	# Le groupe avant l'entrée dans la scène : la progression le lit à ce moment.
	add_to_group("ennemis")
	add_to_group("dragons_volants")
	collision_layer = 2
	collision_mask = 0
	var forme := CollisionShape3D.new()
	var boule := SphereShape3D.new()
	boule.radius = rayon_corps
	forme.shape = boule
	forme.position.y = 1.0
	add_child(forme)


func est_vivant() -> bool:
	return etat != Etat.MORT


## Vrai pour le dragon toujours ciblable tant qu'il vole : contre lui seulement,
## la portée se juge au lancement et le sort traverse le décor.
func suivi_en_vol() -> bool:
	return toujours_ciblable and not au_sol


## Tab et la visée automatique l'ignorent tant qu'on ne peut pas le blesser.
func hors_d_atteinte() -> bool:
	return not touchable and not toujours_ciblable


## Distance dans les trois dimensions d'un point au sol du tireur au bord du corps.
func distance_reelle(depuis: Vector3) -> float:
	return global_position.distance_to(depuis) - rayon_corps


## Pour /kill : ce qui le protège en ce moment, "" si rien (un palier n'en est pas : voir « plancher »).
func pourquoi_intouchable() -> String:
	return "" if touchable else "hors d'atteinte, à refaire quand on peut le frapper"


## Avant le critique et la résistance (coup_donne.gd) : tout coup du héros passe par là.
func degats_encaisses(montant: int, _en_zone: bool) -> int:
	return roundi(montant * fois)


func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0:
		return
	if not touchable:
		coup_dans_le_vide.emit()
		return
	var voulus := montant
	montant = mini(montant, personnage.obtenir_pv() - plancher)
	if montant <= 0:
		bloque_par_le_palier.emit(voulus)
		coup_dans_le_vide.emit()
		return
	personnage.modifier_pv(-montant)
	blesse.emit(montant)
	if not personnage.est_vivant():
		etat = Etat.MORT
		mort.emit()


## Distance à plat d'un point au bord du corps (négative : dedans).
func distance_bord(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length() - rayon_corps


# Il n'a rien à oublier à la mort du joueur : sa vie reste entamée.
func oublier_joueur() -> void:
	pass


func laisser(trouve: Dictionary) -> void:
	butin = trouve
	if butin.is_empty():
		return
	var signe := Label3D.new()
	signe.name = "SigneButin"
	signe.text = "✦"
	signe.font_size = TAILLE_SIGNE
	signe.pixel_size = 0.001
	signe.fixed_size = true
	signe.no_depth_test = true
	signe.outline_size = 16
	signe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signe.modulate = Color(Catalogue.obtenir_rarete(butin["rarete"])["couleur"])
	signe.position.y = 2.0
	Signes.habiller(signe, "butin", signe.modulate)
	add_child(signe)
	var invite := Label3D.new()
	invite.name = "Invite"
	invite.text = ToucheFouiller.invite("fouiller")
	invite.font_size = 32
	invite.outline_size = 8
	invite.pixel_size = signe.pixel_size
	invite.fixed_size = true
	invite.no_depth_test = true
	invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	invite.offset = Vector2(0.0, -64.0)
	invite.visible = false
	Signes.ecrire(invite)
	signe.add_child(invite)


func signaler_butin(a_portee: bool) -> void:
	var signe := get_node_or_null("SigneButin") as Label3D
	if signe == null:
		return
	signe.font_size = TAILLE_SIGNE_PROCHE if a_portee else TAILLE_SIGNE
	Signes.grandir(signe, a_portee)
	signe.get_node("Invite").visible = a_portee


func prendre_butin() -> void:
	if butin.is_empty():
		return
	butin = {}
	var signe := get_node_or_null("SigneButin")
	if signe != null:
		signe.queue_free()
	butin_pris.emit()
