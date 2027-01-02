extends "res://outils/film_demo/joue/commun_film.gd"
## Quête 2, La porte : il attend la horde dans la cour, en face de la porte de gauche qu'elle enfonce. Elle cède :
## l'épée et le feu d'abord, les bombes de Gaspard quand il est débordé. Personne dans son dos : la vue reste derrière lui.

const PORTE := Vector3(93.7, 0.0, -30.0)
const PLACE := Vector3(93.0, 0.0, -18.0)
const RETRAIT := Vector3(90.0, 0.0, -9.5)   # il attend là, et vient se placer quand Roland dit d'où ils viennent
const CHEMIN := [Vector3(78.0, 0.0, -8.0)]   # par l'allée : ni étal ni toit contre la vue
const SUIVRE_S := 2.0          # après le dernier mort : le jour se lève
const DIT_S := 2.6             # l'objectif s'affiche, puis Roland dit d'où ils viennent
const ANNONCE_S := 2.8
const AVANT_S := 1.4           # les derniers coups sur la porte

var _debut_i := 0
var _breche_i := -1
var _porte: Node


func presse(etape: Dictionary) -> bool:
	return str(etape["id"]) in ["portes", "vague"]


func debut(p, etape: Dictionary) -> bool:
	if not presse(etape):
		return false
	arene(PLACE, 7.0, PORTE)     # loin de l'étal des armures : dos à lui, la vue du jeu saute
	objets_apres_s = 11.0
	if str(etape["id"]) == "portes":
		await reculer_la_vue(p)
		var i := Engine.get_process_frames()
		cadreur.tourner("cloche")
		for ou: Vector3 in CHEMIN:
			await p._aller_au_point(ou, 2.0)
		await p._aller_au_point(RETRAIT, 1.5)
		p._lacher_tout()
		cadreur.garder(i, mini(Engine.get_process_frames(), i + 420), "cloche")
		cadreur.couper()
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
			if Engine.get_process_frames() > _debut_i + int((DIT_S + 0.6) * 60.0):
				_attendre_en_place(p)
			else:
				regarder(p, PORTE)
			return true
	return se_battre(p)


func fin(p, etape: Dictionary) -> void:
	lacher(p)
	if str(etape["id"]) != "vague" or not heros_vivant(p):
		return
	p._noter("film : vague finie ; %s" % JSON.stringify(_faits))
	await attendre(p, SUIVRE_S)
	var de := _debut_i + int(DIT_S * 60.0)
	cadreur.garder(de, mini(de + int(ANNONCE_S * 60.0), _breche_i), "annonce")
	cadreur.garder(maxi(_breche_i - int(AVANT_S * 60.0), de), Engine.get_process_frames(), "combat")
	await cadreur.finir()
