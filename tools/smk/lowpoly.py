from smklib import *
from shapely.geometry import Polygon,LineString,Point
class B:
    def __init__(s):s.V=[];s.F=[]
    def v(s,p):s.V.append(tuple(float(a) for a in p));return len(s.V)-1
    def ring(s,pts):return [s.v(p) for p in pts]
    def loft(s,rings,closed=True,cap0=False,cap1=False):
        R=[r if isinstance(r[0],int) else s.ring(r) for r in rings]
        for a,b in zip(R,R[1:]):
            n=len(a)
            for i in range(n if closed else n-1):
                j=(i+1)%n;s.F.append([a[i],a[j],b[j],b[i]])
        if cap0:s.F.append(R[0][::-1])
        if cap1:s.F.append(list(R[-1]))
        return R
    def box(s,lo,hi,skip=()):
        x0,y0,z0=lo;x1,y1,z1=hi
        i=s.ring([(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0),(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)])
        for k,f in dict(bottom=[3,2,1,0],top=[4,5,6,7],back=[0,1,5,4],front=[2,3,7,6],left=[3,0,4,7],right=[1,2,6,5]).items():
            if k not in skip:s.F.append([i[a] for a in f])
    def tube(s,pts,n,axis='y',cap0=False,cap1=True,ph=0):  # pts: (x,y,z centre, r) along +y
        rs=[]
        for x,y,z,r in pts:rs.append([(x+r*math.cos(ph+2*math.pi*k/n),y,z+r*math.sin(ph+2*math.pi*k/n)) for k in range(n)][::-1])
        s.loft(rs,True,cap0,cap1)
    def obj(s,name,sm=38):
        m=bpy.data.meshes.new(name);m.from_pydata(s.V,[],s.F);o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o)
        b=bmesh.new();b.from_mesh(m);bmesh.ops.remove_doubles(b,verts=b.verts,dist=1e-5);b.to_mesh(m);b.free()
        smooth(o,sm);return o
def smooth(o,deg):
    b=bmesh.new();b.from_mesh(o.data)
    for f in b.faces:f.smooth=True
    for e in b.edges:e.smooth=not(len(e.link_faces)!=2 or e.calc_face_angle(3)>math.radians(deg))
    b.to_mesh(o.data);b.free()
def raycontour(poly,c,angs,z):
    P=Polygon(poly).buffer(0);out=[]
    for a in angs:
        q=LineString([c,(c[0]+9*math.cos(a),c[1]+9*math.sin(a))]).intersection(P.exterior)
        pts=[q] if q.geom_type=='Point' else list(getattr(q,'geoms',[Point(q.coords[-1])]))
        p=max(pts,key=lambda p:Point(c).distance(Point(p.coords[0])));out.append((p.coords[0][0],p.coords[0][1],z))
    return out
def sym(h):  # half contour from rear (x=0) round the right side to the front
    r=[(x,y) for x,y in h];return r+[(-x,y) for x,y in h[::-1] if x>1e-6]
def drum(b,cx,cy,cz,R,hw,flat,a0,a1,n):  # mantlet drum, axis x, rounded ends
    e=hw-flat;secs=[(-hw,R*.55),(-hw+e*.25,R*.8),(-flat,R),(flat,R),(hw-e*.25,R*.8),(hw,R*.55)]
    rs=[[(cx+x,cy+r*math.cos(a),cz+r*math.sin(a)) for a in np.linspace(a0,a1,n)] for x,r in secs]
    R_=b.loft(rs,False);b.F.append(R_[0][::-1]);b.F.append(R_[-1])
def wheel_faces(b,cx,cy,cz,prof,n,ph=0,cap=True,star=None):
    rs=[]
    for i,(x,r) in enumerate(prof):
        rs.append([(cx+x,cy+(star[k%2] if star and star_on(i,prof) else r)*math.cos(ph+2*math.pi*k/n),cz+(star[k%2] if star and star_on(i,prof) else r)*math.sin(ph+2*math.pi*k/n)) for k in range(n)])
    b.loft(rs,True,False,cap)
def star_on(i,p):return p[i][1]<0
WHEELS=[(-3.146+.87*k,.360) for k in range(8)]
ROLL=[(2.677,1.118),(.861,1.096),(-.954,1.074),(-2.769,1.052)]
SPR=(-3.871,.858);IDL=(3.944,.983)
def build():
    G={}
    # ---------------- hull
    b=B()
    prof=[(-3.87,.51),(3.64,.51),(3.88,.585),(4.363,1.098),(4.341,1.131),(3.374,1.374),(3.194,1.683),(.30,1.675),(.02,1.968),(-3.80,1.966),(-3.93,1.925),(-4.03,1.835),(-4.295,1.31),(-4.10,1.21),(-4.222,.90),(-4.19,.70),(-4.06,.56)]
    L=b.ring([(-1.015,y,z) for y,z in prof]);R=b.ring([(1.015,y,z) for y,z in prof])
    n=len(prof)
    for i in range(n):
        j=(i+1)%n;b.F.append([L[j],R[j],R[i],L[i]])
    b.F.append(R);b.F.append(L[::-1])
    hull=b
    # pedestal cone
    N=26;c=B();rs=[]
    for z,r in((1.64,1.0725),(2.281,.929)):
        rs.append([(max(-1.0145,min(1.0145,r*math.cos(2*math.pi*k/N))),-.058+r*math.sin(2*math.pi*k/N),z) for k in range(N)])
    c.loft(rs)
    # engine hood
    d=B();q=lambda i,z:[(.395+i,-2.69+i,z),(.915-i*.6,-2.69+i,z),(.915-i*.6,-1.11-i,z),(.395+i,-1.11-i,z)]
    d.loft([q(0,1.955),q(.012,2.05),q(.05,2.088)],True,False,True)
    # headlight, DT ball and gun
    e=B();e.tube([(-.783,3.445,1.484,.06),(-.783,3.50,1.484,.105),(-.783,3.58,1.484,.13),(-.783,3.70,1.484,.13)],10);e.box((-.80,3.44,1.36),(-.766,3.52,1.44),('bottom','top'))
    bx,by,bz=.638,3.245,1.477
    e.tube([(bx,by-.05,bz,.14),(bx,by+.03,bz,.135),(bx,by+.10,bz,.09),(bx,by+.135,bz,.04)],10);e.tube([(bx,by+.10,1.462,.02),(bx,by+.40,1.462,.02),(bx,by+.40,1.458,.012),(bx,3.824,1.458,.012)],5)
    # deck hatches (drivers' / loader's round lids) stand proud a little - baked only
    # fenders: thin sheets, two faces (top and underside) + outer lip
    f=B();fp=[(-4.322,1.186),(-4.17,1.334),(-4.003,1.402),(-3.878,1.420),(0,1.468),(3.936,1.515),(4.206,1.468),(4.36,1.386),(4.496,1.25)]
    for s in(1,-1):
        for up in(1,0):
            ins=[(s*1.014,y,z-(0 if up else .012)) for y,z in fp];out=[(s*1.653,y,z-(0 if up else .012)) for y,z in fp]
            r=[ins,out];
            if (s>0)==bool(up):r=r[::-1]
            f.loft(r,False)
        lip=[[(s*1.653,y,z-.012) for y,z in fp],[(s*1.653,y,z+.030) for y,z in fp]]
        f.loft(lip if s>0 else lip[::-1],False)
        # brackets: a sloping strut (thin upright bar) on the sheet
        for y in(-3.92,-2.99,-1.89,-.53,.63,1.71,3.03):
            zf=float(np.interp(y,[p[0] for p in fp],[p[1] for p in fp]));w=.022
            top=[(s*1.012,y-w,zf+.165),(s*1.60,y-w,zf+.03),(s*1.60,y+w,zf+.03),(s*1.012,y+w,zf+.165)]
            bot=[(s*1.012,y-w,zf-.0),(s*1.60,y-w,zf),(s*1.60,y+w,zf),(s*1.012,y+w,zf)]
            f.loft([bot,top] if s>0 else [bot[::-1],top[::-1]],True,False,True)
    # tow hooks: small boxes
    for x in(-.638,.638):
        f.box((x-.06,4.16,.72),(x+.06,4.36,.81));f.box((x-.05,-4.36,.72),(x+.05,-4.24,.89),('front',))
    G['hull']=[hull.obj('h0'),c.obj('h1'),d.obj('h2',50),e.obj('h3',50),f.obj('h4',45)]
    # ---------------- main turret
    lo=sym([(0,-1.621),(.255,-1.618),(.44,-1.567),(.64,-1.41),(.755,-1.161),(.867,-.148),(.853,.119),(.674,.697),(.582,.782),(.40,.815)])
    hi=sym([(0,-1.451),(.192,-1.44),(.355,-1.382),(.512,-1.255),(.593,-1.128),(.763,-.139),(.755,.082),(.589,.64),(.497,.706),(.34,.712)])
    colr=sym([(0,-.958),(.281,-.913),(.513,-.797),(.69,-.636),(.827,-.413),(.904,.007),(.845,.45),(.735,.69),(.60,.80),(.40,.838)])
    cc=(0,-.058);A=lambda P:np.array(P)
    ang=[math.atan2(y-cc[1],x-cc[0]) for x,y in lo]
    colr=[(x*.975,cc[1]+(y-cc[1])*.978) for x,y in colr]
    # same number of matching points: straight lofts between them
    ring=lambda P,z:[(x,y,z) for x,y in P]
    l=A(lo);h=A(hi);g=(h-l)/.45
    r250=l-g*.05;r304=l+g*.485
    circ=[(.925*math.cos(a),-.058+.925*math.sin(a)) for a in [math.atan2(y+.058,x) for x,y in colr]]
    roof1=sym([(0,-1.30),(.14,-1.28),(.262,-1.20),(.365,-1.07),(.43,-.94),(.50,-.17),(.50,.18),(.44,.44),(.36,.52),(.24,.56)])
    t=B();t.loft([ring(circ,2.279),ring(colr,2.50)]);
    t.loft([ring(colr,2.50),ring(r250,2.503)]);t.loft([ring(r250,2.503),ring(r304,3.035),ring(roof1,3.092)],True,False,True)
    dr=B();drum(dr,-.045,.765,2.70,.308,.49,.30,-1.75,1.75,9)
    k=B();k.tube([],3) if 0 else None
    def cylz(b,x,y,z0,z1,r,n):b.loft([[(x+r*math.cos(2*math.pi*i/n),y+r*math.sin(2*math.pi*i/n),z) for i in range(n)] for z in(z0,z1)],True,False,True)
    cylz(k,0,-.883,3.09,3.172,.30,14);k.box((-.13,-1.225,3.17),(.13,-1.185,3.21),('bottom',));cylz(k,0,.10,3.09,3.128,.14,10)
    for x in(-.432,.432):
        k.loft([[(x+r*math.cos(2*math.pi*i/7),.307+r*math.sin(2*math.pi*i/7),z) for i in range(7)] for z,r in((3.05,.085),(3.24,.065),(3.31,.045),(3.33,.012))],True,False,True)
    # rear machine gun: ball + a DT (the DShK was replaced by a DT for Finland)
    y0=-1.52
    def tubeback(pts,n):k.loft([[(x+r*math.cos(2*math.pi*i/n),y,z+r*math.sin(2*math.pi*i/n)) for i in range(n)] for x,y,z,r in pts],True,False,True)
    tubeback([(0,y0,2.772,.145),(0,-1.612,2.772,.135),(0,-1.66,2.772,.08)],10);tubeback([(0,-1.63,2.76,.02),(0,-1.92,2.76,.02),(0,-1.92,2.757,.012),(0,-2.24,2.757,.012)],5)
    G['turret']=[t.obj('t0'),dr.obj('t1',60),k.obj('t2',50)]
    # ---------------- main gun (pivot: drum centre)
    m=B()
    def shield(b,cx,cy,cz,R,w,a0,a1,n):
        arc=np.linspace(a0,a1,n);r=lambda x,RR:[(x,cy+RR*math.cos(a),cz+RR*math.sin(a)) for a in arc]
        R_=b.loft([r(cx-w,R-.05),r(cx-w,R),r(cx+w,R),r(cx+w,R-.05)],False)
        b.F.append([R_[1][0],R_[0][0],R_[3][0],R_[2][0]]);b.F.append([R_[0][-1],R_[1][-1],R_[2][-1],R_[3][-1]])
    shield(m,-.04,.765,2.70,.335,.262,-.72,.78,6)
    # cradle: blunt box round the barrel, narrower at the front
    cr=lambda y,x,z0,z1:[(-x,y,z0),(-x*.45,y,z0-.0),(x*.45,y,z0),(x,y,z0),(x,y,(z0+z1)/2),(x*.45,y,z1),(-x*.45,y,z1),(-x,y,(z0+z1)/2)][::-1]
    m.loft([cr(1.02,.145,2.605,2.94),cr(1.27,.143,2.608,2.938),cr(1.42,.10,2.63,2.80)],True,False,True)
    m.tube([(0,1.38,2.715,.062),(0,2.42,2.715,.053),(0,2.425,2.715,.059),(0,2.494,2.715,.059)],10)
    G['gun']=[m.obj('g0',45)]
    # ---------------- front turret
    lo=[(-.094,1.055),(.132,1.095),(.372,1.224),(.532,1.396),(.635,1.614),(.668,1.831),(.646,2.023),(.571,2.217),(.341,2.618)]
    mir=lambda P,c:[(2*c-x,y) for x,y in P[::-1]]
    c0=-.113
    full=lo+mir(lo[1:],c0)
    hi=[(-.12,1.184),(.065,1.209),(.246,1.293),(.42,1.463),(.508,1.64),(.538,1.84),(.52,1.99),(.45,2.165),(.316,2.493)];fh=hi+mir(hi[1:],c0)
    t=B();rf=[((x-c0)*.80+c0,(y-1.84)*.80+1.84-(0 if y<2.4 else .03)) for x,y in fh]
    t.loft([ring(full,1.672),ring(fh,2.20),ring(rf,2.25)],True,False,True)
    dr=B();drum(dr,-.087,2.588,1.96,.205,.406,.21,-1.35,1.75,8)
    k=B();cylz(k,-.12,1.645,2.24,2.30,.25,12)
    for x in(-.39,.16):k.loft([[(x+r*math.cos(2*math.pi*i/6),2.18+r*math.sin(2*math.pi*i/6),z) for i in range(6)] for z,r in((2.22,.06),(2.34,.045),(2.375,.012))],True,False,True)
    G['turret2']=[t.obj('s0'),dr.obj('s1',60),k.obj('s2',50)]
    m=B();shield(m,-.087,2.588,1.96,.232,.205,-.72,.78,5)
    X=-.116;m.tube([(X,2.80,1.96,.085),(X,2.90,1.96,.076),(X,3.05,1.96,.074),(X,3.06,1.96,.056),(X,3.36,1.96,.053),(X,3.365,1.96,.042),(X,3.93,1.96,.039),(X,3.932,1.96,.044),(X,3.985,1.96,.044)],9)
    G['gun2']=[m.obj('r0',45)]
    # ---------------- wheel prototypes (right side)
    y,z=WHEELS[7-0];w=B()
    wheel_faces(w,0,y,z,[(1.392,.29),(1.514,.29),(1.500,.262),(1.470,.22),(1.480,.12),(1.535,.105)],16)
    G['w_road_out']=[w.obj('w0',50)]
    w=B();wheel_faces(w,0,y,z,[(1.19,.29),(1.318,.29)],14);b_=w.obj('w1',50);G['w_road_in']=[b_]
    y,z=ROLL[0];w=B();wheel_faces(w,0,y,z,[(1.218,.183),(1.502,.183),(1.47,.10)],12);G['w_roller']=[w.obj('w2',50)]
    y,z=IDL;w=B();wheel_faces(w,0,y,z,[(1.198,.334),(1.512,.334),(1.50,.30),(1.46,.28),(1.47,.12),(1.53,.075)],18);G['w_idler']=[w.obj('w3',50)]
    y,z=SPR;w=B();n=32
    def tooth(x,ri,ro):return [(x,y+(ro if k%2==0 else ri)*math.cos(2*math.pi*k/n),z+(ro if k%2==0 else ri)*math.sin(2*math.pi*k/n)) for k in range(n)]
    w.loft([tooth(1.20,.325,.425),tooth(1.16,.325,.425)][::-1],True,False,True)
    w.loft([tooth(1.518,.325,.425),tooth(1.556,.325,.425)],True)
    # face of the outer disc: ring to the cover plate
    ii=[(1.556,y+.26*math.cos(2*math.pi*k/n),z+.26*math.sin(2*math.pi*k/n)) for k in range(n)]
    hub=[(1.60,y+.20*math.cos(2*math.pi*k/n),z+.20*math.sin(2*math.pi*k/n)) for k in range(0,n,2)]
    a=w.ring(tooth(1.556,.325,.425));w.F.append(a) if 0 else None
    w.loft([a,ii]);h2=w.ring(hub);i2=w.ring(ii)
    for k in range(16):
        a0,a1,a2=i2[2*k],i2[2*k+1],i2[(2*k+2)%32];w.F.append([a0,a1,h2[k]]);w.F.append([a1,a2,h2[(k+1)%16],h2[k]])
    w.F.append(h2);wheel_faces(w,0,y,z,[(1.20,.24),(1.518,.24)],10,0,False)
    G['w_sprocket']=[w.obj('w4',35)]
    # suspension arm
    y,z=WHEELS[7];w=B();py,pz=y+.505-.0,.621
    d=np.array([y-py,z-pz]);d/=np.linalg.norm(d);nn=np.array([-d[1],d[0]])
    q=lambda x:[(x,py+nn[0]*.10-d[0]*.1,pz+nn[1]*.10-d[1]*.1),(x,py-nn[0]*.10-d[0]*.1,pz-nn[1]*.10-d[1]*.1),(x,y-nn[0]*.07,z-nn[1]*.07),(x,y+nn[0]*.07,z+nn[1]*.07)]
    w.loft([q(1.013),q(1.17)],True,False,True);G['w_arm']=[w.obj('w5',35)]
    for k_,os_ in G.items():
        for o in os_:
            b=bmesh.new();b.from_mesh(o.data);
            if k_ not in('hull','gun','gun2') or o.name.startswith(('h0','h1')):pass
            b.free()
    return G
def join(os_,name):
    active(os_[0]);[o.select_set(True) for o in os_];bpy.ops.object.join();o=os_[0];o.name=name;o.data.name=name;return o
if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    G=build();tot=0
    # normals check: signed volume-ish: report faces whose normal points to the group's inside
    for k,os_ in G.items():
        n=sum(ntris(o) for o in os_);print(k,n)
    g=mat('g',(.3,.38,.22));nt=g.node_tree
    geo=nt.nodes.new('ShaderNodeNewGeometry');mx=nt.nodes.new('ShaderNodeMixRGB');mx.inputs[1].default_value=(.3,.38,.22,1);mx.inputs[2].default_value=(1,0,0,1);nt.links.new(geo.outputs['Backfacing'],mx.inputs[0]);nt.links.new(mx.outputs[0],nt.nodes['Principled BSDF'].inputs['Base Color'])
    for os_ in G.values():
        for o in os_:o.data.materials.append(g)
    scene((1400,800),12)
    shot('l_a.png',(7,11,5),(0,.3,1.6));shot('l_b.png',(-7,-11,6),(0,0,1.6));shot('l_c.png',(9,1,2),(0,0,1.4));shot('l_d.png',(0,18,1.6),(0,0,1.6),7)
