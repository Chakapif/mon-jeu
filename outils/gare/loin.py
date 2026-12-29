# python3 outils/gare/loin.py assets/gare : les versions simples, vues de loin (« -loin.glb »), des gros modèles de la gare
# gltfpack fond les pièces et enlève des triangles ; on retire ensuite les images : dans le jeu, vue_de_loin.gd leur donne les matières du modèle entier, par leur nom.
import json,struct,subprocess,sys,os
PART={'klamath':.25,'klamath-tender':.35,'wagon-1922':.35,'quai_planches':.3,'halle_chaume':.5}   # la part de triangles visée ; gltfpack s'arrête à 1 % d'écart. Avec -sa et de .05 à .09, tout se froissait
def lire(f):
    b=open(f,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; return json.loads(b[20:20+n]),b[28+n:]
def triangles(g): return sum(g['accessors'][p['indices']]['count']//3 for m in g['meshes'] for p in m['primitives'])
for nom,part in PART.items():
    entree,sortie=f'{sys.argv[1]}/{nom}.glb',f'{sys.argv[1]}/{nom}-loin.glb'
    subprocess.run(['gltfpack','-i',entree,'-o',sortie,'-si',str(part),'-noq','-km'],check=True,stdout=subprocess.DEVNULL)
    g,corps=lire(sortie); avant,_=lire(entree)
    # Les images sont à la fin des données : on ne garde que les morceaux dont se servent les formes.
    neuf=b''; vues={}
    def garder(i):
        global neuf
        if i not in vues:
            v=dict(g['bufferViews'][i]); d=v.get('byteOffset',0); neuf+=b'\0'*(-len(neuf)%4); vues[i]=(len(vues),{**v,'byteOffset':len(neuf)}); neuf+=corps[d:d+v['byteLength']]
        return vues[i][0]
    for a in g['accessors']: a['bufferView']=garder(a['bufferView'])
    g['bufferViews']=[v for _,v in sorted(vues.values(),key=lambda x:x[0])]; g['materials']=[{'name':m['name']} for m in g['materials']]
    for cle in('images','textures','samplers','extensionsUsed','extensionsRequired'): g.pop(cle,None)
    neuf+=b'\0'*(-len(neuf)%4); g['buffers']=[{'byteLength':len(neuf)}]; j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4)
    open(sortie,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(j)+len(neuf))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(neuf),b'BIN\0')+neuf)
    print(nom,triangles(avant),'triangles, de loin',triangles(g),'en',sum(len(m['primitives']) for m in g['meshes']),'morceaux,',len(g['nodes']),'nœuds,',os.path.getsize(sortie)//1024,'Ko')
