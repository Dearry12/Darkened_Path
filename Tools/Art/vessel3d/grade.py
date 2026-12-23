import glob,os
from multiprocessing import Pool
from PIL import Image,ImageFilter,ImageEnhance,ImageChops
lut=[min(255,round(255*(1.12*(v/255)**1.55))) for v in range(256)]
def go(f):
    m=Image.open(f).convert('RGBA'); a=m.getchannel('A'); rgb=m.convert('RGB').point(lut*3)
    rgb=ImageEnhance.Color(rgb).enhance(1.45).filter(ImageFilter.UnsharpMask(1.2,70,2))
    c=Image.merge('RGBA',(*rgb.split(),a))
    k=7 if 'unarmed' in f else 3; ol=a.filter(ImageFilter.MaxFilter(k)); ol=ImageChops.lighter(ol.filter(ImageFilter.GaussianBlur(.6)),a)
    o=Image.new('RGBA',m.size,(10,9,18,0)); o.putalpha(ol); o.alpha_composite(c)
    g=f.replace('/out/','/grd/'); os.makedirs(os.path.dirname(g),exist_ok=True); o.save(g)
if __name__=='__main__':
    import sys; fs=glob.glob(sys.argv[1] if len(sys.argv)>1 else 'work/out/*/*/*.png')
    with Pool(4) as p: p.map(go,fs,8)
    print(len(fs))
