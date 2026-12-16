import json, subprocess, pathlib, hashlib, re, datetime
R=pathlib.Path(__file__).resolve().parent
def run(args):
 p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
 if p.returncode: raise RuntimeError(p.stderr[-4000:])
 return p
def ff(*args): return run(["ffmpeg","-hide_banner","-loglevel","error","-y",*map(str,args)])
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def probe(p):
 return json.loads(run(["ffprobe","-v","error","-show_format","-show_streams","-of","json",str(p)]).stdout)
fps=25
durations=[1.2,2.4,0.8,1.6]
colors=["red","blue","yellow","cyan"]
for i,(d,c) in enumerate(zip(durations,colors)):
 ff("-f","lavfi","-i",f"color=c={c}:s=640x360:r={fps}:d={d}","-c:v","libx264","-preset","ultrafast","-crf","20","-pix_fmt","yuv420p",R/f"ref-{i}.mp4")
(R/"reference-list.txt").write_text("".join(f"file '{R/f'ref-{i}.mp4'}'\n" for i in range(4)))
ff("-f","concat","-safe","0","-i",R/"reference-list.txt","-c","copy",R/"B-reference.mp4")
detection=run(["ffmpeg","-hide_banner","-i",str(R/"B-reference.mp4"),"-vf","select='gt(scene,0.15)',showinfo","-an","-f","null","-"])
(R/"B-scene-detection.log").write_text(detection.stderr)
cuts=[float(v) for v in re.findall(r"pts_time:([0-9.]+)",detection.stderr)]
expected=[1.2,3.6,4.4]
if len(cuts)!=len(expected) or any(abs(a-b)>1/fps/2 for a,b in zip(cuts,expected)):
 raise RuntimeError("SCENE_CUT_MISMATCH "+repr(cuts))
edges=[0.0]+cuts+[6.0]
shots=[]
for i,(a,b) in enumerate(zip(edges,edges[1:])):
 ff("-ss",a,"-i",R/"B-reference.mp4","-t",round(b-a,6),"-an","-c:v","libx264","-preset","ultrafast","-crf","20","-pix_fmt","yuv420p",R/f"B-shot-{i+1}.mp4")
 ff("-ss",round((a+b)/2,6),"-i",R/"B-reference.mp4","-frames:v","1",R/f"B-thumb-{i+1}.jpg")
 # Independently generated replacement assets, never extracted from the reference.
 ff("-f","lavfi","-i",f"testsrc2=size=640x360:rate={fps}:duration=8","-vf",f"hue=h={i*80}","-an","-c:v","libx264","-preset","ultrafast","-crf","22","-pix_fmt","yuv420p",R/f"B-replacement-{i+1}.mp4")
 # Apply measured slot duration to another source, starting at an independent offset.
 offset=[0.4,1.0,0.2,1.6][i]
 ff("-ss",offset,"-i",R/f"B-replacement-{i+1}.mp4","-t",round(b-a,6),"-an","-c:v","libx264","-preset","ultrafast","-crf","22","-pix_fmt","yuv420p",R/f"B-render-slot-{i+1}.mp4")
 shots.append({"slot":i+1,"referenceIn":a,"referenceOut":b,"seconds":round(b-a,6),"thumbnail":f"B-thumb-{i+1}.jpg","referenceClip":f"B-shot-{i+1}.mp4","replacementSource":f"B-replacement-{i+1}.mp4","replacementIn":offset,"replacementOut":round(offset+b-a,6),"requiredShotScale":"不适用：自有抽象测试画面，未由视觉模型识别","composition":"640×360全画面测试图","movement":"替换素材为动态testsrc2，参考色卡为静态","transition":"hard-cut","timingBasis":"ffmpeg scene score >0.15 measured boundary"})
template={"version":"B-template-v1","scope":"B隔离原语验证；未集成原V5候选","fps":fps,"source":"B-reference.mp4","expectedCuts":expected,"detectedCuts":cuts,"slots":shots,"license":{"reference":"本次FFmpeg自生成色卡","replacements":"本次FFmpeg自生成testsrc2","audio":"本次FFmpeg自生成正弦波","thirdPartyMaterial":False},"notImplemented":["原V5取源/脚本/渲染候选集成","正式本地入口","链接/搜索入口","人物实拍/动画替换","范片优点学习与模板新版本"]}
(R/"B-template-v1.json").write_text(json.dumps(template,ensure_ascii=False,indent=2))
(R/"render-list.txt").write_text("".join(f"file '{R/f'B-render-slot-{i+1}.mp4'}'\n" for i in range(4)))
ff("-f","concat","-safe","0","-i",R/"render-list.txt","-f","lavfi","-i","sine=frequency=440:sample_rate=48000:duration=6","-c:v","copy","-c:a","aac","-b:a","96k","-t","6","-movflags","+faststart",R/"B-template-replacement-output.mp4")
pr=probe(R/"B-template-replacement-output.mp4")
ff("-i",R/"B-template-replacement-output.mp4","-map","0:v:0","-map","0:a:0","-f","null","-")
duration=float(pr["format"]["duration"])
if abs(duration-6)>0.05: raise RuntimeError("OUTPUT_DURATION_MISMATCH")
frames=next(s for s in pr["streams"] if s["codec_type"]=="video").get("nb_frames")
if frames!="150": raise RuntimeError("FRAME_COUNT_MISMATCH "+repr(frames))
evidence={"version":"B","status":"PRIMITIVE_ISOLATED_PASS_NOT_V5_INTEGRATION","recordedUtc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"measuredCuts":cuts,"expectedCuts":expected,"slotDurations":[s["seconds"] for s in shots],"output":{"file":"B-template-replacement-output.mp4","sha256":sha(R/"B-template-replacement-output.mp4"),"bytes":(R/"B-template-replacement-output.mp4").stat().st_size,"durationSeconds":duration,"videoFrames":frames,"streams":[s["codec_type"] for s in pr["streams"]]},"referenceSha256":sha(R/"B-reference.mp4"),"templateSha256":sha(R/"B-template-v1.json"),"fullDecode":{"audio":True,"video":True,"exit":0},"browserPlaybackEnded":"NOT_TESTED","paidAICalls":0,"existingAChanged":False,"originalCandidateReused":False,"originalCandidateBlocker":"README script-edit-release/native-render source absent in attached workspace and fixed control-repo tree"}
(R/"B-evidence.json").write_text(json.dumps(evidence,ensure_ascii=False,indent=2))
hashes={p.name:sha(p) for p in R.iterdir() if p.is_file() and p.suffix in [".mp4",".jpg",".json",".py"]}
(R/"SHA256SUMS").write_text("".join(f"{v}  {k}\n" for k,v in sorted(hashes.items())))
print(json.dumps(evidence,ensure_ascii=False))
