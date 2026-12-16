"""Adjacent pixel and spatial-gradient evidence; no frame/time exceptions or minimum shot duration."""
import math

def detect_frames(rgb,pts,w=32,h=18):
 lum=[[.2126*b[i]+.7152*b[i+1]+.0722*b[i+2] for i in range(0,len(b),3)] for b in rgb]
 def edge(a):return [a[y*w+x+1]-a[y*w+x] for y in range(h) for x in range(w-1)]+[a[(y+1)*w+x]-a[y*w+x] for y in range(h-1) for x in range(w)]
 edges=[edge(a) for a in lum];mad=[0]+[sum(abs(a-b) for a,b in zip(rgb[i-1],rgb[i]))/len(rgb[i])/255 for i in range(1,len(rgb))];rows=[];old=[];cuts=[]
 for i in range(1,len(rgb)):
  a,b=edges[i-1:i+1];cos=sum(x*y for x,y in zip(a,b))/max(1,math.sqrt(sum(x*x for x in a)*sum(y*y for y in b)))
  luma=sum(abs(x-y) for x,y in zip(lum[i-1],lum[i]))/len(lum[i])/255
  neighbor=max(mad[i-1],mad[i+1] if i+1<len(mad) else 0,.01)
  structural=luma>.06 and cos<.25 and mad[i]>3*neighbor
  if mad[i]>.15:old.append(pts[i])
  if mad[i]>.15 or structural:cuts.append(pts[i]);rows.append({'frame':i,'ptsUs':pts[i],'rgbMad':mad[i],'lumaMad':luma,'edgeCosine':cos,'neighborMad':neighbor,'reason':'RGB_MAD' if mad[i]>.15 else 'ABRUPT_SPATIAL_CHANGE'})
 return {'observedCutsUs':cuts,'legacyRgbMadCutsUs':old,'candidateEvidence':rows,'algorithm':'browser RGB MAD .15 plus abrupt spatial-gradient change (luma .06, cosine .25, neighbor ratio3); experimental'}
