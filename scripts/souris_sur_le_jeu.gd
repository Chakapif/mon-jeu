extends RefCounted
## =============================================================================
## souris_sur_le_jeu.gd — La souris est sur le jeu, pas sur une fenêtre
## =============================================================================
##     if not SourisSurLeJeu.oui(self): return
## La seule règle pour tout ce qui réagit à la souris dans le monde : survol (barre de vie
## d'un mur, nom d'un habitant, forme du curseur, texte d'un corps), cible et clic. Quand le
## pointeur est sur une fenêtre (sac, profil, talents, marchand, F1, journal, options…),
## rien de ce qui est derrière ne réagit, et rien n'en est écrit au journal. Godot le sait
## déjà : le contrôle sous la souris (Viewport.gui_get_hovered_control). Une fenêtre de plus
## n'a rien à faire ici. Tourner la vue à la souris et les touches de combat n'y passent pas.


static func oui(noeud: Node) -> bool:
	var vue := noeud.get_viewport() if noeud != null and noeud.is_inside_tree() else null
	return vue != null and vue.gui_get_hovered_control() == null
