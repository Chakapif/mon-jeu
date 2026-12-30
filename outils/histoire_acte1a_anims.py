import json, struct, sys, glob
for f in sorted(glob.glob('assets/habitants/*.glb')) + ['assets/creatures/squelettes/' + x for x in []]:
    d = open(f, 'rb').read()
    l = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20+l])
    acc = j.get('accessors', [])
    mins = [a.get('min') for a in acc if a.get('type') == 'VEC3' and a.get('min')]
    print(f, [a.get('name') for a in j.get('animations', [])], 'noeuds', len(j.get('nodes', [])))
for f in ['assets/maison/rondins/porte.glb', 'assets/maison/sol.glb', 'assets/lieux/arene_vide/pierre_levee.glb', 'assets/quaternius/marchands/table.glb']:
    d = open(f, 'rb').read(); l = struct.unpack('<I', d[12:16])[0]; j = json.loads(d[20:20+l])
    pos = [a for a in j['accessors'] if a.get('type') == 'VEC3' and a.get('min')]
    print(f, [(m.get('name')) for m in j.get('meshes', [])][:5], pos[0]['min'] if pos else '', pos[0]['max'] if pos else '')
