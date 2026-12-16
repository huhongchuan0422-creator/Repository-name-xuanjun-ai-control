"""B-only HTTP workbench. Self-authored media from Actions 49759959836.
No production paths, secrets, AI calls or platform acquisition."""
import argparse, datetime, hashlib, json, os, pathlib, subprocess, tempfile, threading
from decimal import Decimal
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse
ROOT=pathlib.Path(__file__).resolve().parent
ASSETS=ROOT/"fixtures"
LOCK=threading.Lock()
def digest(data): return hashlib.sha256(data).hexdigest()
def read_json(p): return json.loads(p.read_text())
def atomic_json(p,v):
 p.parent.mkdir(parents=True,exist_ok=True)
 fd,name=tempfile.mkstemp(dir=p.parent,prefix=".save-")
 try:
  with os.fdopen(fd,"w") as f:
   json.dump(v,f,ensure_ascii=False,sort_keys=True,indent=2); f.flush(); os.fsync(f.fileno())
  os.replace(name,p)
 finally:
  if os.path.exists(name): os.unlink(name)
def command(args):
 p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,timeout=60)
 if p.returncode: raise RuntimeError("MEDIA_COMMAND_FAILED: "+p.stderr[-1200:])
 return p.stdout
def media_info(p):
 return json.loads(command(["ffprobe","-v","error","-show_format","-show_streams","-of","json",str(p)]))
def frame_pts(p):
 v=json.loads(command(["ffprobe","-v","error","-select_streams","v:0","-show_frames","-show_entries","frame=best_effort_timestamp_time","-of","json",str(p)]))
 return [int(Decimal(f["best_effort_timestamp_time"])*1000000) for f in v["frames"]]
def validate_project(p,original,pts):
 t=p["timeline"]; old=original["timeline"]
 if t["version"]!=1 or t["sourceRef"]!=old["sourceRef"] or t["endUs"]!=6000000: raise ValueError("TIMELINE_SOURCE_MISMATCH")
 if t.get("clockDomain")!="media-pts": raise ValueError("CAPTURE_CLOCK_NOT_MEDIA_PTS")
 if len(t["cuts"])!=3: raise ValueError("CUT_COUNT_CHANGED")
 previous=0
 for c,o in zip(t["cuts"],old["cuts"]):
  if c["id"]!=o["id"] or c["detectedUs"]!=o["detectedUs"]: raise ValueError("CUT_ID_OR_DETECTION_CHANGED")
  if type(c["us"]) is not int or c["us"] not in pts or not previous<c["us"]<t["endUs"]: raise ValueError("CUT_ORDER_OR_PTS_INVALID")
  previous=c["us"]
 if len(p["materialsBySlot"])!=4 or any(x not in MATERIALS for x in p["materialsBySlot"]): raise ValueError("SLOT_MATERIAL_INVALID")
 edges=[0]+[x["us"] for x in t["cuts"]]+[t["endUs"]]
 for i,m in enumerate(p["materialsBySlot"]):
  if edges[i+1]-edges[i]>MATERIALS[m]["outUs"]-MATERIALS[m]["inUs"]: raise ValueError("MATERIAL_TOO_SHORT")
 if p["sourceInfo"]["mode"] not in ["local-material","authorized-stream-frames","authorized-tab-capture","manual-allowed-view"]: raise ValueError("SOURCE_MODE_INVALID")
 if not isinstance(p["sourceInfo"]["shareTextOriginal"],str): raise ValueError("SHARE_TEXT_INVALID")
 if p["sourceInfo"]["mode"]!="local-material": raise ValueError("MODE_METADATA_ONLY_NO_ACQUISITION_IMPLEMENTATION")
MATERIALS={f"material-{i+1}":{"id":f"material-{i+1}","inUs":a,"outUs":b} for i,(a,b) in enumerate(zip([0,1200000,3600000,4400000],[1200000,3600000,4400000,6000000]))}
def render(state,project,manifest):
 revision=project["timeline"]["revision"]
 project_hash=digest(json.dumps(project,sort_keys=True,ensure_ascii=False).encode())
 key=f"r{revision}-"+project_hash[:12]
 outdir=state/"outputs";outdir.mkdir(exist_ok=True)
 output=outdir/(key+".mp4")
 receipt=outdir/(key+".json")
 if receipt.exists() and output.exists():
  previous=read_json(receipt)
  if digest(output.read_bytes())!=previous["output"]["sha256"]:raise ValueError("OUTPUT_DIGEST_CHANGED")
  return previous
 edges=[0]+[c["us"] for c in project["timeline"]["cuts"]]+[6000000]
 slots=[]
 with tempfile.TemporaryDirectory(dir=state,prefix="render-") as tmp:
  tmp=pathlib.Path(tmp)
  parts=[]
  for i,mid in enumerate(project["materialsBySlot"]):
   m=MATERIALS[mid];duration=(edges[i+1]-edges[i])/1000000
   target=tmp/f"slot-{i+1}.mp4"
   command(["ffmpeg","-hide_banner","-loglevel","error","-y","-ss",str(m["inUs"]/1000000),"-i",str(ASSETS/"baseline.mp4"),"-t",str(duration),"-an","-c:v","libx264","-preset","ultrafast","-crf","22","-pix_fmt","yuv420p",str(target)])
   parts.append(target)
   slots.append({"id":f"slot-{i+1}","timelineInUs":edges[i],"timelineOutUs":edges[i+1],"durationUs":edges[i+1]-edges[i],"materialId":mid,"sourceInUs":m["inUs"],"sourceOutUs":m["inUs"]+edges[i+1]-edges[i],"sourceSha256":manifest["baseline"]["sha256"],"slotSha256":digest(target.read_bytes())})
  listing=tmp/"concat.txt";listing.write_text("".join(f"file '{x}'\n" for x in parts))
  staged=tmp/"output.mp4"
  command(["ffmpeg","-hide_banner","-loglevel","error","-y","-f","concat","-safe","0","-i",str(listing),"-i",str(ASSETS/"baseline.mp4"),"-map","0:v:0","-map","1:a:0","-c:v","copy","-c:a","aac","-b:a","96k","-t","6","-movflags","+faststart",str(staged)])
  info=media_info(staged)
  tracks=[x["codec_type"] for x in info["streams"]]
  v=next(x for x in info["streams"] if x["codec_type"]=="video")
  if tracks!=["video","audio"] or abs(float(info["format"]["duration"])-6)>0.05 or int(v["nb_frames"])!=150: raise RuntimeError("OUTPUT_TRACK_OR_DURATION_MISMATCH")
  command(["ffmpeg","-hide_banner","-loglevel","error","-i",str(staged),"-map","0:v:0","-map","0:a:0","-f","null","-"])
  os.replace(staged,output)
 proof={"version":"B-workbench-render-v2","projectRevision":revision,"projectSha256":project_hash,"sourceRun":49759959836,"slots":slots,"renderInvocations":1,"output":{"url":"/outputs/"+output.name,"sha256":digest(output.read_bytes()),"bytes":output.stat().st_size,"durationSeconds":float(info["format"]["duration"]),"videoFrames":int(v["nb_frames"]),"tracks":tracks},"fullDecodeExit":0}
 atomic_json(receipt,proof);return proof
def main():
 parser=argparse.ArgumentParser();parser.add_argument("--state",required=True);parser.add_argument("--ready",required=True);args=parser.parse_args()
 state=pathlib.Path(args.state).resolve();state.mkdir(parents=True,exist_ok=True)
 manifest=read_json(ASSETS/"manifest.json")
 manifest["scripts"]={name:{"url":"/"+name,"sha256":digest((ROOT/name).read_bytes())} for name in ["app.js","timeline.mjs"]}
 atomic_json(state/"runtime-manifest.json",manifest)
 for key,filename in [("baseline","baseline.mp4"),("reference","reference.mp4")]:
  if digest((ASSETS/filename).read_bytes())!=manifest[key]["sha256"]:raise RuntimeError("FIXED_ACTIONS_ASSET_DIGEST_MISMATCH")
 pts=frame_pts(ASSETS/"reference.mp4")
 original={"timeline":{"version":1,"sourceRef":"sha256:"+manifest["reference"]["sha256"],"endUs":6000000,"revision":1,"clockDomain":"media-pts","cuts":[{"id":f"cut-{i+1}","detectedUs":v,"us":v} for i,v in enumerate([1200000,3600000,4400000])],"framePtsUs":pts},"materialsBySlot":["material-1","material-2","material-3","material-4"],"sourceInfo":{"mode":"local-material","shareTextOriginal":"","verifiedWorkRef":{"platform":"self-generated-fixture","id":"Actions-49759959836","evidenceRef":"manifest.json"},"captureElapsedUs":None}}
 project_file=state/"project.json"
 if not project_file.exists():atomic_json(project_file,original)
 thumbs=state/"thumbs";thumbs.mkdir(exist_ok=True)
 for i,(a,b) in enumerate(zip([0,1.2,3.6,4.4],[1.2,3.6,4.4,6])):
  target=thumbs/f"slot-{i+1}.jpg"
  if not target.exists():command(["ffmpeg","-hide_banner","-loglevel","error","-y","-ss",str((a+b)/2),"-i",str(ASSETS/"baseline.mp4"),"-frames:v","1",str(target)])
 class Handler(BaseHTTPRequestHandler):
  def log_message(self,*args):pass
  def send(self,data,mime,status=200,download=None):
   self.send_response(status);self.send_header("Content-Type",mime);self.send_header("Content-Length",str(len(data)));self.send_header("Cache-Control","no-store")
   if download:self.send_header("Content-Disposition",'attachment; filename="'+download+'"')
   self.end_headers();self.wfile.write(data)
  def js(self,data,status=200):self.send(json.dumps(data,ensure_ascii=False).encode(),"application/json",status)
  def do_GET(self):
   path=urlparse(self.path).path
   if path=="/health":return self.js({"status":"B_ISOLATED_READY"})
   if path=="/api/manifest":return self.js(manifest)
   if path=="/api/project":return self.js(read_json(project_file))
   if path=="/api/materials":return self.js(list(MATERIALS.values()))
   if path=="/":return self.send((ROOT/"index.html").read_bytes(),"text/html; charset=utf-8")
   if path=="/app.js":return self.send((ROOT/"app.js").read_bytes(),"text/javascript")
   if path=="/timeline.mjs":return self.send((ROOT/"timeline.mjs").read_bytes(),"text/javascript")
   if path in ["/media/baseline.mp4","/media/reference.mp4","/download/baseline.mp4"]:
    filename="reference.mp4" if "reference.mp4" in path else "baseline.mp4"
    return self.send((ASSETS/filename).read_bytes(),"video/mp4",download=filename if path.startswith("/download") else None)
   if path.startswith("/thumbs/"):
    name=path.rsplit("/",1)[1]
    if name in [f"slot-{i}.jpg" for i in range(1,5)]:return self.send((thumbs/name).read_bytes(),"image/jpeg")
   if path.startswith("/outputs/"):
    name=path.rsplit("/",1)[1]
    if "/" not in name and name.endswith(".mp4") and (state/"outputs"/name).is_file():return self.send((state/"outputs"/name).read_bytes(),"video/mp4",download=name if "download=1" in self.path else None)
   return self.js({"error":"NOT_FOUND"},404)
  def do_POST(self):
   if self.headers.get("Origin") not in [None,"http://"+self.headers.get("Host","")]:return self.js({"error":"ORIGIN_MISMATCH"},403)
   try:
    count=int(self.headers.get("Content-Length","0"))
    if not 0<count<100000:raise ValueError("BODY_SIZE")
    data=json.loads(self.rfile.read(count))
    with LOCK:
     current=read_json(project_file)
     if self.path=="/api/project":
      if data["timeline"]["revision"]!=current["timeline"]["revision"]:raise ValueError("REVISION_CONFLICT")
      validate_project(data,original,pts)
      data["timeline"]["framePtsUs"]=pts
      data["timeline"]["revision"]+=1
      atomic_json(project_file,data)
      return self.js(data)
     if self.path=="/api/render":
      if data["revision"]!=current["timeline"]["revision"]:raise ValueError("REVISION_CONFLICT")
      validate_project(current,original,pts)
      return self.js(render(state,current,manifest))
     return self.js({"error":"NOT_FOUND"},404)
   except ValueError as e:return self.js({"error":str(e)},409)
   except Exception as e:return self.js({"error":str(e)[:1500]},500)
 server=ThreadingHTTPServer(("127.0.0.1",0),Handler)
 atomic_json(pathlib.Path(args.ready),{"origin":f"http://127.0.0.1:{server.server_port}","pid":os.getpid()})
 server.serve_forever()
if __name__=="__main__":main()
