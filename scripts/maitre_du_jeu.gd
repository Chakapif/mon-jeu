extends RefCounted
## =============================================================================
## maitre_du_jeu.gd — Qui est maître du jeu (MJ), et qui est joueur
## =============================================================================
## Le seul endroit qui le dit. Aujourd'hui : la version des joueurs (livraison/joueurs.gd)
## n'a aucun MJ ; la nôtre, lancée depuis le dépôt, en est une. Les clés de MJ (#1557) ne sont pas
## encore dans le jeu : le jour où elles y seront, c'est ici qu'elles se demandent.

const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const REFUS := "Réservé aux maîtres du jeu"


static func oui() -> bool:
	return not VersionJoueurs.actif()
