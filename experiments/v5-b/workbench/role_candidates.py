"""Original self-drawn 2D candidate and explicit measured-learning selection. No provider calls."""
import json,hashlib,subprocess
from pathlib import Path
from server import atomic_json,read_json,digest,media_info

def verify(out,credit):
 subprocess.run(['ffmpeg','-v','error','-xerror','-i',str(out),'-f','null','-'],check=True,capture_output=True,timeout=180)
 info=media_info(out);v=next(x for x in info['streams'] if x['codec_type']=='video')
 return {'url':'/outputs/'+out.name,'sha256':digest(out.read_bytes()),'bytes':out.stat().st_size,'durationSeconds':float(info['format']['duration']),'videoFrames':int(v['nb_frames']),'tracks':[x['codec_type'] for x in info['streams']],'credit':credit}

def character(root,state,choice,revision):
 from animate_character import render
 if choice not in ['fox','robot']:raise ValueError('SELF_DRAWN_CHARACTER_REQUIRED')
 template=read_json(root/'character-template.json');art=root/'character-assets'/(choice+'.png');key=digest(art.read_bytes()+(root/'character-template.json').read_bytes());od=state/'outputs';od.mkdir(exist_ok=True);out=od/f'r{revision+2000}-{key[:12]}.mp4'
 render(template,str(art),str(out));proof={'scope':'self-drawn transparent art timed 2D reenactment; not photo generation or current long-template replacement','character':choice,'artSha256':digest(art.read_bytes()),'templateSha256':digest((root/'character-template.json').read_bytes()),'output':verify(out,'Self-drawn fox/robot original test art; no likeness input or provider'),'fullDecodeExit':0};assert proof['output']['videoFrames']==150;atomic_json(state/(choice+'-character-receipt.json'),proof);return proof

def measured(root,state,version):
 saved=read_json(state/'learned-versions'/(version+'.json'));child=saved['child'];plan=child['candidate'];source=state/'reference.mp4';assert digest(source.read_bytes())==plan['parentMedia'];currentBytes=(state/'project.json').read_bytes();assert digest(currentBytes)==saved['parentProjectSha256']
 od=state/'outputs';od.mkdir(exist_ok=True);out=od/f'r{read_json(state/"project.json")["timeline"]["revision"]+3000}-{digest(json.dumps(child,sort_keys=True).encode())[:12]}.mp4'
 window=plan['renderPlan'][1]['sourceOut'];nextstart=plan['renderPlan'][2]['sourceIn'];credit='Tears of Steel (CC) Blender Foundation | mango.blender.org; CC BY 3.0; measured learning re-edit, original audio omitted'
 subprocess.run(['ffmpeg','-v','error','-nostdin','-y','-i',str(source),'-filter_complex',f'[0:v]trim=start=0:end={window},setpts=PTS-STARTPTS[a];[0:v]trim=start={nextstart},setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1:a=0[v]','-map','[v]','-an','-r','24','-c:v','libx264','-threads','2','-preset','ultrafast','-crf','23','-metadata','copyright='+credit,'-metadata','comment=Explicitly adopted measured shot-2 timing; removes action tail; no visual AI result','-movflags','+faststart',str(out)],check=True,capture_output=True,timeout=240)
 output=verify(out,credit);assert output['videoFrames']==1870 and abs(output['durationSeconds']-77.916667)<.001
 assert (state/'project.json').read_bytes()==currentBytes
 info=media_info(out);assert 'Blender' in info['format']['tags']['copyright']
 proof={'scope':'actual-source measured learning, explicit adoption, parent unchanged; no vision AI','learningVersion':version,'parentProjectSha256':saved['parentProjectSha256'],'output':output,'embeddedCopyright':info['format']['tags']['copyright'],'fullDecodeExit':0};atomic_json(state/'measured-learning-render.json',proof);return proof
