extends "res://outils/film_demo/joue/commun_film.gd"
## Quête 2, La porte : il attend la horde dans la cour, en face de la porte de gauche qu'elle enfonce. Elle cède :
## les bombes de Gaspard dans l'arche, puis la hache. Personne dans son dos : la vue reste derrière lui.

const PORTE := Vector3(93.7, 0.0, -30.0)
const PLACE := Vector3(92.3, 0.0, -17.0)
const SUIVRE_S := 4.5          # après le dernier mort : le jour se lève
const ANNONCE_S := 5.0         # Roland dit d'où ils viennent
const AVANT_S := 4.0           # les derniers coups sur la porte

var _debut_i := 0
var _breche_i := -1
var _porte: Node


func presse(etape: Dictionary) -> bool:
	return str(etape["id"]) in ["portes", "vague"]


func debut(p, etape: Dictionary) -> bool:
	if not presse(etape):
		return false
	arene(PLACE, 10.0, PORTE)
	if str(etape["id"]) == "portes":
		await p._aller_au_point(PLACE, 0.8)
		p._lacher_tout()
		await reculer_la_vue(p)
	else:
		_porte = p.get_first_node_in_group("chateau_cassable").portes["PorteGauche"]
		_debut_i = Engine.get_process_frames()
		cadreur.tourner("vague")
	p._noter("film : en place en %s, étape %s" % [p._joueur.global_position.round(), etape["id"]])
	return true


func image(p, etape: Dictionary) -> bool:
	if str(etape["id"]) == "portes":
		regarder(p, PORTE)
		return true
	if _breche_i < 0:
		# Rien ne passe encore : il ne gaspille ni bombe ni sort contre une porte fermée.
		if _porte.est_perce() or _porte.ouverte or not ennemis(p, 12.0).is_empty():
			_breche_i = Engine.get_process_frames()
			p._noter("film : la porte cède, %d ennemis" % ennemis(p, 40.0).size())
		else:
			_attendre_en_place(p)
			return true
	return se_battre(p)


func fin(p, etape: Dictionary) -> void:
	lacher(p)
	if str(etape["id"]) != "vague" or not heros_vivant(p):
		return
	p._noter("film : vague finie ; %s" % JSON.stringify(_faits))
	await attendre(p, SUIVRE_S)
	var ici := Engine.get_process_frames()
	if _breche_i - _debut_i > int((ANNONCE_S + AVANT_S + 1.0) * 60.0):
		cadreur.garder(_debut_i, _debut_i + int(ANNONCE_S * 60.0), "annonce")
		cadreur.garder(_breche_i - int(AVANT_S * 60.0), ici, "combat")
	else:
		cadreur.garder(_debut_i, ici, "tout")
	await cadreur.finir()
