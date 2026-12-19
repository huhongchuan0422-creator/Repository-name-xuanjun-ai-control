/* Full-content detail navigation shared by client and service workspaces. */
const DetailPages=(()=>{
 let config,context=null,current=null,base=null,restoring=null,sequence=0;
 const frames=new Map(),get=id=>document.getElementById(id);
 const callKey=x=>JSON.stringify([x.key,x.args]);
 function run(key,args,fn){const previous=context;context={key,args};try{return fn()}finally{context=previous}}
 function formState(root){return [...root.querySelectorAll('input,textarea,select')].map(e=>({value:e.value,checked:e.checked,selectionStart:e.selectionStart,selectionEnd:e.selectionEnd}))}
 function restoreForm(root,values=[]){[...root.querySelectorAll('input,textarea,select')].forEach((e,i)=>{const v=values[i];if(!v)return;e.value=v.value;if('checked'in e)e.checked=v.checked;if(typeof e.setSelectionRange==='function'&&v.selectionStart!==null)try{e.setSelectionRange(v.selectionStart,v.selectionEnd)}catch{}})}
 function capture(){if(current){current.form=formState(get('drawer'));current.scroll=window.scrollY;current.html=get('detailbody').innerHTML;frames.set(current.id,current)}}
 function stateFor(frame){return {geoDetail:{id:frame.id,key:frame.key,args:frame.args,source:frame.source,parent:frame.parent,base:base,app:config.capture()}}}
 function routeURL(frame){return '#'+frame.source+'?detail='+encodeURIComponent(frame.key)}
 function paint(frame){current=frame;get('main').hidden=true;get('scrim').hidden=false;get('scrim').classList.add('show');get('drawer').classList.toggle('wide',frame.wide);get('drawer').innerHTML=`<div class="detail-navigation"><button class="detail-back" onclick="DetailPages.back()">← ${frame.parent?'返回上一层':'返回'+base.label}</button><span class="detail-location"></span></div><div id="detailbody">${frame.html}</div>`;const heading=get('drawer').querySelector('h1');frame.title=heading?.textContent||'详情';get('drawer').querySelector('.detail-location').textContent=frame.title;get('drawer').setAttribute('aria-label',frame.title);get('breadcrumb').textContent=(config.decorate?.(frame.key)||base.label)+' / '+frame.title;document.body.style.overflow='';restoreForm(get('drawer'),frame.form);if(heading){heading.tabIndex=-1;heading.focus({preventScroll:true})}window.scrollTo({top:frame.scroll||0,behavior:'instant'});}
 function open(html,wide=false){const invocation=context||{key:'detail',args:[]};capture();if(!base){base={route:config.route(),label:get('breadcrumb').textContent,scroll:window.scrollY,app:config.capture()};window.history.replaceState({geoBase:base},'','#'+base.route)}
 let frame;
 if(restoring){frame={...restoring,key:invocation.key,args:invocation.args,html,wide};restoring=null}
 else if(current&&callKey(current)===callKey(invocation)){frame={...current,html,wide};frame.form=undefined;window.history.replaceState(stateFor(frame),'',routeURL(frame))}
 else {let ancestor=current?.parent?frames.get(current.parent):null,hops=1;while(ancestor&&callKey(ancestor)!==callKey(invocation)){ancestor=ancestor.parent?frames.get(ancestor.parent):null;hops++}
 if(ancestor){frame={...ancestor,html,wide};frames.set(frame.id,frame);window.history.go(-hops)}
 else {frame={...invocation,id:'detail-'+Date.now()+'-'+(++sequence),source:base.route,parent:current?.id||null,html,wide,scroll:0};window.history.pushState(stateFor(frame),'',routeURL(frame))}}
 frames.set(frame.id,frame);paint(frame);}
 function showBase(scroll=true){current=null;get('scrim').classList.remove('show');get('scrim').hidden=true;get('main').hidden=false;document.body.style.overflow='';if(base){config.nav?.();get('breadcrumb').textContent=base.label;if(scroll)window.scrollTo({top:base.scroll||0,behavior:'instant'})}}
 function leave(update=true){if(!current&&!base)return;capture();showBase();if(update&&base)window.history.replaceState({geoBase:base},'','#'+base.route);base=null;}
 function back(){if(!current)return;capture();if(window.history.state?.geoDetail){window.history.back();return}showBase();base=null;}
 function restoreFromLocation(){const state=window.history.state,route=location.hash.slice(1).split('?')[0]||config.defaultRoute();const detail=state?.geoDetail;const cached=detail&&frames.get(detail.id);if(detail){base=detail.base;config.restore(detail.app);if(config.route()!==detail.source||!get('main').innerHTML){showBase(false);config.go(detail.source,false);base=detail.base}restoring=cached?{...cached}:{...detail,scroll:0};config.handlers[detail.key]?.(...detail.args);if(restoring){restoring=null;showBase(false);window.history.replaceState({geoBase:base},'','#'+detail.source);base=null}return}
 const sameBase=base?.route===route;const saved=state?.geoBase;capture();showBase(false);base=null;if(saved)config.restore(saved.app);if(!sameBase)config.go(route,false);if(saved)window.scrollTo({top:saved.scroll||0,behavior:'instant'});
 const key=new URLSearchParams(location.hash.split('?')[1]||'').get('detail');if(key&&config.handlers[key])config.handlers[key]();}
 function init(c){config=c;get('scrim').hidden=true;window.addEventListener('popstate',restoreFromLocation);window.addEventListener('hashchange',()=>{const route=location.hash.slice(1).split('?')[0];if(route!==config.route()||(!location.hash.includes('?detail=')&&current))restoreFromLocation()});restoreFromLocation()}
 return {run,open,leave,back,init,get active(){return !!current}};
})();
