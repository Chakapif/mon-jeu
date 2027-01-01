extends RefCounted
## =============================================================================
## commandes_des_joueurs.gd — Ce qu'un joueur peut taper au chat
## =============================================================================
## Quand le chat ne sert qu'à écrire (terminal_test.gd, « sans_commandes »), une ligne qui commence
## par « / » passe par ici :
##   - une des commandes libres (joueurs.json, « commandes_libres ») se lance ;
##   - toute autre commande du jeu est refusée : maitre_du_jeu.gd dit qui y a droit ;
##   - le reste n'est pas une commande : c'est un message.
## La liste des commandes n'est écrite nulle part ici : c'est celle que le jeu a en ce moment
## (commandes_terminal.gd) et celle de l'aide (chat_lisible.json). Une nouvelle est donc refusée d'office.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const AideCommandes := preload("res://scripts/aide_commandes.gd")
const Groupees := preload("res://scripts/commandes_groupees.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const RIEN := "Rien à faire avec ça ici"
const POUR_ECRIRE := "Ici, le chat ne sert qu'à écrire"  # la découverte guidée, chez nous


## Celles qui restent libres : {nom: ce qu'elle fait}, dans l'ordre de /aide.
static func libres() -> Dictionary:
	return VersionJoueurs.donnees().get("commandes_libres", {})


static func nom_de(texte: String) -> String:
	return Mots.simple(texte.strip_edges().get_slice(" ", 0).substr(1), true) if texte.strip_edges().begins_with("/") else ""


## Toutes celles que le jeu connaît en ce moment, libres ou non, sauf la capture.
static func toutes() -> PackedStringArray:
	var noms := {}
	for liste: Array in [Commandes.commencant_par(""), AideCommandes.donnees()["commandes"].keys(),
			Groupees.groupes().map(func(g: Dictionary) -> String: return g["id"])]:
		for nom: String in liste:
			if Commandes.commentaire_de_capture("/" + nom) == null:
				noms[nom] = true
	return PackedStringArray(noms.keys())


## La réponse du jeu à cette ligne ; "" : c'est un message. [param capture] : la touche de capture.
static func repondre(texte: String, capture: String) -> String:
	texte = Commandes.bonne_ecriture(texte)
	var nom := nom_de(texte)
	if nom == "" or not (libres().has(nom) or nom in toutes()):
		return ""
	if not libres().has(nom):
		return POUR_ECRIRE if MaitreDuJeu.oui() else MaitreDuJeu.REFUS
	if nom == "aide":
		var lignes := libres().keys().map(func(n: String) -> String: return "/%s : %s" % [n, libres()[n]])
		return "\n".join(lignes + ["%s, ou /print : prendre une capture et la commenter" % capture])
	return Commandes.executer("/" + nom) if Commandes.a_une_fonction(nom) else RIEN
