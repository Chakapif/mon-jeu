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

## Pourquoi un coup n'a rien retiré (dernier paramètre du signal, "" sinon).
const MANNEQUIN := "mannequin"  # il ne perd jamais de vie
const DEJA_MORT := "déjà mort"
const HORS_D_ATTEINTE := "hors d'atteinte"
const PALIER := "palier"        # sa vie est retenue pour l'instant (dragon volant, Sorcier)
const INTOUCHABLE := "intouchable"


## [param en_zone] : un éclat, pas un coup visé. Un ennemi solide l'encaisse mieux, et
## souffre plus quand il est ouvert (ennemi.gd, degats_encaisses()).
static func porter(cible: Node3D, voulu: int, en_zone := false) -> void:
	if cible.has_method("degats_encaisses"):
		voulu = cible.degats_encaisses(voulu, en_zone)
	if voulu <= 0:
		return
	var personnage: Personnage = cible.get("personnage")
	var avant := personnage.obtenir_pv() if personnage != null else 0
	var evite := DEJA_MORT if personnage != null and avant <= 0 else ""
	cible.subir_degats(voulu)
	# Sans fiche de personnage, on ne sait pas mesurer : on croit le coup.
	var pris := maxi(avant - personnage.obtenir_pv(), 0) if personnage != null else voulu
	if pris == 0 and evite == "":
		evite = _pourquoi(cible, avant)
	var racine := cible.get_tree().root
	racine.get_node("Joueur").coup_donne.emit(
		cible, racine.get_node("Debug").coup_en_cours(), voulu, pris, evite)


static func _pourquoi(cible: Node3D, pv: int) -> String:
	if cible.get("ne_perd_jamais_de_vie") == true:
		return MANNEQUIN
	if cible.get("touchable") == false:
		return HORS_D_ATTEINTE
	if cible.get("sans_perte") == true or cible.get("plancher") != null and cible.plancher >= pv:
		return PALIER
	return INTOUCHABLE
