"""Render existing authorized live-footage plan; no generation, face replacement or provider call."""
import hashlib,json,pathlib,subprocess,tempfile,os
from server import atomic_json,media_info,digest

def cmd(a):
 p=subprocess.run(a,capture_output=True,text=True,timeout=240)
 if p.returncode:raise RuntimeError(p.stderr[-1600:])

def render_live(root,state,plan,revision):
 assert plan['status']=='READY_FOR_RENDER' and plan['mode']=='reenact-live'
 source=root/'real-assets/reference.mp4';assert digest(source.read_bytes())=='43d222b47dc2c8025a3a084903acb381531286467fc0a488b06ad4e4dfcb894f'
 ph=digest(json.dumps(plan,sort_keys=True).encode());key=f'r{revision}-'+ph[:12];od=state/'outputs';od.mkdir(exist_ok=True);out=od/(key+'.mp4');receipt=od/(key+'.json')
 if receipt.exists():return json.loads(receipt.read_text())
 clips=plan['clips'];end=0
 with tempfile.TemporaryDirectory(dir=state) as tmp:
  tmp=pathlib.Path(tmp);parts=[]
  for i,c in enumerate(clips):
   assert c['assetId']=='live-reference' and c['startMs']==end and not c['includeAudio']
   duration=c['endMs']-c['startMs'];assert duration>0 and 0<=c['sourceInMs']<c['sourceOutMs']<=80000 and c['sourceOutMs']-c['sourceInMs']==duration
   end=c['endMs'];p=tmp/f'{i}.mp4';parts.append(p)
   cmd(['ffmpeg','-v','error','-y','-ss',str(c['sourceInMs']/1000),'-i',str(source),'-t',str(duration/1000),'-an','-c:v','libx264','-threads','2','-preset','ultrafast','-crf','22',str(p)])
  listing=tmp/'list.txt';listing.write_text(''.join(f"file '{x}'\n" for x in parts))
  cmd(['ffmpeg','-v','error','-y','-f','concat','-safe','0','-i',str(listing),'-f','lavfi','-i','anullsrc=r=48000:cl=stereo','-map','0:v:0','-map','1:a:0','-c:v','copy','-c:a','aac','-t',str(end/1000),'-movflags','+faststart',str(out)])
 info=media_info(out);cmd(['ffmpeg','-v','error','-xerror','-i',str(out),'-f','null','-'])
 proof={'mode':plan['mode'],'scope':'Existing CC BY live footage re-edit only; not newly filmed reenactment, face replacement, or animation generation','sourceSha256':digest(source.read_bytes()),'sourceCredit':'(CC) Blender Foundation | mango.blender.org; excerpt original174–254s, no original audio','sourceLicense':'https://mango.blender.org/sharing/','plan':plan,'output':{'url':'/outputs/'+out.name,'sha256':digest(out.read_bytes()),'bytes':out.stat().st_size,'durationSeconds':float(info['format']['duration']),'videoFrames':int(next(s for s in info['streams'] if s['codec_type']=='video')['nb_frames']),'tracks':[s['codec_type'] for s in info['streams']]},'fullDecodeExit':0};atomic_json(receipt,proof);atomic_json(state/'person-live-variant.json',proof);return proof
