"""Test automatico (PyBoy): esplora il mondo attraversando le aperture e verifica
che ogni apertura corrisponda a un lato aperto della stanza nel labirinto del
mondo (letto dalla RAM della cartuccia), che le aperture combacino fra
schermate vicine e che ogni schermata sia connessa. Il giocatore ha tutti gli
oggetti dei terreni (li attraversa tutti).

uso: python3 tools/explore.py [seed] [attraversamenti]   (dopo `make`)
"""
import io
import os, random, sys
from collections import deque
from pyboy import PyBoy
ROOT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
sym={}
for line in open(os.path.join(ROOT,'megamaze.sym')):
    if line.startswith(';') or not line.strip(): continue
    a,n=line.split(); sym[n]=int(a.split(':')[1],16)
pb=PyBoy(os.path.join(ROOT,'megamaze.gb'),window='null',sound_emulated=False, ram_file=io.BytesIO(bytes(8192)))
M=pb.memory
pb.tick(300,False)
pb.button('start')
while M[0xFF44]!=0 or not M[0xFF40]&0x80: pb.tick(1,False)   # scelta della razza
pb.tick(20,False); pb.button('a')
for _ in range(2):      # schermata "BUILDING WORLD", poi la prima stanza
    pb.tick(5,False)
    while M[0xFF40]&0x80: pb.tick(1,False)
    while not M[0xFF40]&0x80: pb.tick(1,False)
pb.tick(30,False)
def rd(n,k=0): return M[sym[n]+k]
M[sym['hKeys']]=9                                 # tutti gli oggetti dei terreni
M[sym['wHasT']:sym['wHasT']+9]=[1]*9
N,E,S,W=1,2,4,8
CASTLES=[(rd('wCastleG',2*i),rd('wCastleG',2*i+1)) for i in range(10)]
def castle_at(gx,gy):
    for k,(cx,cy) in enumerate(CASTLES):
        if abs(gx-cx)<=2 and abs(gy-cy)<=2: return k
def tc(t): return M[sym['TileClassTable']+t]  # 0 pavimento, 2 muro, 4 pieno, 5..13 terreni
def buf(x,y): return M[sym['wBGBuf']+y*32+x]
def wall(x,y): return not (tc(buf(x,y)) in (0,1) or 7<=tc(buf(x,y))<=13)   # acqua e lava contano come muro
def walk(x,y): return tc(buf(x,y)) in (0,1) or 5<=tc(buf(x,y))<=13
errors=[]
edges={}
def pbit(base,x,y):
    M[0]=0x0A; i=y*100+x; v=(M[base+i//8]>>(i%8))&1; M[0]=0
    return v
def cellbits(gx,gy):
    b=0
    if pbit(0xAC00,gx,gy): b|=E
    if pbit(0xB100,gx,gy): b|=S
    if gx>0 and pbit(0xAC00,gx-1,gy): b|=W
    if gy>0 and pbit(0xB100,gx,gy-1): b|=N
    return b
def check_screen():
    gx,gy=rd('hGX'),rd('hGY')
    l1=cellbits(gx,gy)
    # gaps per side
    here=castle_at(gx,gy)
    cs={d:castle_at(gx+dx,gy+dy)!=here for d,dx,dy in (('N',0,-1),('S',0,1),('W',-1,0),('E',1,0))}
    gw=lambda d,x,y: (walk(x,y) if cs[d] else not wall(x,y))   # verso un castello: anche acqua/lava
    gaps={'N':[x for x in range(19) if gw('N',x,0)],'S':[x for x in range(19) if gw('S',x,16)],
          'W':[y for y in range(17) if gw('W',0,y)],'E':[y for y in range(17) if gw('E',18,y)]}
    for d,b in zip('NESW',(N,E,S,W)):
        exp=1 if l1&b else 0
        if (len(gaps[d])>0)!=bool(exp): errors.append(('gapcount',gx,gy,d,gaps[d],l1))
    # record edge opening positions keyed by west/north cell
    if gaps['E']: edges.setdefault(('E',gx,gy),set()).add(gaps['E'][0])
    if gaps['W']: edges.setdefault(('E',gx-1,gy),set()).add(gaps['W'][0])
    if gaps['S']: edges.setdefault(('S',gx,gy),set()).add(gaps['S'][0])
    if gaps['N']: edges.setdefault(('S',gx,gy-1),set()).add(gaps['N'][0])
    # connectivity
    fl={(x,y) for x in range(19) for y in range(17) if not wall(x,y)}
    fw={(x,y) for x in range(19) for y in range(17) if walk(x,y)}
    st=next(iter(fl)); seen={st}; q=[st]
    while q:
        x,y=q.pop()
        for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
            p=(x+dx,y+dy)
            if p in fw and p not in seen: seen.add(p); q.append(p)
    if not fl<=seen: errors.append(('disconnected',gx,gy))
    return gaps
def pos(): return rd('hPX')//8, rd('hPY')//8
def scr(): return (rd('hGX'),rd('hGY'))
KEY={(1,0):'right',(-1,0):'left',(0,-1):'up',(0,1):'down'}
def step(d):
    M[sym['hHearts']]=3; M[sym['hInvuln']]=200   # i mostri non interferiscono col test
    # si tiene premuto finche' il passo non parte (al massimo 4 frame), come un
    # giocatore vero: un tocco di un solo frame puo' cadere fra due letture
    p0=(rd('hPX'),rd('hPY'),rd('hGX'),rd('hGY'))
    pb.button_press(KEY[d])
    for _ in range(4):
        pb.tick(1,False)
        if rd('hSteps') or (rd('hPX'),rd('hPY'),rd('hGX'),rd('hGY'))!=p0: break
    pb.button_release(KEY[d])
    # di notte, coi mostri che ricalcolano la mappa, qualche frame salta: margine
    for _ in range(40):
        pb.tick(1,False)
        if rd('hSteps')==0: break
def path_to(target):
    start=pos(); prev={start:None}; q=deque([start])
    while q:
        c=q.popleft()
        if c==target: break
        for d in KEY:
            p=(c[0]+d[0],c[1]+d[1])
            if 0<=p[0]<19 and 0<=p[1]<17 and walk(*p) and p not in prev:
                prev[p]=(c,d); q.append(p)
    out=[]; c=target
    while prev[c]: c,d=prev[c]; out.append(d)
    return out[::-1]
random.seed(int(sys.argv[1]) if len(sys.argv)>1 else 1)
visited=set(); crossings=0; maxwait=[0]
gaps=check_screen()
for it in range(int(sys.argv[2]) if len(sys.argv)>2 else 120):
    opts=[]
    for x in gaps['N']: opts.append(((x,0),(0,-1)))
    for x in gaps['S']: opts.append(((x,16),(0,1)))
    for y in gaps['W']: opts.append(((0,y),(-1,0)))
    for y in gaps['E']: opts.append(((18,y),(1,0)))
    opts=[o for o in opts if walk(*o[0])]   # niente cancelli chiusi
    g=scr()
    fresh=[o for o in opts if (g[0]+o[1][0],g[1]+o[1][1]) not in visited]
    tgt,d=random.choice(fresh if fresh and random.random()<0.9 else opts)
    for s in path_to(tgt): step(s)
    if pos()!=tgt: errors.append(('notreached',scr(),tgt,pos())); break
    before=scr(); step(d)
    n=0
    while not (M[0xFF40]&0x80): pb.tick(1,False); n+=1
    pb.tick(2,False); maxwait[0]=max(maxwait[0],n)
    after=scr()
    if after==before: errors.append(('nocross',before,d)); break
    crossings+=1; visited.add(after)
    p=pos()
    if not walk(*p): errors.append(('inwall',after,p))
    gaps=check_screen()
bad=[k for k,v in edges.items() if len(v)>1]
print('crossings',crossings,'screens',len(visited),'edges',len(edges),'mismatch',bad[:5])
print('maxwait frames',maxwait); print('errors',errors[:10])
sys.exit(1 if errors or bad else 0)
