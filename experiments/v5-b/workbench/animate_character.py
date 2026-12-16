"""Render authorized transparent character art into a timed 2D reenactment. No inference service."""
from pathlib import Path
import argparse, json, math, subprocess
from PIL import Image, ImageDraw

WIDTH, HEIGHT = 480, 270

def point(a,b,u):return (round(a[0]+(b[0]-a[0])*u),round(a[1]+(b[1]-a[1])*u))

def render(template, character, out):
    fps=template['fps']
    if not isinstance(fps,int) or fps<=0:raise ValueError('fps invalid')
    expected=0
    for s in template['shots']:
        if s['inFrame']!=expected or s['outFrame']<=expected:raise ValueError('non-contiguous or empty shot')
        expected=s['outFrame']
    art=Image.open(character).convert('RGBA')
    with subprocess.Popen(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-video_size',f'{WIDTH}x{HEIGHT}','-framerate',str(fps),'-i','pipe:0','-an','-c:v','libx264','-pix_fmt','yuv420p','-movflags','+faststart',out],stdin=subprocess.PIPE) as p:
        for s in template['shots']:
            n=s['outFrame']-s['inFrame']
            cap=art.copy()
            cap.thumbnail((s['subjectHeight'],s['subjectHeight']),Image.Resampling.LANCZOS)
            for i in range(n):
                u=i/max(1,n-1)
                px,py=point(s['from'],s['to'],u)
                py+=round(s.get('bounce',0)*math.sin(u*8*math.pi))
                scene=Image.new('RGB',(WIDTH,HEIGHT),s['background'])
                d=ImageDraw.Draw(scene)
                d.rectangle((0,HEIGHT-38,WIDTH,HEIGHT),fill=s['ground'])
                d.line((0,HEIGHT-38,WIDTH,HEIGHT-38),fill=s['accent'],width=3)
                d.rectangle((19,19,65,25),fill=s['accent'])
                d.line((px-28,py+2,px+28,py+2),fill='#494452',width=2)
                scene.paste(cap,(px-cap.width//2,py-cap.height),cap)
                p.stdin.write(scene.tobytes())
        p.stdin.close()
        if p.wait()!=0: raise RuntimeError('ffmpeg output failed')

def make_fixture_assets(folder):
    for tag, palette in {'fox':('#d4683e','#782f63','#fff0c6'),'robot':('#2e9996','#164d66','#c7fcff')}.items():
        layer=Image.new('RGBA',(240,240));d=ImageDraw.Draw(layer)
        c,dark,light=palette
        if tag=='fox':
            d.polygon([(42,76),(48,12),(100,66),(149,66),(195,12),(201,85)],fill=c)
            d.ellipse((45,53,197,176),fill=c)
            d.ellipse((66,115,174,166),fill=light)
            d.ellipse((83,101,99,118),fill=dark); d.ellipse((149,101,165,118),fill=dark)
            d.ellipse((103,141,137,159),fill=dark)
        else:
            d.rounded_rectangle((38,52,202,172),radius=27,fill=c)
            d.line((121,52,121,16),fill=dark,width=9);d.ellipse((107,4,135,32),fill=light)
            d.rounded_rectangle((57,80,182,124),10,fill=dark)
            d.ellipse((76,96,101,111),fill=light); d.ellipse((135,96,160,111),fill=light)
            d.rectangle((95,140,148,149),fill=light)
        d.rounded_rectangle((76,170,165,230),22,fill=dark)
        layer.save(folder/f'{tag}-authorized-fixture.png')

if __name__=='__main__':
    a=argparse.ArgumentParser()
    a.add_argument('--template')
    a.add_argument('--character')
    a.add_argument('--out')
    a.add_argument('--create-synthetic-assets',action='store_true')
    b=a.parse_args()
    if b.create_synthetic_assets:make_fixture_assets(Path('.'))
    else:render(json.loads(Path(b.template).read_text()),b.character,b.out)

