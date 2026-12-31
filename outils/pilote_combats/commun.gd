extends RefCounted
## =============================================================================
## commun.gd — Ce que partagent les combats des quêtes, pour le pilote de l'alpha
## =============================================================================
## Un fichier par quête dans ce dossier, « <id de la quête>.gd » (04_le_phare.gd…), qui étend
## celui-ci. Ce que le pilote (outils/pilote_alpha.gd) en attend :
##   sait(cle) -> bool                 cette étape (« 04_le_phare/gardien »), il sait la jouer ;
##   jouer(p, der, cle) -> String      il la joue, et dit ce qu'il a fait (une ligne pour la table) ;
## [p] est le pilote lui-même : ses gestes de joueur seulement (_touche, _appuyer, _clic, _viser,
## _aller_vers, _combattre, _attendre) et ce qu'il lit (_distance, _personnage, _joueur, _camera).
## Rien n'est écrit dans le jeu : ni position, ni vie, ni dégâts, ni étape. Une étape qu'il ne
## finit pas reste au pilote, qui la dit (PILOTE ou JEU).
## Au journal du pilote, une ligne à chaque geste qui compte (p._noter), avec les valeurs.

var _pv_min := -1
var _pv_debut := -1


## Le nœud de la carte dont le script finit par [param fin] (« histoire_acte1b/phare.gd »).
static func noeud_au_script(p, fin: String) -> Node3D:
	for n: Node in p.root.find_children("*", "Node3D", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with(fin) and (n as Node3D).is_inside_tree():
			return n
	return null


static func vivant(n: Variant) -> bool:
	return n is Node3D and is_instance_valid(n) and (n as Node3D).is_inside_tree() and n.has_method("est_vivant") and n.est_vivant()


func heros_vivant(p) -> bool:
	if p._joueur == null or not is_instance_valid(p._joueur) or not p._joueur.is_inside_tree():
		return false
	var combat: Node = p._joueur.get_node_or_null("CombatJoueur")
	return combat != null and combat.est_vivant()


func vie(p) -> int:
	return int(p._personnage().obtenir_pv()) if heros_vivant(p) else 0


func vie_max(p) -> int:
	return int(p._personnage().obtenir_pv_max())


func suivre_la_vie(p) -> void:
	var v := vie(p)
	_pv_debut = v if _pv_debut < 0 else _pv_debut
	_pv_min = v if _pv_min < 0 else mini(_pv_min, v)


## Les chiffres d'un combat : « vie 412 → 120 (plus bas 88) sur 520, cible 0 / 300, 41 s ».
func chiffres(p, cible: Variant, debut: float) -> String:
	var reste := "à terre"
	if vivant(cible) and cible.get("personnage") != null:
		reste = "%d / %d" % [cible.personnage.obtenir_pv(), cible.personnage.obtenir_pv_max()]
	return "vie %d → %d (plus bas %d) sur %d ; cible %s ; %d s" % [_pv_debut, vie(p), _pv_min, vie_max(p), reste,
		roundi(p._temps - debut)]


## Se bat contre [param cible] comme un joueur (le combat du pilote : marcher à portée, clic
## droit pour engager, la touche 1), jusqu'à sa mort, celle du héros, l'étape changée, ou
## [param limite_s]. Vrai si elle est à terre.
func abattre(p, der, cle: String, cible: Node3D, limite_s := 240.0) -> bool:
	var debut: float = p._temps
	while vivant(cible) and heros_vivant(p) and not p._fini_sur_mort and p._temps - debut < limite_s:
		if der != null and cle != "" and der.cle_de_l_etape() != cle and not vivant(cible):
			break
		suivre_la_vie(p)
		await p._combattre(cible)
		suivre_la_vie(p)
	return not vivant(cible)
