# Packs trimmed frames into one sheet + JSON per weapon for the game (Art/vessel_*.png/json).
import json,glob,os,sys
from PIL import Image
IMPACT={'greatsword':13,'staff':12,'scythe':15,'daggers':5}   # frame of the attack clip where the blow lands
man={'weapons':{}}
for w in ['greatsword','staff','scythe','daggers']:
    man['weapons'][w]=json.load(open(f'work/out/{w}/meta.json')); man['weapons'][w]['attack']['impactFrame']=IMPACT[w]
man['weapons']['greatsword']['ultimate']['impactFrame']=14
m=[json.load(open(f'work/out/unarmed/m{i}.json'))['idle'] for i in (0,1)]
L=[None]*36; L[0::2]=m[0]['lantern']; L[1::2]=m[1]['lantern']
man['weapons']['unarmed']={'idle':dict(m[0],lantern=L,weaponTip=L)}
OUT='work/game'; os.makedirs(OUT,exist_ok=True)
def clips(w):
    M=man['weapons'][w]; C={}
    def add(n,src,idx,fps,loop,impact=None):
        C[n]=dict(src=src,idx=list(idx),fps=fps,loop=loop,impact=impact)
    add('idle','idle',range(36 if w=='unarmed' else 18),12 if w=='unarmed' else 6,True)
    if w=='unarmed': return C
    add('run','run',range(10),M['run']['fps'],True)
    a=M['attack']; n=a['frames']; add('attack','attack',range(n),a['fps'],False,a['impactFrame'])
    if 'ultimate' in M:
        u=M['ultimate']
        if u['source']=='spin_attack': add('ultimate','ultimate',range(7,14),20,True)   # exactly one full turn
        else: add('ultimate','ultimate',range(u['frames']),u['fps'],False,u['impactFrame'])
    add('hit','hit',range(1,11),15,False); add('death','death',range(25),10,False)
    return C
for w in ['greatsword','staff','scythe','daggers','unarmed']:
    C=clips(w); items=[]; out={}
    for n,c in C.items():
        e=man['weapons'][w][c['src']]; out[n]=dict(fps=c['fps'],loop=c['loop'],impact=c['impact'],frames=[None]*len(c['idx']))
        for j,i in enumerate(c['idx']):
            m=Image.open(f"work/grd/{w}/{c['src']}/{i:02d}.png"); S=m.width; b=m.getchannel('A').point(lambda v:255*(v>3)).getbbox()
            items.append((b[3]-b[1],n,j,m.crop(b),b,S,e['lantern'][i],e['weaponTip'][i]))
    items.sort(key=lambda t:-t[0]); W=2048; x=y=2; row=0; P=[]
    for h,n,j,im,b,S,L,T in items:
        if x+im.width+2>W: x=2; y+=row+2; row=0
        P.append((x,y,n,j,im,b,S,L,T)); x+=im.width+2; row=max(row,h)
    H=y+row+2; sh=Image.new('RGBA',(W,H))
    fx,fy=S*.5,S*(1-.1714)   # feet, px from top-left
    ppm=S/3.1
    for x,y,n,j,im,b,S,L,T in P:
        sh.paste(im,(x,y)); r=lambda v:round(v,1)
        # r: rect in sheet (top-left origin). o: rect's lower-left corner relative to the feet, y up. l/t: lantern and weapon tip relative to the feet.
        out[n]['frames'][j]=dict(r=[x,y,im.width,im.height],o=[r(b[0]-fx),r(fy-b[3])],l=[r(L[0]*S-fx),r(L[1]*S-.1714*S)],t=[r(T[0]*S-fx),r(T[1]*S-.1714*S)])
    sh.save(f'{OUT}/vessel_{w}.png'); json.dump(dict(width=W,height=H,bodyHeight=round(1.4*ppm,1),clips=out),open(f'{OUT}/vessel_{w}.json','w'),separators=(',',':'))
    print(w,W,H,round(W*H*4/1e6),'MB ram',os.path.getsize(f'{OUT}/vessel_{w}.png')//1000,'KB',len(P))
