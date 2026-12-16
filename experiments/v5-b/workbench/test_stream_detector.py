from stream_detector import detect_frames
W,H=32,18
base=[(x*4+y*2)%130+30 for y in range(H) for x in range(W)]
def rgb(a):return bytes(v for x in a for v in (x,x,x))
flash=[rgb(base),rgb(base),rgb([x+25 for x in base]),rgb(base),rgb(base)]
assert detect_frames(flash,list(range(5)))['observedCutsUs']==[]
pan=[rgb([base[y*W+(x+i*2)%W] for y in range(H) for x in range(W)]) for i in range(12)]
assert detect_frames(pan,list(range(12)))['observedCutsUs']==[]
other=rgb([220-x for x in base]);a=rgb(base)
for width in [1,2]:
 frames=[a,a]+[other]*width+[a,a];r=detect_frames(frames,list(range(len(frames))));assert 2 in r['observedCutsUs'] and 2+width in r['observedCutsUs']
print('PASS 4/4: moderate flash, continuous fast translation, one/two-frame true jumps; no minimum length')
