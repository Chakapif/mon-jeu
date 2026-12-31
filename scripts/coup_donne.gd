extends RefCounted
## =============================================================================
## coup_donne.gd — Le seul endroit où un coup du héros blesse un ennemi
## =============================================================================
## Tout coup du héros passe par porter() : épée, coup automatique, tir, explosion.
## Il mesure la vie vraiment perdue, puis prévient par UN signal, coup_donne de
## l'autoload Joueur. Les chiffres à l'écran et le journal écoutent celui-là : un
## nouveau sort n'a rien d'autre à brancher.
##
## Avant d'appeler porter() ou Explosion.blesser(), dire quel sort frappe :
##   get_node("/root/Debug").annoncer_coup("foudre")
##
## C'est aussi ici que se tire le coup critique (caracteristiques.gd) : une fois par
## ennemi touché. Et ici qu'un ennemi résiste à l'élément du sort (resistances.gd).

const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Resistances := preload("res://scripts/resistances.gd")

## Pourquoi un coup n'a rien retiré (dernier paramètre du signal, "" sinon).
const MANNEQUIN := "mannequin"  # il ne perd jamais de vie
const DEJA_MORT := "déjà mort"
const HORS_D_ATTEINTE := "hors d'atteinte"
const PALIER := "palier"        # sa vie est retenue pour l'instant (dragon volant, Sorcier)
const INTOUCHABLE := "intouchable"
const S_ENVOLE := "s'envole"      # le dragon volant à bout de vie : rien d'écrit
const DE_TROP_LOIN := "de trop loin"  # parti de l'extérieur de la zone qu'il défend : rien d'écrit
const EPARGNE := "épargné"        # pas à combattre maintenant (ennemi.gd, epargner())


## D'où est parti le tir qui touche en ce moment (projectile.gd) ; null : là où est le héros.
static var parti_de: Variant = null


## Renvoie la force du coup, critique et résistance compris : c'est elle qui va au
## journal.
## [param critiquable] : faux pour ce qui découle d'un autre coup (une brûlure).
## [param en_zone] : un éclat, pas un coup visé. Un ennemi solide l'encaisse mieux, et
## souffre plus quand il est ouvert (ennemi.gd, degats_encaisses()).
static func porter(cible: Node3D, voulu: int, critiquable := true, en_zone := false) -> int:
	# Même un boss qui reçoit ses coups à sa façon (boss.gd, gardien.gd) : rien ne passe.
	if cible.has_method("refuser") and cible.refuser("coup de %d" % voulu):
		cible.get_tree().root.get_node("Joueur").coup_donne.emit(cible, cible.get_tree().root.get_node("Debug").coup_en_cours(), voulu, 0, EPARGNE, false)
		return 0
	if cible.has_method("craint_un_coup_de"):
		var heros := cible.get_tree().get_first_node_in_group("joueur") as Node3D
		var d_ou: Variant = parti_de if parti_de is Vector3 else (heros.global_position if heros != null else null)
		if d_ou is Vector3 and not cible.craint_un_coup_de(d_ou):
			cible.get_tree().root.get_node("Joueur").coup_donne.emit(cible, cible.get_tree().root.get_node("Debug").coup_en_cours(), voulu, 0, DE_TROP_LOIN, false)
			return 0
	if cible.has_method("degats_encaisses"):
		voulu = cible.degats_encaisses(voulu, en_zone)
	if voulu <= 0:
		return 0
	var racine := cible.get_tree().root
	var critique: bool = critiquable and racine.get_node("Joueur").personnage.reussit_un_critique()
	if critique:
		voulu = roundi(voulu * float(Caracteristiques.reglage("critique_multiplie")))
	voulu = Resistances.reduire(cible, voulu, racine.get_node("Debug").coup_en_cours())
	var personnage: Personnage = cible.get("personnage")
	var avant := personnage.obtenir_pv() if personnage != null else 0
	var evite := DEJA_MORT if personnage != null and avant <= 0 else ""
	if not _depuis_un_abri(cible):
		cible.subir_degats(voulu)
	# Sans fiche de personnage, on ne sait pas mesurer : on croit le coup.
	var pris := maxi(avant - personnage.obtenir_pv(), 0) if personnage != null else voulu
	if pris == 0 and evite == "":
		evite = _pourquoi(cible, avant)
	var debug := racine.get_node("Debug")
	if critique:
		debug.noter("combat", "critique : %s, %d sur %s" % [debug.coup_en_cours(), voulu, debug.id_de(cible)])
	racine.get_node("Joueur").coup_donne.emit(cible, debug.coup_en_cours(), voulu, pris, evite, critique)
	return voulu


static func _pourquoi(cible: Node3D, pv: int) -> String:
	if cible.get("ne_perd_jamais_de_vie") == true:
		return MANNEQUIN
	if cible.get("s_envole") == true:
		return S_ENVOLE
	if cible.get("touchable") == false:
		return HORS_D_ATTEINTE
	if cible.get("plancher") != null and cible.plancher >= pv:
		return PALIER
	return INTOUCHABLE


# Un ennemi qui n'entre pas rentre à son poste dès que le héros est dans un bâtiment
# ouvert : il mourrait en chemin sans se défendre. Celui qui entre renonce aussi, si le
# héros grimpe là où aucun coup ne l'atteint (un créneau). « abri_sans_tirs » dit d'où les
# coups ne comptent pas ; le joueur voit alors « Bloqué ».
static func _depuis_un_abri(cible: Node3D) -> bool:
	var heros := cible.get_tree().get_first_node_in_group("joueur") as Node3D
	return "poste" in cible and heros != null and cible.get_tree().get_nodes_in_group("batiments_ouverts").any(
		func(batiment: Node) -> bool: return batiment.get("abri_sans_tirs") == true and batiment.porte(heros.global_position) \
			and (not batiment.laisse_entrer(cible) or cible.get("route") != null and cible.route.renonce()))
