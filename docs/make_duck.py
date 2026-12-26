"""오리 그림 만들기: docs/duck-source.png (사용자가 고른 서 있는 오리) 하나로 움직이는 데 필요한 조각을 만든다.

    python docs/make_duck.py      (Pillow 와 numpy 가 필요해요: pip install pillow numpy)

- DuckHead · DuckBody · DuckLegLeft · DuckLegRight   머리, 몸(팔 포함), 다리
- DuckBodyFull                                       배부른 몸 (예산을 넘었을 때)
- DuckEyesSmile · DuckEyesTired                      감은 눈, 꾹 감은 눈과 처진 눈썹

모두 같은 크기라 그대로 겹치면 한 마리가 된다. 움직임은 App/Components/DuckMotion.swift 가 계산한다.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

DOCS=Path(__file__).resolve().parent
ASSETS=DOCS.parent/'App'/'Assets.xcassets'/'Duck'
NAMES=dict(head='DuckHead',body='DuckBody',bodyFull='DuckBodyFull',legL='DuckLegLeft',legR='DuckLegRight',smile='DuckEyesSmile',tired='DuckEyesTired')
HEIGHT=276      # 화면에 64pt 로 그리므로 3배보다 조금 넉넉하게
im=Image.open(DOCS/'duck-source.png').convert('RGBA'); W,H=im.size
a=np.asarray(im).astype(float); rgb=a[...,:3]; al=a[...,3]/255
yy,xx=np.mgrid[0:H,0:W].astype(float)
def curve(pts):
    x,y=zip(*pts); c=np.polyfit(np.array(x)-280,y,4); return np.polyval(c,xx[0]-280)
jaw=curve([(162,590),(180,593),(200,595.5),(240,598),(280,599),(320,597.5),(360,594),(380,591.5),(395,589.5)])
jaw=np.where((xx[0]<162)|(xx[0]>395),590,jaw)
belly=curve([(130,913),(160,925),(200,937),(240,942.5),(280,944.5),(320,942.5),(360,936),(400,922),(422,912)])
belly=np.where((xx[0]<128)|(xx[0]>424),912,belly)
soft=lambda d: np.clip(d+.5,0,1)
def save(rgb_,al_,name):
    """줄여서 앱 그림으로 저장한다. 투명한 곳의 색이 가장자리에 번지지 않게 투명도를 곱한 채로 줄인다."""
    size=(round(W*HEIGHT/H),HEIGHT); shrink=lambda c: np.asarray(Image.fromarray(c.astype('float32')).resize(size,Image.LANCZOS))
    k=al_.clip(0,1); alpha=shrink(k*255).clip(0,255); color=np.dstack([shrink(rgb_[...,i].clip(0,255)*k) for i in range(3)])
    color=np.where(alpha[...,None]>.5,color/np.maximum(alpha[...,None]/255,1e-3),0).clip(0,255)
    folder=ASSETS/f'{NAMES[name]}.imageset'; folder.mkdir(parents=True,exist_ok=True)
    Image.fromarray(np.dstack([color,alpha]).round().astype('uint8'),'RGBA').save(folder/f'{NAMES[name]}.png',optimize=True)
    images=[{'idiom':'universal','scale':'1x'},{'idiom':'universal','scale':'2x'},{'filename':f'{NAMES[name]}.png','idiom':'universal','scale':'3x'}]
    (folder/'Contents.json').write_text(json.dumps({'images':images,'info':{'author':'xcode','version':1}},indent=2),encoding='utf-8',newline='\n')
# 머리: 턱 선 위
save(rgb,al*soft(jaw[None]-yy),'head')
# 몸: 턱 선 아래 ~ 배 아래 선. 머리가 갸웃할 때 틈이 안 보이게 목을 위로 조금 늘린다
t=rgb.copy(); ta=al*soft(yy-jaw[None])*soft(belly[None]-yy)
for x in range(170,389):
    j=int(jaw[x])+3; up=np.arange(j-34,j)
    t[up,x]=rgb[j,x]; edge=1-((x-280)/112)**2
    ta[up,x]=np.clip((up-(j-34*max(edge,0)**.5))/2,0,1)
save(t,ta,'body')
# 다리: 배 아래 선 밑의 노랑·주황만 (사이의 흰 바탕과 바닥 그림자는 뺀다)
mx,mn=rgb.max(-1),rgb.min(-1); sat=(mx-mn)/np.maximum(mx,1)
leg=(sat>.42)&(mx>150)&(yy>900)&(al>.6)
mask=Image.fromarray((leg*255).astype('uint8')).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.1))
la=np.asarray(mask).astype(float)/255*al*soft(yy-belly[None])
lr=rgb.copy()
for x in range(132,420):           # 배 뒤로 숨는 부분
    if 246<x<308: continue
    b=int(belly[x])+4; up=np.arange(b-46,b); lr[up,x]=rgb[b,x]; la[up,x]=1 if 140<x<412 else 0
save(lr,la*(xx<277),'legL'); save(lr,la*(xx>=277),'legR')
# 배부른 몸: 배를 옆과 아래로 부풀린다
def sample(img,x,y):
    x=np.clip(x,0,W-1.001); y=np.clip(y,0,H-1.001); x0=x.astype(int); y0=y.astype(int); fx=(x-x0)[...,None]; fy=(y-y0)[...,None]
    g=lambda i,j: img[j,i]
    return g(x0,y0)*(1-fx)*(1-fy)+g(x0+1,y0)*fx*(1-fy)+g(x0,y0+1)*(1-fx)*fy+g(x0+1,y0+1)*fx*fy
body=np.dstack([t*ta[...,None],ta*255])
wide=1+.42*np.exp(-((yy-838)/np.where(yy<838,120,150))**2)
sx=280+(xx-280)/wide
sag=70*np.clip(1-((xx-280)/262)**2,0,1)**.62          # 가운데가 더 처져서 둥근 배가 된다
bottom=944+sag; top=720.
sy=np.where(yy<=top,yy,top+(yy-top)*(944-top)/(bottom-top))
f=sample(body,sx,sy); fa=f[...,3]/255; fr=f[...,:3]/np.maximum(fa,1e-3)[...,None]
# 볼록한 배에 밝은 자리와 배꼽
hl=np.exp(-(((xx-262)/105)**2+((yy-830)/100)**2)); fr=fr+(np.array([255,240,178])-fr)*(hl*.55)[...,None]
S=4; n=Image.new('L',(W*S,H*S),0); d=ImageDraw.Draw(n); d.arc([262*S,908*S,298*S,932*S],20,160,fill=255,width=5*S)
nv=np.asarray(n.resize((W,H),Image.LANCZOS)).astype(float)[...,None]/255; fr=fr*(1-nv*.75)+np.array([196,122,20])*nv*.75
save(fr,fa,'bodyFull')
# 눈: 원래 눈·눈썹 자리를 메우고 새로 그린다 (감은 눈, 지친 눈)
EYES=((191,329),(378,329)); R=29
def face(kind):
    p=rgb.copy(); hole=np.zeros((H,W),bool); pa=np.zeros((H,W))
    for ex,ey in EYES:
        dd=np.hypot(xx-ex,yy-ey); hole|=dd<R*1.28; pa=np.maximum(pa,np.clip((R*1.5-dd)/5,0,1))
        if kind=='tired':
            bx=(xx-ex)/40; by=(yy-(ey-72))/19; q=np.hypot(bx,by); hole|=q<1; pa=np.maximum(pa,np.clip((1.25-q)/.15,0,1))
    p[hole]=p[(~hole)&(pa>0)].mean(0)
    for ex,ey in EYES:              # 눈 둘레만 잘라서 둘레 색으로 부드럽게 메운다
        box=np.s_[ey-110:ey+60,ex-62:ex+62]; q=p[box].copy(); h=hole[box]
        for _ in range(900):
            m=(np.roll(q,1,0)+np.roll(q,-1,0)+np.roll(q,1,1)+np.roll(q,-1,1))/4; q[h]=m[h]
        p[box]=q
    ink=Image.new('L',(W*S,H*S),0); d=ImageDraw.Draw(ink)
    def stroke(pts,w):
        pts=[(x*S,y*S) for x,y in pts]; d.line(pts,fill=255,width=int(w*S),joint='curve')
        for x,y in (pts[0],pts[-1]): d.ellipse([x-w*S/2,y-w*S/2,x+w*S/2,y+w*S/2],fill=255)
    for n_,(ex,ey) in enumerate(EYES):
        s=1 if n_==0 else -1
        if kind=='smile':
            stroke([(ex+R*.95*np.cos(q),ey+12-R*.95*np.sin(q)) for q in np.linspace(.35,np.pi-.35,24)],10)
        else:                       # 꾹 감은 눈 + 바깥이 처진 눈썹
            stroke([(ex-s*22,ey-15),(ex+s*17,ey+2),(ex-s*22,ey+17)],9.5)
            stroke([(ex+s*(-28+52*k),ey-58-22*k**.6) for k in np.linspace(0,1,14)],8)
    m=np.asarray(ink.resize((W,H),Image.LANCZOS)).astype(float)[...,None]/255
    save(p*(1-m)+np.array([0x6B,0x3B,0x0A])*m,pa,kind)
face('smile'); face('tired')
