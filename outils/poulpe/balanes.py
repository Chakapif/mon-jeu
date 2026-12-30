# balanes.py : vrais coquillages (balanes) semés sur la peau
from monstre import *
from points import Glb
def balanes(v,f,ou,combien,taille,rng,ecart=1.):
    """v, f : la peau (m) ; ou(v)->bool : endroits permis"""
    g=Glb(B+'sources/28496680/modele.glb'); j=g.j; best=max(j['meshes'],key=lambda m:j['accessors'][m['primitives'][0]['attributes']['POSITION']]['count']); p=best['primitives'][0]; V=g.acc(p['attributes']['POSITION']).astype(float); U=g.acc(p['attributes']['TEXCOORD_0']); F=g.acc(p['indices']).reshape(-1,3).astype(np.int64)
    im=[]
    for i,x in enumerate(j['images']):
        w=j['bufferViews'][x['bufferView']]; c=B+f'sources/28496680/im{i}.'+x['mimeType'].split('/')[1]; open(c,'wb').write(g.b[w.get('byteOffset',0):w.get('byteOffset',0)+w['byteLength']]); im.append(c)
    mt=j['materials'][p['material']]['pbrMetallicRoughness']['baseColorTexture']['index']; im=im[j['textures'][mt]['source']]
    # l'axe où les balanes dépassent : le plus dissymétrique autour du milieu de la coquille
    q=V-np.median(V,axis=0); ax=np.abs(q[:,1:].max(0)+q[:,1:].min(0)).argmax()+1; sg=np.sign(q[:,ax].max()+q[:,ax].min()); h=q[:,ax]*sg; print('balanes : axe',ax,sg,'haut',h.min().round(2),h.max().round(2)); k=(h[F]>.05).all(1); F=F[k]; a=np.unique(F); n=np.full(len(V),-1); n[a]=np.arange(len(a)); o=[0,3-ax,ax]; W=q[a][:,o]; W[:,2]=h[a]-.10; W[:,:2]-=(W[:,:2].max(0)+W[:,:2].min(0))/2; W/=np.ptp(W[:,0]); F=n[F]
    m=bpy.data.materials.new('balane'); m.use_nodes=True; N=m.node_tree.nodes; K=m.node_tree.links; t=N.new('ShaderNodeTexImage'); t.image=image(im); x=N.new('ShaderNodeMix'); x.data_type='RGBA'; x.blend_type='MULTIPLY'; x.inputs[0].default_value=1; x.inputs[7].default_value=(.75,.80,.80,1); K.new(t.outputs[0],x.inputs[6]); K.new(x.outputs[2],N['Principled BSDF'].inputs['Base Color']); N['Principled BSDF'].inputs['Roughness'].default_value=.7
    mod=maille('balane',W,F,U[a][F],[m]); mod.hide_render=True; nn=np.zeros_like(v); fn=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]); [np.add.at(nn,f[:,i],fn) for i in range(3)]; nn=u(nn)
    c=np.flatnonzero(ou(v)); c=rng.permutation(c); foyers=v[c[:7]]; d=np.min(np.linalg.norm(v[c][:,None]-foyers[None],axis=2),axis=1); c=c[np.argsort(d+rng.random(len(c))*ecart*1.5)]; pris=[]
    for i in c:
        if all(np.linalg.norm(v[i]-v[z])>taille*.62 for z in pris): pris.append(i)
        if len(pris)>=combien: break
    for i in pris:
        o=bpy.data.objects.new('b',mod.data); r=taille*rng.uniform(.45,1.1); o.matrix_world=Matrix.Translation(Vector(v[i]-nn[i]*r*.03))@Vector(nn[i]).to_track_quat('Z','Y').to_matrix().to_4x4()@Matrix.Rotation(rng.random()*6.28,4,'Z')@Matrix.Scale(r,4); bpy.context.scene.collection.objects.link(o)
    print('balanes',len(pris))
