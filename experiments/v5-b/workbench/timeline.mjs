export function snapUs(value, pts) {
 if (!Number.isSafeInteger(value) || !Array.isArray(pts) || !pts.length) throw new Error('PTS_REQUIRED');
 let lo=0,hi=pts.length;
 while(lo<hi){const m=(lo+hi)>>1;if(pts[m]<value)lo=m+1;else hi=m;}
 if(lo===0)return pts[0];if(lo===pts.length)return pts.at(-1);
 return value-pts[lo-1]<=pts[lo]-value?pts[lo-1]:pts[lo];
}
export function moveCut(timeline,id,value) {
 const t=structuredClone(timeline);const i=t.cuts.findIndex(c=>c.id===id);
 if(i<0)throw new Error('CUT_NOT_FOUND');
 const us=snapUs(value,t.framePtsUs);
 const before=i? t.cuts[i-1].us:0, after=i+1<t.cuts.length?t.cuts[i+1].us:t.endUs;
 if(!(before<us&&us<after))throw new Error('CUT_CROSSES_NEIGHBOUR');
 t.cuts[i].us=us;return t;
}
export function slots(timeline) {
 const edges=[0,...timeline.cuts.map(c=>c.us),timeline.endUs];
 return edges.slice(0,-1).map((a,i)=>({id:'slot-'+(i+1),inUs:a,outUs:edges[i+1],durationUs:edges[i+1]-a}));
}

export function addCut(timeline,value,id='manual-'+crypto.randomUUID()){
 const t=structuredClone(timeline),us=snapUs(value,t.framePtsUs);
 if(!(0<us&&us<t.endUs)||t.cuts.some(c=>c.us===us||c.id===id))throw Error('CUT_NOT_DISTINCT_INTERIOR_PTS');
 t.cuts.push({id,detectedUs:null,us,origin:'manual'});t.cuts.sort((a,b)=>a.us-b.us);return t;
}
export function deleteCut(timeline,id){const t=structuredClone(timeline);if(!t.cuts.some(c=>c.id===id))throw Error('CUT_NOT_FOUND');t.cuts=t.cuts.filter(c=>c.id!==id);return t;}
export function remapMaterials(before,after,materials){return slots(after).map(s=>{const previous=slots(before).findIndex(x=>x.inUs<=s.inUs&&s.inUs<x.outUs);return materials[Math.max(0,previous)];});}
