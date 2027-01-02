python3 caverne-jeu.py '{"nom":"caverne-nord","graine":4,"tris":18000,"image":2048,"rugosite":0.8,"creux":0.8,"force_creux":0.8,"occlusion":14,"matiere":{"nom":"roche-falaise-sombre","motif":5,"gris":0.2,"teinte":[1.0,0.95,0.90],"relief":0.12,"force":0.8}}'
python3 pour-le-jeu.py caverne-nord caverne_nord Caverne-col 2048 2>&1 | grep "\[jeu\]\|Error"
