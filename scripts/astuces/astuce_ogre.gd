extends RefCounted
## =============================================================================
## astuce_ogre.gd — Sa massue écrase aussi les siens, et reste coincée
## =============================================================================
## L'astuce du coin de la Rivière, trouvée à son nom par gardien_d_epreuve.gd. Le héros attire
## la foule aux pieds de l'Ogre et sort : ceux qui restent dessous meurent, l'Ogre y perd de
## sa vie, et il ne peut plus rien faire le temps de relever sa massue. C'est là qu'on saute
## dedans. Aucun squelette dessous : la massue rebondit, il recommence.
## Réglages : epreuves.json, son coin, « astuce ».

const FouleDeCoin := preload("res://scripts/foule_de_coin.gd")


static func sur_impact(gardien: CharacterBody3D, pris: Array) -> void:
	if pris.is_empty():
		return
	for ennemi: Node in pris:
		FouleDeCoin.faire_tomber(ennemi)
	gardien.payer(pris.size())
	gardien.rester_coince(float(gardien.astuce["coince_s"]))
