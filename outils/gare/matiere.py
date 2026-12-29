# Retouches de matière : ce sont les images elles-mêmes qui changent (comme dans le jeu), pas un réglage de rendu.
import bpy,numpy as np
def gaussian_filter(a,s):   # trois moyennes glissantes : presque une cloche
    r=max(1,int(s*.9)); 
    for _ in range(3):
        for x in (0,1):
            p=np.concatenate([np.repeat(np.take(a,[0],x),r+1,x),a,np.repeat(np.take(a,[-1],x),r,x)],x); c=np.cumsum(p,x,dtype=np.float64); n=a.shape[x]
            a=((np.take(c,range(2*r+1,2*r+1+n),x)-np.take(c,range(0,n),x))/(2*r+1)).astype(np.float32)
    return a
def agrandir(g,h,w):
    y=np.linspace(0,g.shape[0]-1.001,h); x=np.linspace(0,g.shape[1]-1.001,w); i=y.astype(int); j=x.astype(int); v=(y-i)[:,None].astype(np.float32); u=(x-j)[None].astype(np.float32)
    return (g[i][:,j]*(1-v)+g[i+1][:,j]*v)*(1-u)+(g[i][:,j+1]*(1-v)+g[i+1][:,j+1]*v)*u
def lire(im):
    a=np.empty(im.size[0]*im.size[1]*4,np.float32); im.pixels.foreach_get(a); return a.reshape(im.size[1],im.size[0],4)
def ecrire(a,nom,couleur=True):
    h,w=a.shape[:2]; im=bpy.data.images.new(nom,w,h,alpha=False); im.colorspace_settings.name='sRGB' if couleur else 'Non-Color'
    b=np.ones((h,w,4),np.float32); b[...,:3]=np.clip(a[...,:3] if a.ndim==3 else a[...,None],0,1); im.pixels.foreach_set(b.ravel()); im.update(); im.pack(); return im
def bruit(h,w,mailles,graine):
    r=np.random.default_rng(graine); s=np.zeros((h,w),np.float32); f=1.
    for m in mailles:
        g=r.random((m+3,m+3)).astype(np.float32); z=agrandir(g,h,w); s+=f*z; f*=.55
    return (s-s.min())/(s.max()-s.min())
def lum(c): return c[...,0]*.3+c[...,1]*.59+c[...,2]*.11
def sature(c): m=c.max(-1); return (m-c.min(-1))/np.maximum(m,1e-3)
def entrees(o):
    r={}
    for m in o.data.materials:
        if not m: continue
        for n in m.node_tree.nodes:
            if n.type=='BSDF_PRINCIPLED': r[m.name]=(m,n)
    return r
def source(e):
    # l'image derrière une entrée, en remontant les nœuds
    vus=[l.from_node for l in e.links]
    while vus:
        n=vus.pop(0)
        if n.type=='TEX_IMAGE': return n
        for i in n.inputs: vus+=[l.from_node for l in i.links]
def neuf(o,couleur,rugueux,metal=0.,relief=None,force=1.):
    # une seule matière, simple, pareille à celle du jeu
    m=bpy.data.materials.new(o.name+'_fini'); m.use_nodes=True; t=m.node_tree; b=t.nodes['Principled BSDF']
    def im(i):
        n=t.nodes.new('ShaderNodeTexImage'); n.image=i; return n.outputs['Color']
    t.links.new(im(couleur),b.inputs['Base Color'])
    for v,e in ((rugueux,'Roughness'),(metal,'Metallic')):
        if isinstance(v,float): b.inputs[e].default_value=v
        else: t.links.new(im(v),b.inputs[e])
    if relief:
        n=t.nodes.new('ShaderNodeNormalMap'); n.inputs['Strength'].default_value=force; t.links.new(im(relief),n.inputs['Color']); t.links.new(n.outputs['Normal'],b.inputs['Normal'])
    o.data.materials.clear(); o.data.materials.append(m)
    o.data.polygons.foreach_set('material_index',np.zeros(len(o.data.polygons),np.int32)); return m
