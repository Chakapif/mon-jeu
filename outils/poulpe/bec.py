# bec.py : le vrai bec du poulpe, tiré d'un calmar de Humboldt ; une bibliothèque, pas une commande.
from monstre import *
def bec(matiere,taille,lieu,vers,haut,tri=30000):
    """Le vrai bec (calmar de Humboldt). taille : longueur en m ; vers : où il mord ; haut : côté de la grande mâchoire."""
    f=B+'sources/0863f330/leger.npz'
    if not os.path.exists(f):
        from arbre import charger
        from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
        V,U,F,T=None,None,None,None
        from glb import Glb
        g=Glb(B+'sources/0863f330/modele.glb'); j=g.j; V=[];F=[];b=0
        for m in j['meshes']:
            p=m['primitives'][0]; v=g.acc(p['attributes']['POSITION']); V.append(v); F.append(g.acc(p['indices']).reshape(-1,3).astype(np.int64)+b); b+=len(v)
        V=np.vstack(V);F=np.vstack(F); q,i=np.unique(np.round(V,4),axis=0,return_inverse=True); f2=i.ravel()[F]; e=np.vstack((f2[:,:2],f2[:,1:])); l=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(len(q),)*2),directed=False)[1]; k=l==np.bincount(l).argmax(); n=np.cumsum(k)-1; f2=n[f2[k[f2[:,0]]]]; q=q[k]
        print('bec brut',q.min(0),q.max(0)); o=maille('b',q,f2); d=o.modifiers.new('d','DECIMATE'); d.ratio=tri/len(f2); bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier='d'); m=o.data; v=np.empty(len(m.vertices)*3,np.float32); m.vertices.foreach_get('co',v); w=np.empty(len(m.loops),np.int32); m.loops.foreach_get('vertex_index',w); np.savez(f,v=v.reshape(-1,3),f=w.reshape(-1,3)); bpy.data.objects.remove(o,do_unlink=True)
    z=np.load(f); v=z['v'].astype(float); c=(v.min(0)+v.max(0))/2; L=np.ptp(v[:,0]); t=u(vers); h=np.array(haut,float); h=u(h-t*(h@t)); d=np.cross(t,h)
    # numérisation : les pointes vers -X (repère du fichier), la grande mâchoire vers +haut de la vue de dessus (-Z du fichier)
    a=(v-c)/L*taille; w=np.outer(-a[:,0],t)+np.outer(-a[:,2],h)+np.outer(a[:,1],np.cross(h,t))*1.; return maille('bec',w+np.array(lieu),z['f'],None,[matiere])
