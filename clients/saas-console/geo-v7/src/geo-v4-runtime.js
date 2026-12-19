import {makeApi} from './api.js';
import {makeGeoHttpService} from './geo-v4-http-service.js';
import {assertTenant,geoCustomerState,geoCanExecute,geoNoGuaranteeText} from './geo.js';

export const GEO_SERVICE_HOOK='__XJ_GEO_CUSTOMER_SERVICE__';
const ACTIONS={saveSetup:'SAVE_BRAND',advance:'ADVANCE_OPTIMIZATION',addComment:'ADD_VERSION_COMMENT',approvalConfirm:'APPROVE_VERSION',createRound:'CREATE_NEXT_ROUND'};
const cleanProjectId=x=>typeof x==='string'&&/^[-\w]{1,128}$/.test(x)?x:null;
const ready=x=>x&&x.status==='READY';
const safe=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

export function resolveGeoProject(me,search=''){
 const projects=Array.isArray(me?.projects)?me.projects:[];
 const hints=new URLSearchParams(search).getAll('project');
 const hint=cleanProjectId(hints[0]);
 if(hints.length&&(!hint||hints.length!==1))return{status:'PROJECT_FORBIDDEN',project:null};
 if(hint){const p=projects.find(x=>x?.id===hint);return p?{status:'READY',project:p}:{status:'PROJECT_FORBIDDEN',project:null}}
 if(projects.length===1)return{status:'READY',project:projects[0]};
 if(projects.length===0)return{status:'NO_PROJECT',project:null};
 return{status:'PROJECT_SELECTION_REQUIRED',project:null};
}

function closed(mode,project=null,me=null,error=null,state=null){return{mode,service:null,project,state,snapshot:null,me,error}}

export async function loadGeoRuntime({api=makeApi(),service=globalThis[GEO_SERVICE_HOOK]||null,search=globalThis.location?.search||''}={}){
 let me;
 try {
  me=await api.me();
 } catch(error) {
  const mode=error?.status===401?'SIGNED_OUT'
   :error?.status===403?'ACCOUNT_ACCESS_DENIED'
   :error?.status===404?'ACCOUNT_ROUTE_UNAVAILABLE'
   :'ACCOUNT_SERVICE_ERROR';
  return closed(mode,null,null,error);
 }
 if(me?.account_status==='VERIFIED'&&!Object.hasOwn(me,'projects'))return closed('LOGIN_ONLY',null,me);
 const selected=resolveGeoProject(me,search);if(selected.status!=='READY')return closed(selected.status,null,me);
 const p=selected.project,tenant=typeof p.tenant==='string'&&p.tenant?p.tenant:null;
 if(!tenant)return closed('TENANT_UNKNOWN',p,me);
 if(!service||typeof service.snapshot!=='function')return{...closed('NOT_CONNECTED',p,me),state:geoCustomerState({tenant_id:tenant,role:p.role,connection:'NOT_CONNECTED',entitlement:{enabled:false}})};
 let snapshot;
 try{snapshot=await service.snapshot({project_id:p.id,tenant_id:tenant,customer_id:p.customer||null},{actorId:me.user_id})}
 catch(error){
  const mode=error?.message==='GEO_SNAPSHOT_SUBJECT_MISMATCH'?'INTEGRITY_ERROR'
   :error?.status===401?'SIGNED_OUT'
   :error?.status===403?'GEO_ACCESS_DENIED'
   :error?.status===404?'GEO_ROUTE_UNAVAILABLE'
   :'SERVICE_ERROR';
  const state=geoCustomerState({tenant_id:tenant,role:p.role,connection:'UNKNOWN',entitlement:{enabled:false}});
  return closed(mode,p,me,error,state);
 }
 try{
  assertTenant(snapshot,tenant);
  const state=geoCustomerState({tenant_id:tenant,role:p.role,connection:snapshot.connection||'UNKNOWN',entitlement:snapshot.entitlement||{},retry_limit:snapshot.retry_limit,timeout_seconds:snapshot.timeout_seconds,approval_required:snapshot.approval_required,approval_state:snapshot.approval_state});
  return{mode:state.service_ready?'CONNECTED':'NOT_READY',service,project:p,state,snapshot,me};
 }catch(error){
  const state=geoCustomerState({tenant_id:tenant,role:p.role,connection:'UNKNOWN',entitlement:{enabled:false}});
  return{mode:'INTEGRITY_ERROR',service:null,project:p,state,snapshot:null,me,error};
 }
}

export function geoRuntimeNotice(r){
 switch(r?.mode){
  case 'LOADING': return '正在读取 GEO 状态';
  case 'SIGNED_OUT': return '请先登录后查看 GEO 服务';
  case 'LOGIN_ONLY': return '账号已登录。GEO 服务尚未接入。';
  case 'ACCOUNT_ACCESS_DENIED': return '账户身份校验未通过，请检查登录状态或账户权限';
  case 'ACCOUNT_ROUTE_UNAVAILABLE': return '账户入口暂不可用，请稍后重试';
  case 'ACCOUNT_SERVICE_ERROR': return '暂时无法核对账户，请检查网络或稍后重试';
  case 'PROJECT_SELECTION_REQUIRED': return '请选择要管理的客户项目';
  case 'PROJECT_FORBIDDEN': return '当前账号无权访问该项目';
  case 'NO_PROJECT': return '当前账号没有可用项目';
  case 'TENANT_UNKNOWN': return '当前项目缺少租户信息，暂不能使用 GEO';
  case 'INTEGRITY_ERROR': return '真实服务身份或租户校验失败，已停止展示和执行';
  case 'GEO_ACCESS_DENIED': return '当前会话无法访问 GEO，请检查账户与项目权限';
  case 'GEO_ROUTE_UNAVAILABLE': return 'GEO 接口暂不可用，请稍后重试';
  case 'SERVICE_ERROR': return '真实 GEO 服务暂时不可用，当前不会创建任务或写入数据';
  case 'NOT_CONNECTED': return '真实 GEO 服务尚未接通；当前不会把演示数据作为真实结果';
  case 'NOT_READY': return r.state?.service_label||'GEO 服务当前不可执行';
  case 'CONNECTED': {
   const snapshot=r.snapshot||{};
   const run=snapshot.diagnosis_run;
   if(snapshot.diagnosis_start?.reason==='TRIAL_SITE_AND_MANUAL_ONLY'){
    return '官网首案试用支持网页检查和人工观察，未启用付费模型。';
   }
   if(run?.state==='UNKNOWN')return '上一轮有请求结果待核对，请查看逐题回执。';
   if(run?.state==='STOPPED_AUTHORITY')return '项目权限已变化，本轮采样已停止。';
   if(run?.state==='QUEUED'||run?.state==='RUNNING'){
    return '正在采样，已收到 '+run.receipts+' / '+run.planned_questions+' 道题的回执。';
   }
   if(ready(snapshot.metrics)&&snapshot.metrics.valid_answers){
    return '本轮有 '+snapshot.metrics.valid_answers.value+' 条有效回答，可在行动计划中核对来源。';
   }
   if(snapshot.diagnosis_start?.status==='READY'&&snapshot.actions?.REFRESH_DIAGNOSIS){
    return '已连接当前项目，可以开始 AI 诊断。';
   }
   if(snapshot.diagnosis_start?.reason==='BRAND_WEBSITE_REQUIRED'){
    return '填写品牌名称和官网，保存后查看诊断范围。';
   }
   if(['diagnosis','task','results'].every(name=>!ready(snapshot[name]))){
    if(snapshot.actions?.IMPORT_OBSERVATION===true)return '已连接当前项目，可以录入人工观察。自动诊断、优化任务和效果数据暂未接入。';
    if(snapshot.actions?.SAVE_BRAND===true)return '已连接当前项目，可以保存品牌资料。自动诊断、优化任务和效果数据暂未接入。';
    return '当前项目可查看。自动诊断、优化任务和效果数据暂未接入。';
   }
   return r.state?.service_label||'已连接当前项目，请查看各项工作状态。';
  }
  default: return 'GEO 服务状态暂未确认';
 }
}

export function buildGeoView(r){
 const s=r?.snapshot||{},ent=r?.state?.entitlement||{};
 const brand=ready(s.brand)?{name:s.brand.name||null,website:s.brand.website||null}:null;
 const usage=ready(s.usage)?{plan:s.usage.plan||ent.plan||null,used:Number.isInteger(s.usage.used)?s.usage.used:null,remaining:Number.isInteger(s.usage.remaining)?s.usage.remaining:null,quota:Number.isInteger(s.usage.quota)?s.usage.quota:ent.quota,valid_until:s.usage.valid_until??ent.valid_until,source:typeof s.usage.source==='string'&&s.usage.source?s.usage.source:null}:null;
 const metrics=ready(s.metrics)?s.metrics:null,diagnosis=ready(s.diagnosis)?s.diagnosis:null,task=ready(s.task)?s.task:null,results=ready(s.results)?s.results:null,versions=ready(s.versions)?s.versions:null,next_round=ready(s.next_round)?s.next_round:null,scope=ready(s.scope)?s.scope:null,identity=ready(s.identity)?s.identity:null;
 const notice=s.pending_command?.request_id
  ?'操作结果待确认，原操作号：'+s.pending_command.request_id
  :geoRuntimeNotice(r);
 return{verified:r?.mode==='CONNECTED',brand,usage,metrics,diagnosis,task,results,versions,next_round,scope,identity,notice,actions:s.actions&&typeof s.actions==='object'?s.actions:{},noGuarantee:geoNoGuaranteeText()};
}

function setText(el,v){if(el)el.textContent=v}
function metricDisplay(metric,isRate){
 if(!metric)return {value:'—',status:'数据不足',basis:'真实字段未接入'};
 if(!isRate){
  const count=metric.value;
  if(Number.isSafeInteger(count)&&count>=0)return {value:String(count),status:'真实服务数据',basis:'按已核来源计数'};
  return {value:'—',status:'数据不足',basis:'未收到有效计数'};
 }
 const {numerator,denominator}=metric;
 if(!Number.isSafeInteger(numerator)||!Number.isSafeInteger(denominator)||numerator<0||denominator<0||numerator>denominator){
  return {value:'—',status:'数据不足',basis:'有效回答口径未确认'};
 }
 if(denominator===0)return {value:'—',status:'无有效回答',basis:'0 / 0 条有效回答'};
 return {value:(numerator/denominator*100).toFixed(1)+'%',status:'按有效回答计算',basis:numerator+' / '+denominator+' 条有效回答'};
}
function maskMetrics(doc,msg='数据不足'){for(const c of doc.querySelectorAll('.metric')){setText(c.querySelector('strong'),'—');setText(c.querySelector('.change'),msg);setText(c.querySelector('.base'),'等待真实服务数据')}}
function bindMetrics(doc,metrics){
 const rates={
  '官网同域链接出现率':metrics?.official_link,
  '无提示品牌提及率':metrics?.unprompted_mention,
  '官网被引用比例':metrics?.citation,
  '品牌被提及比例':metrics?.mention,
  '初始官网引用比例':metrics?.citation_baseline,
  '初始品牌提及比例':metrics?.mention_baseline
 };
 const counts={'实际网站访问':metrics?.visits,'实际客户询盘':metrics?.inquiries,'有效回答':metrics?.valid_answers};
 for(const card of doc.querySelectorAll('.metric')){
  const label=card.querySelector('.metriclabel')?.textContent?.trim();
  const isRate=Object.hasOwn(rates,label);
  const metric=isRate?rates[label]:Object.hasOwn(counts,label)?counts[label]:null;
  const {value,status,basis}=metricDisplay(metric,isRate);
  setText(card.querySelector('strong'),value);
  setText(card.querySelector('.change'),status);
  let description=basis;
  if(label==='有效回答'&&metric)description='本轮计划 '+metrics.planned_questions+' 题';
  if(label==='官网同域链接出现率'&&metric)description=basis+'，正文待核对';
  if(label==='无提示品牌提及率'&&metric)description=metric.denominator
   ?metric.numerator+' / '+metric.denominator+' 条原题未含品牌名的回答':'本轮无可用的无品牌提示题';
  setText(card.querySelector('.base'),description);
 }
}
function maskRegions(doc,selectors,msg){for(const sel of selectors)for(const el of doc.querySelectorAll(sel)){el.setAttribute?.('data-geo-masked','true');el.textContent=msg}}
function maskUnboundDemo(doc,v){
 maskRegions(doc,['.tablewrap','.chartwrap','.evidencebox','.quotebox'],'真实明细未接入或数据不足');
 if(!v.scope)maskRegions(doc,['.scope'],'真实观察范围未接入');
 if(!v.diagnosis)maskRegions(doc,['#issuelist','.explain'],'真实诊断数据未接入');
 if(!v.task)maskRegions(doc,['.nextaction','.hero','.planitem','.execstep','.detailhero','.history','.emptyhistory','.sourcebox','.ownerline'],'真实优化任务未接入');
 if(!v.versions)maskRegions(doc,['.review','.comment'],'真实版本与确认状态未接入');
 if(!v.results)maskRegions(doc,['.reportbanner','.comparison','.rowline'],'真实效果数据未接入或数据不足');
 if(!v.results||!v.next_round)maskRegions(doc,['.callnext'],v.results?'下一轮资格与任务创建状态未接入':'真实效果数据未接入或数据不足');
 for(const el of doc.querySelectorAll('select')){
  if(!v.scope&&!el.closest?.('#geo-manual-evidence,#geo-sampling-settings,#geo-search-receipts'))el.disabled=true;
 }
}
function bindDiagnosis(doc,d){
 const list=doc.querySelector('#issuelist');if(!list)return;
 if(!Array.isArray(d?.items)||!d.items.length){list.textContent='真实诊断数据不足';return}
 list.innerHTML=d.items.map((x,i)=>'<article class="issue"><div class="issueicon">'+(i===0?'!':'↗')+'</div><div><h3>'+safe(x.title||'诊断项')+'</h3><div class="description">'+safe(x.cause||'诊断依据未接入')+'</div><div class="issuemeta"><span>相关页面：'+safe(x.page||'未接入')+'</span><span>观察：'+safe(x.observation||'数据不足')+'</span><span>问题类型：'+safe(x.category||'待确认')+'</span></div></div><div class="issueright"><span class="tag">'+safe(x.level||'待确认')+'</span></div></article>').join('');
}
function bindTask(doc,t){
 const next=doc.querySelector('.nextaction');if(next){setText(next.querySelector('.actiontitle'),t?.title||'当前优化任务');const p=next.querySelector(':scope > p');setText(p,t?.summary||'任务状态来自真实服务')}
 for(const el of doc.querySelectorAll('.emptyhistory'))setText(el,t?.status_label||t?.state||'真实任务状态未接入');
 const hero=doc.querySelector('.detailhero h2');if(hero&&t?.title)setText(hero,t.title);
 const steps=Array.isArray(t?.steps)?t.steps:[];const nodes=[...doc.querySelectorAll('.execstep')];
 if(steps.length)nodes.forEach((el,i)=>{const x=steps[i];if(!x){el.textContent='该步骤真实状态未接入';return}setText(el.querySelector('h3'),x.title||('步骤 '+(i+1)));const ps=el.querySelectorAll('p');if(ps[0])setText(ps[0],x.summary||'');if(ps[1])setText(ps[1],x.status_label||x.state||'')});
 else maskRegions(doc,['.execstep'],'真实任务步骤未接入');
}
function bindVersions(doc,vv){
 const ver=Number.isInteger(vv?.current_version)&&vv.current_version>0?vv.current_version:null;
 const conf={PENDING:'等待你确认',APPROVED:'内容已确认',CHANGES_REQUESTED:'需修改后再确认'}[String(vv?.confirmation_state||'').toUpperCase()]||'确认状态未知';
 const publication={PUBLISHED:'已发布',NOT_PUBLISHED:'尚未发布',PENDING:'等待发布'}[vv?.publication_status]||'发布状态尚未核实';
 for(const el of doc.querySelectorAll('.review')){
  setText(el.querySelector('.mini'),'内容版本 '+(ver===null?'待接入':ver)+' · '+conf+' · '+publication);
 }
 const list=Array.isArray(vv?.comments)?vv.comments.filter(x=>typeof x==='string'&&x.trim()):[];
 const commentsReady=vv?.comments_status==='READY'||Array.isArray(vv?.comments);
 const empty=commentsReady?'暂无版本评论记录':'版本评论暂未接入';
 const nodes=[...doc.querySelectorAll('.comment')];
 nodes.forEach((el,i)=>{el.textContent=list[i]?'我的内容意见 '+list[i]:empty});
}
const NEXT_ELIGIBILITY={ELIGIBLE:'本轮结果可转入下一轮',NOT_ELIGIBLE:'本轮结果暂不满足下一轮条件',BLOCKED:'下一轮被服务限制'};
const NEXT_TASK_STATE={CREATED:'新任务已创建',PENDING:'等待你确认后创建',NOT_CREATED:'未创建新任务',RUNNING:'下一轮任务进行中',SUCCEEDED:'下一轮任务已完成'};
function bindNextRound(doc,nr){
 const elig=NEXT_ELIGIBILITY[String(nr?.eligibility||'').toUpperCase()]||'下一轮资格未确认';
 const task=NEXT_TASK_STATE[String(nr?.task_creation_state||'').toUpperCase()]||'新任务状态未知';
 const src=typeof nr?.source_result==='string'&&nr.source_result?nr.source_result:'来源结果未接入';
 for(const el of doc.querySelectorAll('.callnext')){setText(el.querySelector('h2'),elig);setText(el.querySelector('p'),'来源结果：'+src+'；'+task)}
}
function bindResults(doc,r){
 const banner=doc.querySelector('.reportbanner div');if(banner)setText(banner,r?.summary||'真实效果数据已接入；仅展示服务返回的可比结果。');
 const scopeText=r?.scope_label||(typeof r?.comparison_scope==='string'&&r.comparison_scope?r.comparison_scope+(Number.isInteger(r.sample_size)&&r.sample_size>0?' · 样本 '+r.sample_size+' 条':''):null);
 for(const el of doc.querySelectorAll('.chartnote'))setText(el,scopeText||'真实结果范围来自服务端');
}

export function applyGeoRuntimeView(document,runtime){
 const v=buildGeoView(runtime),connected=v.verified;
 setText(document.querySelector('.livebadge'),connected?'真实服务':'真实服务未核实');
 const bar=document.querySelector('.demobar span');setText(bar,connected?'真实服务 · 仅展示已核实数据':v.notice);if(bar)bar.title=v.noGuarantee;
 const side=document.querySelector('.sideplan');
 if(side){
  setText(side.querySelector('span'),v.usage?.plan||'套餐未接入');
  setText(side.querySelector('b'),connected?'GEO 服务已核实':v.notice);
  if(connected){const u=v.usage;if(u&&u.used!==null&&u.quota!==null)setText(side.querySelector('small'),'我的观察用量 '+u.used+' / '+u.quota+(u.source?' · 来源 '+u.source:''));else if(u&&u.remaining!==null&&u.quota!==null)setText(side.querySelector('small'),'我的剩余观察额度 '+u.remaining+' / '+u.quota+(u.source?' · 来源 '+u.source:''));else setText(side.querySelector('small'),'观察用量未接入')}
 else setText(side.querySelector('small'),v.usage&&v.usage.used!==null&&v.usage.quota!==null?'我的观察用量 '+v.usage.used+' / '+v.usage.quota:'观察用量未接入');
  const progress=side.querySelector('.progress i');if(progress)progress.style.width=v.usage&&v.usage.used!==null&&v.usage.quota>0?Math.min(100,Math.max(0,v.usage.used/v.usage.quota*100)).toFixed(1)+'%':'0%';
 }
 setText(document.querySelector('#sidebarbrand'),v.brand?.name||'当前品牌未接入');
 const mini=document.querySelector('.brandmini');if(mini)setText(mini,v.brand?.name?.slice(0,1)||'—');
 const sideUser=document.querySelector('.sideuser');if(sideUser){setText(sideUser.querySelector('span'),v.identity?.display_name?.slice(0,1)||'—');const d=sideUser.querySelector('div');if(d){d.childNodes?.length?d.childNodes[0].textContent=(v.identity?.display_name||'当前账号'):setText(d,v.identity?.display_name||'当前账号')}}
 const avatar=document.querySelector('.useravatar');if(avatar)setText(avatar,v.identity?.display_name?.slice(0,1)||'—');
 const meta=document.querySelector('meta[name="description"]');if(meta)meta.setAttribute('content','玄钧AI新 GEO 品牌增长工作台');
 const bn=document.querySelector('#brandname');
 const setupKey=JSON.stringify([runtime?.mode,runtime?.me?.user_id,runtime?.project?.tenant,
  runtime?.project?.customer,runtime?.project?.id,runtime?.snapshot?.brand?.revision,runtime?.snapshot?.suggested_website]);
 function fillSetup(input,value){
  if(!input||input.dataset?.setupKey===setupKey)return;
  input.value=value;
  if(input.dataset)input.dataset.setupKey=setupKey;
 }
 fillSetup(bn,v.brand?.name||'');
 setText(document.querySelector('.setupgrid .cardhead .tag'),v.brand?.name?'已保存品牌资料':'尚未设置品牌');
 setText(document.querySelector('#brandstatus'),v.brand?.name?'已保存品牌资料':'从品牌设置开始');
 const bu=document.querySelector('#brandurl');
 fillSetup(bu,v.brand?.website??(connected?runtime.snapshot?.suggested_website||'':''));
 if(bu)setText(bu.parentElement?.querySelector('small'),!v.brand&&connected&&runtime.snapshot?.suggested_website
  ?'已带入项目登记的官网，核对后保存即可。':'填写以 https:// 开头的官网地址。');
 if(v.metrics)bindMetrics(document,v.metrics);else maskMetrics(document);
 for(const svg of document.querySelectorAll('.chartplot svg'))if(!v.results)svg.replaceChildren();
 if(v.diagnosis)bindDiagnosis(document,v.diagnosis);else{const l=document.querySelector('#issuelist');if(l)l.textContent='真实诊断数据未接入'}
 if(v.task)bindTask(document,v.task);else{const n=document.querySelector('.nextaction');if(n)n.textContent='真实优化任务未接入'}
 if(v.results)bindResults(document,v.results);else{const b=document.querySelector('.reportbanner div');if(b)b.textContent='真实效果数据未接入';for(const x of document.querySelectorAll('.chartnote'))x.textContent='数据不足；不会使用 V4 演示数字作为真实效果'}
 if(v.versions)bindVersions(document,v.versions);
 if(v.next_round)bindNextRound(document,v.next_round);
 maskUnboundDemo(document,v);
 if(connected&&v.actions.SAVE_BRAND){
  const configured=runtime.snapshot?.sampling?.settings||runtime.snapshot?.sampling?.suggested_settings;
  setText(document.querySelector('.setupgrid .sourcebox'),runtime.snapshot?.diagnosis_start?.reason==='TRIAL_SITE_AND_MANUAL_ONLY'
   ?'仅限玄钧AI新官网。保存后检查网页，支持人工录入回答和来源，不会调用付费模型。'
   :configured?.profile_id
   ?'保存后可先查看本轮问题和预计搜索次数。点击“开始 AI 诊断”才会提交搜索。'
   :'保存后可查看项目可用的 AI 方案，也可以手动记录回答和来源。');
  if(!v.diagnosis)setText(document.querySelector('#issuelist'),v.notice);
 }
 document.body?.removeAttribute('data-geo-loading');
 if(runtime?.mode!=='LOADING')document.getElementById?.('geo-runtime-guard')?.remove?.();
 return v;
}

function canAction(runtime,type){if(runtime?.mode!=='CONNECTED'||typeof runtime.service?.command!=='function')return false;const v=buildGeoView(runtime);if(v.actions[type]!==true)return false;return ['OWNER','EDITOR'].includes(runtime.state?.role)}
function renderPublicSearch(document,section,report){
 if(report?.kind!=='PUBLIC_SEARCH'||report.host!=='xuanjunai.xin'||!report.rows?.length)return;
 function add(parent,tag,content){
  const el=document.createElement(tag);
  if(content!==undefined)el.textContent=content;
  parent.append(el);
  return el;
 }
 const box=add(section,'section');
 box.id='geo-public-search';
 add(box,'h3','公开搜索复测');
 const stamp=part=>new Date(part.at*1000).toLocaleString('zh-CN',{
  timeZone:'Asia/Shanghai',month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit',hour12:false});
 const count=field=>report.rows.reduce((sum,row)=>sum+row[field],0);
 add(box,'p',stamp(report.before)+' 与 '+stamp(report.after)+'（北京时间） · 同题 '+report.rows.length+' 道');
 add(box,'p','前后两轮分别查看 '+count('before')+' 条和 '+count('after')+' 条搜索结果。这里只统计搜索结果链接，AI 回答引用需另行核对。');
 const hits=report.rows.filter(row=>row.new_host).length;
 add(box,'strong','本轮有 '+hits+' 道题找到官网，'+report.rows.filter(row=>row.new_page).length+' 道题找到指定页面。');
 if(!hits)add(box,'p','下一步先核对搜索引擎是否抓取并收录了指定页面，暂时无法从样本判断原因。');
 for(const [id,title] of [['brand','品牌'],['category','品类'],['product','产品']]){
  const rows=report.rows.filter(row=>row.group===id);
  if(!rows.length)continue;
  const group=add(box,'details');
  add(group,'summary',title+'问题 · '+rows.length+' 道');
  const label=(site,page)=>page?'找到指定页':site?'找到官网其他页':'未见官网';
  for(const row of rows){
   if(!/^\/(zh-cn|en)\/(projects|about|capabilities)\/[a-z0-9/-]+$/.test(row.path))continue;
   const item=add(group,'article');
   add(item,'h4',row.prompt);
   add(item,'p','上轮 '+row.before+' 条，'+label(row.old_host,row.old_page)+'。本轮 '+row.after+' 条，'+label(row.new_host,row.new_page)+'。');
   const link=add(item,'a','核对指定页面 ↗');
   link.href='https://xuanjunai.xin'+row.path;
   link.target='_blank';link.rel='noopener noreferrer';
  }
 }
}

function hydrateBrandStart(window,document,getRuntime,refresh){
 const existing=document.querySelector('#geo-brand-start');
 const r=getRuntime();
 const active=document.querySelector('#nav button.active')?.textContent?.trim()||'';
 const diagnosis=Boolean(document.querySelector('#issuelist'));
 const anchor=diagnosis||/总览/.test(active)?document.querySelector('.pagetop'):null;
 if(!anchor||!canAction(r,'SAVE_BRAND')){
  existing?.remove();
  return;
 }
 const brand=r.snapshot?.brand;
 const reason=r.snapshot?.diagnosis_start?.reason;
 const run=r.snapshot?.diagnosis_run;
 const check=r.snapshot?.site_check;
 const suggested=!brand&&r.snapshot?.suggested_website;
 const sampling=r.snapshot?.sampling;
 const readiness=r.snapshot?.diagnosis_start;
 const key=JSON.stringify([r.me?.user_id,r.project.tenant,r.project.id,r.project.customer,brand?.revision,suggested,
  readiness,sampling?.revision,sampling?.profiles,sampling?.suggested_settings,sampling?.question_sets,run?.run_id,run?.state,check,
  r.snapshot?.public_search?.before?.source_sha256,r.snapshot?.public_search?.after?.source_sha256]);
 if(existing?.dataset.scope===key)return;
 existing?.remove();
 const card=document.createElement('section');
 card.id='geo-brand-start';
 card.className='card section';
 card.dataset.scope=key;
 const heading=document.createElement('h2');
 heading.textContent=suggested?'输入品牌名称，核对项目官网':'从你的品牌和官网开始';
 const form=document.createElement('form');
 const valuesFor=[
  ['name','品牌名称','text',150,brand?.name||''],
  ['website','品牌官网','url',2000,brand?.website||suggested||''],
 ];
 for(const [name,label,type,maxLength,value] of valuesFor){
  const field=document.createElement('label');
  const input=document.createElement('input');
  input.name=name;
  input.type=type;
  input.maxLength=maxLength;
  input.required=true;
  input.value=value;
  field.append(label+' ',input);
  form.append(field);
 }
 const save=document.createElement('button');
 save.type='submit';
 save.textContent='保存品牌资料';
 const start=document.createElement('button');
 start.type='button';
 start.textContent='开始 AI 诊断';
 start.disabled=!canAction(r,'REFRESH_DIAGNOSIS')||r.snapshot?.diagnosis_start?.status!=='READY';
 const note=document.createElement('p');
 note.textContent={
  BRAND_WEBSITE_REQUIRED:'先保存品牌名和官网，就可以确认下一步。',
  TRIAL_SITE_AND_MANUAL_ONLY:'官网首案试用支持网页检查和人工观察，未启用付费模型。',
  SAMPLING_SCOPE_REQUIRED:'品牌资料已保存。下一步确认题库、语言和市场。',
  SAMPLING_PROFILE_RETIRED:'原搜索方案已撤回。请在采样设置里选择当前可用方案。',
  SEARCH_PROFILE_REQUIRED:'当前项目未选择搜索方案；可保存采样范围或录入人工观察。',
  QUESTION_SET_NOT_REGISTERED:'题库版本尚未登记，待负责人核对后即可继续准备诊断。',
  GEO_QUOTA_EXHAUSTED:'项目搜索额度已用完，请在账户中核对权益。',
  SEARCH_EXECUTOR_NOT_CONNECTED:'采样范围已准备，自动搜索服务尚未接通。',
  GEO_SEARCH_RUN_ACTIVE:'已有诊断任务等待执行或回执。请核对原运行号。',
  GEO_QUESTION_SET_CONTENT_MISMATCH:'执行器读取的题库与登记版本不一致，请核对题库。',
  GEO_SEARCH_QUESTION_BRAND_WEBSITE_MISMATCH:'题库登记的官网与当前项目不一致，请选用该品牌的题库。',
  GEO_QUESTION_SET_CONTENT_UNAVAILABLE:'执行器暂时读不到题库，请联系项目负责人。',
  GEO_SEARCH_RUNTIME_SCOPE:'搜索方案、题库或地区尚未在执行器开通。',
  GEO_SEARCH_RUNTIME_PROFILE:'该项目的搜索方案尚未在执行器开通。',
  GEO_SEARCH_BUDGET_EXHAUSTED:'本轮所需的搜索次数超过已批准额度。',
  GEO_SEARCH_RUN_OUTCOME_UNKNOWN:'上一轮有请求结果待核对，已收到的回答仍可查看。',
  GEO_SEARCH_QUESTION_BUDGET:'所选语言的题量超出本方案支持范围，或没有对应题目。',
 }[reason]||(reason?'当前不能启动 AI 诊断，请核对项目与搜索方案。':'启动时会锁定当前品牌和题库范围。');
 const planned=r.snapshot?.diagnosis_start?.requested_calls;
 if(Number.isInteger(planned))note.append(' 本轮计划搜索 '+planned+' 次。');
 if(run)note.append(' 运行号 '+run.run_id);
 const status=document.createElement('p');
 status.setAttribute('role','status');
 save.className='secondary';
 start.className='primary';
 if(diagnosis){
  heading.textContent=brand?.name||'请先保存品牌资料';
  form.replaceChildren();
  const edit=document.createElement('button');
  edit.type='button';
  edit.textContent='品牌设置';
  edit.addEventListener('click',()=>window.go('setup'));
  form.append(edit);
  document.querySelectorAll('.pagetop button').forEach(button=>{
   if(button.textContent.trim()==='刷新诊断')button.hidden=true;
  });
 }else{
  form.append(save);
 }
 const settings=sampling?.settings||sampling?.suggested_settings;
 if(settings&&readiness?.status==='READY'&&Array.isArray(readiness.questions)){
  const preview=document.createElement('details');
  preview.className='geo-query-preview';
  const title=document.createElement('summary');
  const lang={'zh-CN':'简体中文',en:'英语'}[settings.language]||settings.language;
  const market=settings.market==='not fixed'?'不限地区':settings.market;
  const profile=sampling.profiles?.find(p=>p.id===settings.profile_id)?.label;
  title.textContent='查看本轮问题（'+readiness.questions.length+'）';
  const scope=document.createElement('p');
  scope.textContent=[profile,lang,market].filter(Boolean).join(' · ');
  const list=document.createElement('ol');
  for(const prompt of readiness.questions||[]){
   const li=document.createElement('li');
   li.textContent=prompt;
   list.append(li);
  }
  preview.append(title,scope,list);
  if(list.childElementCount)form.append(preview);
 }
 form.append(note,start,status);
 let launching=false;
 function syncDraft(){
  const dirty=!diagnosis&&brand&&valuesFor.some(([name,,,,value])=>form.elements[name].value.trim()!==value);
  const pending=document.querySelector('#geo-sampling-settings')?.dataset.dirty==='true';
  const message=dirty?'品牌资料有修改，请先保存。':pending?'AI 采样设置有修改，请先保存。':'';
  start.disabled=launching||Boolean(message)||save.disabled||!canAction(r,'REFRESH_DIAGNOSIS')||readiness?.status!=='READY';
  if(message||status.dataset.draft==='true'){
   status.textContent=message;
   status.dataset.draft=String(Boolean(message));
  }
  return !message;
 }
 form.addEventListener('input',syncDraft);
 card.addEventListener('geo-settings-change',syncDraft);
 card.append(heading,form);
 if(check){
  const result=document.createElement('p');
  result.setAttribute('role','status');
  const labels={SELF:'规范地址指向本页',OTHER:'规范地址指向其他页面',MULTIPLE:'存在多个规范地址',MISSING:'缺少规范地址'};
  if(check.state==='READY'){
   const checks=['官网检查', 'HTTP '+check.http_status];
   if(typeof check.readable==='boolean'){
    checks.push(check.readable?'正文可读':'未检测到正文',labels[check.canonical],
                check.noindex?'页面声明禁止索引':'未发现禁止索引指令');
   }else checks.push('未取得可检查的 HTML 正文');
   result.textContent=checks.join(' · ');
  }else{
   result.textContent=check.state==='FAILED'?'官网检查未完成，请核对网址后重新保存。':'官网检查进行中';
  }
  card.append(result);
  if(['QUEUED','RUNNING'].includes(check.state)){
   const reload=document.createElement('button');
   reload.type='button';
   reload.textContent='刷新官网检查';
   reload.addEventListener('click',()=>refresh());
   card.append(reload);
  }
 }
 if(diagnosis&&reason==='TRIAL_SITE_AND_MANUAL_ONLY')renderPublicSearch(document,card,r.snapshot?.public_search);
 anchor.insertAdjacentElement('afterend',card);
 start.addEventListener('click',async()=>{
  const current=getRuntime();
  if(start.disabled||!syncDraft()||!canAction(current,'REFRESH_DIAGNOSIS')||current.me?.user_id!==r.me?.user_id
   ||current.project.id!==r.project.id||current.project.tenant!==r.project.tenant
   ||current.project.customer!==r.project.customer)return;
  launching=true;
  start.disabled=true;
  status.textContent='正在提交本轮诊断。';
  try{
   const receipt=await current.service.command({
    type:'REFRESH_DIAGNOSIS',project_id:r.project.id,tenant_id:r.project.tenant,
    form:{brand_revision:r.snapshot.brand.revision,sampling_revision:r.snapshot.sampling.revision},
   },{actorId:r.me?.user_id});
   status.textContent=receipt.method==='SEARCH_RUN'?'本轮已排队。':'收到回执，请核对运行状态。';
   await refresh();
  }catch(error){
   status.textContent=error?.uncertain?'提交结果待查，正在查询原操作号。':'未能启动诊断，请核对项目状态。';
   await refresh();
   launching=Boolean(error?.uncertain);
   if(card.isConnected)syncDraft();
  }
 });
 form.addEventListener('submit',async event=>{
  event.preventDefault();
  const current=getRuntime();
  if(save.disabled||!canAction(current,'SAVE_BRAND')||current.me?.user_id!==r.me?.user_id
   ||current.project.id!==r.project.id||current.project.tenant!==r.project.tenant
   ||current.project.customer!==r.project.customer)return;
  save.disabled=true;
  start.disabled=true;
  const values=new window.FormData(form);
  status.textContent='正在保存品牌资料。';
  try{
   const reply=await current.service.command({
    type:'SAVE_BRAND',project_id:r.project.id,tenant_id:r.project.tenant,
    form:{name:values.get('name').trim(),website:values.get('website').trim()},
   },{actorId:r.me?.user_id});
   const next=await refresh();
   if(next?.me?.user_id===r.me?.user_id&&next.project?.id===r.project.id
    &&next.project.tenant===r.project.tenant&&next.project.customer===r.project.customer){
    const persisted=next.snapshot?.brand?.revision===reply.revision;
    setText(document.querySelector('#geo-brand-start [role="status"]'),persisted
     ?'品牌资料已保存。':'收到保存回执，请刷新核对品牌资料。');
   }
  }catch(error){
   status.textContent=error?.uncertain?'保存结果待查，请刷新项目状态。'
    :'品牌资料未保存，请核对官网地址和项目权限。';
  }finally{save.disabled=false;if(card.isConnected)syncDraft()}
 });
}

function hydrateSampling(window,document,getRuntime,refresh){
 const r=getRuntime();
 const current=r?.snapshot?.sampling;
 const active=document.querySelector('#nav button.active')?.textContent?.trim()||'';
 const anchor=document.querySelector('#issuelist')||(/总览/.test(active)?document.querySelector('.pagetop'):null);
 const existing=document.querySelector('#geo-sampling-settings');
 if(!anchor||!current||!canAction(r,'SAVE_SAMPLING')){
  existing?.remove();
  return;
 }
 const readiness=r.snapshot.diagnosis_start;
 const key=JSON.stringify([r.me?.user_id,r.project.tenant,r.project.id,current.revision,current.profiles,current.suggested_settings,current.question_sets,readiness]);
 if(existing?.dataset.scope===key)return;
 const wasOpen=existing?.open;
 existing?.remove();
 const panel=document.createElement('details');
 panel.id='geo-sampling-settings';
 panel.dataset.scope=key;
 panel.open=Boolean(wasOpen);
 const summary=document.createElement('summary');
 summary.textContent='AI 采样设置';
 const note=document.createElement('p');
 const reasons={
  GEO_SEARCH_RUN_ACTIVE:'正在处理上一轮。修改设置只影响后续采样。',
  SEARCH_EXECUTOR_NOT_CONNECTED:'自动搜索尚未接通。可以先保存范围，并继续录入人工观察。',
  SAMPLING_PROFILE_RETIRED:'原搜索方案已撤回，请选择可用方案。',
  QUESTION_SET_NOT_REGISTERED:'原题库未登记，请核对项目可用题库。',
  GEO_SEARCH_BUDGET_EXHAUSTED:'本轮所需的搜索次数超过剩余额度。'
 };
 note.textContent=readiness?.status==='READY'
  ?'当前设置可用，计划搜索 '+readiness.requested_calls+' 次。'
  :reasons[readiness?.reason]||'保存设置后，系统会核对题库和可用额度。';
 const form=document.createElement('form');
 const settings=current.settings||current.suggested_settings;
 const profile=document.createElement('select');
 profile.name='profile_id';
 profile.add(new window.Option('暂不选择搜索方案',''));
 for(const item of current.profiles||[])profile.add(new window.Option(item.label,item.id));
 profile.value=(current.profiles||[]).some(item=>item.id===settings?.profile_id)?settings.profile_id:'';
 function row(label,control){
  const field=document.createElement('label');
  field.append(label+' ',control);
  form.append(field,document.createElement('br'));
 }
 row('平台搜索方案',profile);
 for(const [name,label,length,placeholder] of [
  ['language','语言',35,'例如 zh-CN'],['market','市场',100,'例如中国大陆'],
  ['question_set','题库版本',128,'填写已登记的题库版本'],
 ]){
  if(name==='question_set'&&current.question_sets?.length){
   const select=document.createElement('select');
   select.name=name;
   select.required=true;
   select.add(new window.Option('选择题库',''));
   for(const bank of current.question_sets)select.add(new window.Option(bank.label,bank.id));
   const saved=settings?.question_set;
   select.value=current.question_sets.some(bank=>bank.id===saved)?saved:'';
   if(!saved&&current.question_sets.length===1)select.selectedIndex=1;
   row('采样题库',select);
   continue;
  }
  const input=document.createElement('input');
  input.name=name;
  input.required=true;
  input.maxLength=length;
  input.placeholder=placeholder;
  input.value=settings?.[name]||'';
  row(label,input);
 }
 const submit=document.createElement('button');
 submit.type='submit';
 submit.textContent='保存采样设置';
 const status=document.createElement('p');
 status.setAttribute('role','status');
 form.append(submit,status);
 panel.append(summary,note,form);
 (document.querySelector('#geo-brand-start')||anchor).insertAdjacentElement('afterend',panel);
 const initial=new window.URLSearchParams(new window.FormData(form)).toString();
 function updateDirty(){
  panel.dataset.dirty=String(initial!==new window.URLSearchParams(new window.FormData(form)).toString());
  document.querySelector('#geo-brand-start')?.dispatchEvent(new window.Event('geo-settings-change'));
 }
 form.addEventListener('input',updateDirty);
 form.addEventListener('change',updateDirty);
 updateDirty();
 form.addEventListener('submit',async event=>{
  event.preventDefault();
  const latest=getRuntime();
  if(submit.disabled||!canAction(latest,'SAVE_SAMPLING')||latest.me?.user_id!==r.me?.user_id
   ||latest.project.id!==r.project.id||latest.project.tenant!==r.project.tenant
   ||latest.project.customer!==r.project.customer)return;
  const values=new window.FormData(form);
  const settings={profile_id:values.get('profile_id')||null,
   language:values.get('language').trim(),market:values.get('market').trim(),
   question_set:values.get('question_set').trim()};
  submit.disabled=true;
  status.textContent='正在保存采样设置。';
  function showReceipt(fresh,receipt){
   if(fresh?.me?.user_id!==r.me?.user_id||fresh?.project?.id!==r.project.id
    ||fresh.project.tenant!==r.project.tenant||fresh.project.customer!==r.project.customer)return;
   const target=document.querySelector('#geo-sampling-settings [role="status"]');
   const snapshot=fresh.snapshot?.sampling;
   if(receipt?.method!=='SAMPLING'||!Number.isInteger(receipt.revision)){
    setText(target,'保存结果待查，请刷新项目状态。');
    return;
   }
   const matches=snapshot?.revision===receipt.revision
    &&Object.entries(settings).every(([field,value])=>snapshot.settings?.[field]===value);
   setText(target,matches?'采样设置已保存。':'已找到本次回执；当前配置有变化，请核对后再保存。');
  }
  try{
   const receipt=await latest.service.command({
    type:'SAVE_SAMPLING',project_id:r.project.id,tenant_id:r.project.tenant,
    form:{expected_revision:current.revision,...settings},
   },{actorId:r.me?.user_id});
   showReceipt(await refresh(),receipt);
  }catch(error){
   if(error?.uncertain){
    status.textContent='保存结果待查，正在按原操作号核对。';
    const fresh=await refresh();
    showReceipt(fresh,fresh?.snapshot?.recovered_command);
   }else{
    status.textContent=error?.status===409?'项目配置已变化，请重新打开后再保存。'
     :'设置未保存，请核对题库、市场和项目权限。';
   }
  }finally{submit.disabled=false}
 });
}

function hydrateSearchComparison(window,document,getRuntime){
 const r=getRuntime(),run=r?.snapshot?.diagnosis_run;
 const active=document.querySelector('#nav button.active')?.textContent?.trim()||'';
 const anchor=/效果/.test(active)?document.querySelector('.pagetop'):null;
 const existing=document.querySelector('#geo-search-comparison');
 if(!anchor||!run||typeof r.service?.compareSearch!=='function'){
  existing?.remove();
  return;
 }
 const key=JSON.stringify([r.me?.user_id,r.project.tenant,r.project.id,run.run_id]);
 if(existing?.dataset.scope===key)return;
 existing?.remove();
 const card=document.createElement('section');
 card.id='geo-search-comparison';
 card.className='card section';
 card.dataset.scope=key;
 const title=document.createElement('h2');
 title.textContent='两轮同题答复对照';
 const form=document.createElement('form');
 const advanced=document.createElement('details');
 const options=document.createElement('summary');
 options.textContent='指定历史运行号';
 advanced.append(options);
 for(const [name,label,value] of [['before_run_id','前一轮运行号',''],['after_run_id','后一轮运行号',run.run_id]]){
  const field=document.createElement('label'),input=document.createElement('input');
  input.name=name;
  input.required=name==='after_run_id';
  if(name==='before_run_id')input.placeholder='自动匹配上一轮';
  input.pattern='geo_[a-f0-9]{32}';
  input.value=value;
  field.append(label+' ',input);
  advanced.append(field,document.createElement('br'));
 }
 const submit=document.createElement('button'),status=document.createElement('p');
 submit.type='submit';
 submit.textContent='对比上一轮';
 submit.className='primary';
 status.setAttribute('role','status');
 form.append(advanced,submit,status);
 const evidence=document.createElement('div');
 evidence.className='geo-paired-evidence';
 card.append(title,form,evidence);
 anchor.insertAdjacentElement('afterend',card);
 form.addEventListener('submit',async event=>{
  event.preventDefault();
  if(submit.disabled)return;
  evidence.replaceChildren();
  const fields=new window.FormData(form);
  submit.disabled=true;
  status.textContent='正在比较同一范围的问题。';
  try{
   const result=await r.service.compareSearch({project_id:r.project.id,tenant_id:r.project.tenant,
    customer_id:r.project.customer||null,before_run_id:fields.get('before_run_id')||null,after_run_id:fields.get('after_run_id')});
   const current=getRuntime();
   if(!card.isConnected||current?.me?.user_id!==r.me?.user_id||current?.project?.id!==r.project.id
    ||current.project.tenant!==r.project.tenant||current.project.customer!==r.project.customer)return;
   if(result.status==='NO_BASELINE'){
    status.textContent='尚无可对比的两轮记录。请完成同一品牌、题库和搜索设置的两次采样。';
    return;
   }
   status.textContent=result.status==='READY'
    ?'可比 '+result.paired_questions+' / '+result.planned_questions+' 题。前一轮有 '+result.before_same_host
     +' 题出现官网同域引用，后一轮有 '+result.after_same_host+' 题。'
     +(result.targeted_questions?'其中 '+result.targeted_questions+' 题指定了事实页，前后两轮分别有 '
       +result.before_target_page+' 题和 '+result.after_target_page+' 题引用该页。':'')
     +(result.public_release?'两轮之间已核验发布回执 '+result.public_release.release_id+'。'
       :'这两轮尚未绑定同一笔正式发布回执。')+' 引用正文与发布影响待核。'
    :'两轮没有同时具备有效搜索回执的同题样本。';
   if(result.status!=='READY'||!result.paired_question_ids?.length)return;
   const select=document.createElement('select');
   select.setAttribute('aria-label','可比题号');
   for(const id of result.paired_question_ids)select.add(new window.Option(id,id));
   const read=document.createElement('button');
   read.type='button';
   read.textContent='查看两轮原回答';
   const answers=document.createElement('div');
   answers.setAttribute('aria-live','polite');
   evidence.append(select,read,answers);
   select.addEventListener('change',()=>answers.replaceChildren());
   read.addEventListener('click',async()=>{
    const qid=select.value;
    read.disabled=true;
    answers.textContent='正在读取两轮证据…';
    try{
     const pair=await Promise.all([result.before_run_id,result.after_run_id].map(run_id=>
      r.service.searchReceipt({project_id:r.project.id,tenant_id:r.project.tenant,
       customer_id:r.project.customer||null,run_id,question_id:qid})));
     if(!answers.isConnected||select.value!==qid||getRuntime()!==current)return;
     answers.replaceChildren();
     const question=document.createElement('h3');
     question.textContent=pair[0].question;
     answers.append(question);
     pair.forEach((receipt,index)=>{
      const group=document.createElement('section');
      const heading=document.createElement('h4');
      heading.textContent=index===0?'前一轮':'后一轮';
      group.append(heading);
      group.style.overflowWrap='anywhere';
      for(const part of receipt.answers){
       const text=document.createElement('p');
       text.style.whiteSpace='pre-wrap';
       text.textContent=part.text;
       group.append(text);
       for(const citation of part.annotations||[]){
        if(citation.type!=='url_citation')continue;
        let url;
        try{url=new window.URL(citation.url)}catch{continue}
        if(!['http:','https:'].includes(url.protocol)||url.username||url.password)continue;
        const link=document.createElement('a');
        link.href=url.href;
        link.target='_blank';
        link.rel='noopener noreferrer';
        link.textContent=citation.title||url.href;
        group.append(link,document.createElement('br'));
       }
      }
      answers.append(group);
     });
    }catch{
     if(select.value===qid)answers.textContent='无法读取两轮回答，请核对项目访问权限。';
    }finally{read.disabled=false}
   });
  }catch(error){
   status.textContent=error?.status===409?'两轮尚未完成或采样条件不同，暂无法比较。'
    :'无法读取对应轮次，请核对运行号和项目权限。';
  }finally{submit.disabled=false}
 });
}

function hydrateOptimizationReview(window,document,runtime,refresh){
 const target=document.querySelector('#geo-review-items');
 if(!target)return;
 const items=runtime.snapshot?.optimization_review||[];
 const fallback=target.nextElementSibling;
 if(fallback)fallback.hidden=items.length>0;
 target.replaceChildren();
 if(runtime.snapshot?.draft_blocked&&items.some(item=>item.public_fact&&!item.draft_state)){
  const reason=document.createElement('p');
  reason.setAttribute('role','status');
  reason.textContent=runtime.snapshot.draft_blocked==='BUDGET'
   ?'本轮可用调用次数已用完。仍可查看原回答和官网原文。'
   :'本轮使用的 AI 方案暂不可用。请核对项目的采样设置。';
  target.append(reason);
 }
 for(const item of items){
  const row=document.createElement('article');
  const heading=document.createElement('h3');
  const guidance=document.createElement('p');
  const read=document.createElement('button');
  heading.textContent=item.question;
  guidance.textContent=item.target_cited===true
   ?'回答引用了指定事实页。请核对原文是否支持回答。'
   :item.target_cited===false&&item.source_review==='OFFICIAL_HOST_REVIEW'
   ?'回答引用了官网其他页面。请检查指定事实页能否直接回答问题，以及相关页面是否链接到它。'
   :item.source_review==='OFFICIAL_HOST_REVIEW'
   ?'回答提到了官网链接。核对引用段落能否支持回答，再判断是否需要改稿。'
   :'回答缺少官网引用。检查对应的公开页面是否直接回答了这个问题。';
  read.type='button';
  read.textContent='查看回答和来源';
  read.addEventListener('click',()=>{
   window.go('diagnosis');
   window.requestAnimationFrame(()=>{
    const panel=document.querySelector('#geo-search-receipts');
    if(!panel||panel.dataset.run!==runtime.snapshot.diagnosis_run.run_id)return;
    const question=panel.querySelector('select');
    question.value=item.question_id;
    if(question.value!==item.question_id)return;
    panel.open=true;
    panel.querySelector('[data-read-answer]').click();
    panel.scrollIntoView({block:'center'});
   });
  });
  row.append(heading,guidance);
  if(item.public_fact){
   const fact=document.createElement('blockquote');
   fact.textContent=item.public_fact.text;
   const source=document.createElement('a');
   source.href=item.public_fact.url;
   source.textContent='核对官网原文';
   source.target='_blank';
   source.rel='noopener noreferrer';
   row.append(fact,source);
  }
  row.append(read);
  if(item.draft_state==='READY'){
   const title=document.createElement('h4');
   title.textContent='AI 改稿 · 待核对';
   const draft=document.createElement('p');
   draft.textContent=item.draft_text;
   row.append(title,draft);
   const reviewStatus=document.createElement('p');
   reviewStatus.setAttribute('role','status');
   if(item.case_id){
    title.textContent='AI 改稿 · 已送审';
    reviewStatus.textContent='改动单号 '+item.case_id;
   }else if(item.review_target_available&&canAction(runtime,'SUBMIT_DRAFT')){
    const submit=document.createElement('button');
    submit.type='button';
    submit.className='primary';
    submit.textContent='确认此稿并送审';
    submit.addEventListener('click',async()=>{
     if(submit.disabled||!submit.isConnected)return;
     submit.disabled=true;
     try{
      await runtime.service.command({type:'SUBMIT_DRAFT',project_id:runtime.project.id,
       tenant_id:runtime.project.tenant,form:{run_id:runtime.snapshot.diagnosis_run.run_id,
        question_id:item.question_id,draft_sha256:item.draft_sha256,
        review_target_sha256:item.review_target_sha256}},{actorId:runtime.me.user_id});
      await refresh();
     }catch(error){
      reviewStatus.textContent=error?.uncertain?'送审结果待核对，请刷新页面。':'请刷新并核对送审版本和项目权限。';
     }
    });
    row.append(submit);
   }else{
    reviewStatus.textContent=item.review_target_available?'等待项目负责人送审':'等待官网送审版本';
   }
   row.append(reviewStatus);
  }else if(item.public_fact&&(item.draft_state||canAction(runtime,'GENERATE_DRAFT'))){
   const generate=document.createElement('button');
   generate.type='button';
   generate.className='primary';
   generate.textContent=item.draft_state?'刷新改稿状态':'生成 AI 改稿';
   const status=document.createElement('p');
   status.setAttribute('role','status');
   status.textContent={QUEUED:'改稿已排队',RUNNING:'正在生成改稿',UNKNOWN:'生成结果待核对',
    STOPPED_AUTHORITY:'项目授权或资料已变化'}[item.draft_state]||'生成草稿将使用一次模型调用。';
   generate.addEventListener('click',async()=>{
    if(generate.disabled||!generate.isConnected)return;
    generate.disabled=true;
    try{
     if(!item.draft_state){
      await runtime.service.command({type:'GENERATE_DRAFT',project_id:runtime.project.id,
       tenant_id:runtime.project.tenant,form:{run_id:runtime.snapshot.diagnosis_run.run_id,
       question_id:item.question_id}},{actorId:runtime.me.user_id});
     }
     await refresh();
    }catch(error){
     status.textContent=error?.uncertain?'结果待查，请刷新页面。':'无法生成改稿，请核对项目权限和额度。';
     generate.disabled=Boolean(error?.uncertain);
    }
   });
   row.append(generate,status);
  }
  target.append(row);
 }
}

function hydrateSearchReceipts(window,document,getRuntime,refresh){
 const anchor=document.querySelector('#issuelist');
 const r=getRuntime(),run=r?.snapshot?.diagnosis_run;
 const existing=document.querySelector('#geo-search-receipts');
 if(!anchor||!run||typeof r.service?.searchReceipt!=='function'){
  existing?.remove();
  return;
 }
 const key=JSON.stringify([r.me?.user_id,r.project.tenant,r.project.id,run.run_id,run.state,run.question_ids]);
 if(existing?.dataset.scope===key)return;
 const wasOpen=Boolean(existing?.open);
 existing?.remove();
 const panel=document.createElement('details');
 panel.id='geo-search-receipts';
 panel.dataset.run=run.run_id;
 panel.dataset.scope=key;
 panel.open=wasOpen;
 const summary=document.createElement('summary');
 summary.textContent='AI 搜索逐题回执';
 const stateLabel={QUEUED:'等待执行',RUNNING:'正在搜索',COMPLETED:'搜索回执已齐',
  PARTIAL:'部分题目证据不足',STOPPED_AUTHORITY:'权限变化，已停止',UNKNOWN:'有请求结果待查'};
 const description=document.createElement('p');
 const progress=Number.isInteger(run.planned_questions)?' · 已收到 '+run.receipts+' / '+run.planned_questions+' 道题的回执':'';
 const reconciliation=run.reconciliation_question_id?' · 待核对题号 '+run.reconciliation_question_id:'';
 description.textContent=(stateLabel[run.state]||'运行状态待查')+progress+reconciliation+' · '+run.run_id;
 const reload=document.createElement('button');
 reload.type='button';
 reload.textContent='刷新运行状态';
 reload.addEventListener('click',()=>refresh());
 const select=document.createElement('select'),label=document.createElement('label');
 label.append('题号 ',select);
 for(const id of run.question_ids||[])select.add(new window.Option(id,id));
 label.hidden=!select.options.length;
 const read=document.createElement('button');
 read.type='button';
 read.textContent='查看本题原回答';
 read.dataset.readAnswer='true';
 read.hidden=!select.options.length;
 const status=document.createElement('p'),body=document.createElement('pre'),links=document.createElement('ul');
 const guidance=document.createElement('p');
 status.setAttribute('role','status');
 body.style.whiteSpace='pre-wrap';
 body.style.overflowWrap='anywhere';
 links.setAttribute('aria-label','本题原始来源');
 panel.append(summary,description,reload,label,read,status,guidance,body,links);
 anchor.insertAdjacentElement('afterend',panel);
 read.addEventListener('click',async()=>{
  const id=select.value;
  if(!id||read.disabled)return;
  read.disabled=true;
  status.textContent='正在读取本题结果。';
  guidance.textContent='';
  body.textContent='';
  links.replaceChildren();
  try{
   const answer=await r.service.searchReceipt({project_id:r.project.id,tenant_id:r.project.tenant,
    customer_id:r.project.customer||null,run_id:run.run_id,question_id:id});
   const current=getRuntime();
   if(!panel.isConnected||current?.me?.user_id!==r.me?.user_id||current.project?.id!==r.project.id
    ||current.project.tenant!==r.project.tenant||current.project.customer!==r.project.customer
    ||select.value!==id)return;
   const parts=Array.isArray(answer.answers)?answer.answers:[];
   body.textContent=[answer.question,...parts.map(part=>part.text)].filter(Boolean).join('\n\n');
   status.textContent=answer.provider_state==='completed'&&parts.length
    ?'已读取本题原回答。':'回执已读取，本题没有完整回答。';
   guidance.textContent={
    OFFICIAL_HOST_REVIEW:'下一步：打开官网引用，核对原文是否支持回答。',
    NO_OFFICIAL_HOST_CITATION:'下一步：核对这道题对应的官网事实页是否公开、可读，并覆盖用户实际问题。',
    SEARCH_EVIDENCE_INCOMPLETE:'下一步：先核对搜索状态，本题暂不参与效果比较。',
    REGISTERED_HOST_UNAVAILABLE:'下一步：核对本轮登记的官网域名，再判断引用。',
   }[answer.source_review]||'';
   const seen=new Set();
   for(const part of parts)for(const annotation of part.annotations||[]){
    if(annotation.type!=='url_citation'||typeof annotation.url!=='string'||seen.has(annotation.url))continue;
    let url;
    try{url=new window.URL(annotation.url)}catch{continue}
    if(!['http:','https:'].includes(url.protocol)||url.username||url.password)continue;
    seen.add(annotation.url);
    const row=document.createElement('li'),link=document.createElement('a');
    link.href=url.href;
    link.textContent=annotation.title||url.href;
    link.target='_blank';
    link.rel='noopener noreferrer';
    row.append(link);
    links.append(row);
   }
  }catch(error){
   status.textContent=error?.status===403?'无权查看本题回执。':'未能读取本题回执，请刷新运行状态。';
  }finally{read.disabled=false}
 });
}

function hydrateManualEvidence(window,document,getRuntime,refresh){
 const list=document.querySelector('#issuelist');
 if(!list)return;
 let panel=document.querySelector('#geo-manual-evidence');
 const runtime=getRuntime();
 if(!canAction(runtime,'IMPORT_OBSERVATION')||typeof runtime.service.observation!=='function'){
  panel?.remove();
  return;
 }
 const scope=JSON.stringify([runtime.me?.user_id,runtime.project.id,runtime.project.tenant,runtime.project.customer]);
 const receipt=runtime.snapshot?.recovered_command||runtime.snapshot?.last_command;
 const receiptId=receipt?.state==='SUCCEEDED'&&receipt.method==='MANUAL'&&/^[a-f0-9]{64}$/.test(receipt.observation_id||'')?receipt.observation_id:null;
 if(panel?.dataset.geoScope===scope){
  if(receiptId&&panel.dataset.lastReceipt!==receiptId){
   panel.dataset.lastReceipt=receiptId;
   panel.querySelector('#geo-observation-id').value=receiptId;
   panel.querySelector('#geo-observation-status').textContent='已找回人工观察回执，可以按观察编号核对。';
  }
  return;
 }
 panel?.remove();
 panel=document.createElement('details');
 panel.id='geo-manual-evidence';
 panel.dataset.geoScope=scope;
 const summary=document.createElement('summary');
 summary.textContent='人工观察证据';
 panel.append(summary);
 const form=document.createElement('form');
 const fields=[
  ['question_id','问题编号',128],['question','原始问题',2000,'textarea'],
  ['question_set','题库版本',128],['entry_point','平台及入口',128],['model','模型',128],
  ['language','语言',35],['region','地区（未固定时如实填写）',100],
  ['source_ref','原始记录编号',128],['observed_at','观察时间（UTC，如 2026-12-12T08:00:00Z）',20],
  ['evidence_sha256','原始记录 SHA-256',64],['answer','原始回答',24000,'textarea'],
  ['citations','引用 URL，每行一条',80000,'textarea']
 ];
 for(const [name,title,length,tag='input'] of fields){
  const label=document.createElement('label'),control=document.createElement(tag);
  label.textContent=title+' ';
  control.name=name;
  control.maxLength=length;
  control.required=name!=='citations'&&name!=='answer';
  if(name==='evidence_sha256')control.pattern='[a-f0-9]{64}';
  label.append(control);
  form.append(label,document.createElement('br'));
 }
 const outcome=document.createElement('select'),statusLabel=document.createElement('label');
 outcome.name='status';
 outcome.add(new window.Option('有效回答','ANSWERED'));
 outcome.add(new window.Option('运行失败','FAILED'));
 statusLabel.textContent='观察结果 ';
 statusLabel.append(outcome);
 const online=document.createElement('select'),onlineLabel=document.createElement('label');
 online.name='online';
 online.add(new window.Option('未证实','UNKNOWN'));
 online.add(new window.Option('已确认联网','ONLINE'));
 online.add(new window.Option('已确认离线','OFFLINE'));
 onlineLabel.append('联网状态 ',online);
 const submit=document.createElement('button');
 submit.type='submit';
 submit.textContent='保存人工观察';
 const readForm=document.createElement('form'),readLabel=document.createElement('label');
 const readId=document.createElement('input'),readButton=document.createElement('button');
 readId.id='geo-observation-id';
 readId.required=true;
 readId.maxLength=64;
 readId.pattern='[a-f0-9]{64}';
 readLabel.append('观察编号 ',readId);
 readButton.type='submit';
 readButton.textContent='核对观察证据';
 readForm.append(readLabel,readButton);
 const status=document.createElement('p'),evidence=document.createElement('pre');
 const sources=document.createElement('ul');
 sources.setAttribute('aria-label','原回答引用');
 status.id='geo-observation-status';
 status.setAttribute('role','status');
 if(receiptId){
  panel.dataset.lastReceipt=receiptId;
  readId.value=receiptId;
  status.textContent='已找到人工观察回执，可以按观察编号核对。';
 }
 evidence.style.whiteSpace='pre-wrap';
 evidence.style.overflowWrap='anywhere';
 form.append(statusLabel,onlineLabel,submit);
 panel.append(form,readForm,status,evidence,sources);
 list.insertAdjacentElement('afterend',panel);
 function current(){
  const r=getRuntime();
  return canAction(r,'IMPORT_OBSERVATION')&&r.me?.user_id===runtime.me?.user_id
   &&r.project.id===runtime.project.id&&r.project.tenant===runtime.project.tenant
   &&r.project.customer===runtime.project.customer?r:null;
 }
 function failure(error){
  if(!current())return;
  status.textContent=error?.uncertain?'保存结果待查，请刷新项目状态。系统不会自动重提。'
   :error?.status===401||error?.status===403?'登录或项目权限已失效。'
   :error?.status===404?'当前项目中无法读取此记录。':'操作失败，请检查填写内容或稍后核对。';
 }
 form.addEventListener('submit',async event=>{
  event.preventDefault();
  const r=current();
  if(!r||submit.disabled)return;
  const values=new window.FormData(form);
  const data=Object.fromEntries(fields.map(([name])=>[name,String(values.get(name)).trim()]));
  data.question=String(values.get('question'));
  data.answer=String(values.get('answer'));
  data.online={UNKNOWN:null,ONLINE:true,OFFLINE:false}[online.value];
  data.status=outcome.value;
  data.citations=data.citations.split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
  if(data.status==='ANSWERED'&&!data.answer.trim()||data.status==='FAILED'&&(data.answer||data.citations.length)){
   status.textContent='有效回答须填写原文。运行失败时请清空回答和引用。';
   return;
  }
  submit.disabled=true;
  evidence.textContent='';
  sources.replaceChildren();
  status.textContent='正在保存人工观察。';
  try{
   const receipt=await r.service.command({type:'IMPORT_OBSERVATION',project_id:r.project.id,
    tenant_id:r.project.tenant,form:data},{actorId:r.me?.user_id});
   if(!current())return;
   if(receipt?.method!=='MANUAL'||!/^[a-f0-9]{64}$/.test(receipt?.observation_id||'')){
    status.textContent='回执缺少有效观察编号，请刷新项目状态。';
    return;
   }
   panel.dataset.lastReceipt=receipt.observation_id;
   readId.value=receipt.observation_id;
   status.textContent='人工观察已保存，可以按观察编号核对。';
   form.reset();
  }catch(error){
   failure(error);
   if(error?.uncertain||error?.status===401||error?.status===403)await refresh();
  }finally{submit.disabled=false}
 });
 readForm.addEventListener('submit',async event=>{
  event.preventDefault();
  const r=current();
  if(!r||readButton.disabled)return;
  readButton.disabled=true;
  evidence.textContent='';
  sources.replaceChildren();
  status.textContent='正在核对观察证据。';
  try{
   const record=await r.service.observation({project_id:r.project.id,tenant_id:r.project.tenant,
    customer_id:r.project.customer||null,observation_id:readId.value});
   if(!current())return;
   const e=record.evidence;
   status.textContent='已读取人工观察证据。';
   evidence.textContent=[
    record.recorded_brand?'录入时品牌 '+record.recorded_brand.name+' · '+(record.recorded_brand.website||'未登记官网')
     :'录入时未保留品牌资料，无法判断引用是否来自当时的官网。',
    '问题编号 '+e.question_id,'原始问题 '+e.question,'题库版本 '+e.question_set,
    '平台及入口 '+e.entry_point,'模型 '+e.model,'语言 '+e.language,'地区 '+e.region,
    '联网状态 '+(e.online===true?'已确认联网':e.online===false?'已确认离线':'未证实'),
    '观察时间 '+e.observed_at,
    '原始记录编号 '+e.source_ref,'原始记录 SHA-256 '+e.evidence_sha256,
    '观察结果 '+(e.status==='ANSWERED'?'有效回答':'运行失败'),e.answer
   ].filter(Boolean).join('\n');
   const sameHost=new Set(record.citation_review?.same_host||[]);
   for(const raw of e.citations){
    let url;
    try{url=new window.URL(raw)}catch{}
    const item=document.createElement('li');
    if(url&&['https:','http:'].includes(url.protocol)&&!url.username&&!url.password){
     const link=document.createElement('a');
     link.href=url.href;
     link.textContent=raw;
     link.target='_blank';
     link.rel='noopener noreferrer';
     item.append(link);
    }else item.textContent=raw;
    if(sameHost.has(raw))item.append(' · 同官网域名，正文待核');
    sources.append(item);
   }
  }catch(error){failure(error)}
  finally{readButton.disabled=false}
 });
}

export function installGeoActionGuards(window,document,getRuntime,refresh){
 let epoch=0;
 const blocked=()=>window.toast?.(geoRuntimeNotice(getRuntime())+'；该操作真实接口未接通或当前无执行权限');
 const run=type=>async(...args)=>{const r=getRuntime();if(!canAction(r,type))return blocked();const mine=++epoch;const payload={type,project_id:r.project.id,tenant_id:r.project.tenant,args};if(type==='SAVE_BRAND')payload.form={name:document.querySelector('#brandname')?.value||'',website:document.querySelector('#brandurl')?.value||''};if(type==='REFRESH_DIAGNOSIS'){if(r.snapshot.diagnosis_start?.status!=='READY')return blocked();payload.form={brand_revision:r.snapshot.brand.revision,sampling_revision:r.snapshot.sampling.revision}};if(type==='ADD_VERSION_COMMENT')payload.comment=document.querySelector('#commentinput')?.value||'';try{const receipt=await r.service.command(payload,{actorId:r.me?.user_id});
 if(mine!==epoch)return;
 const next=await refresh();
 if(type==='SAVE_BRAND'&&mine===epoch&&next?.me?.user_id===r.me.user_id
    &&next.project?.id===r.project.id&&next.project.tenant===r.project.tenant
    &&next.project.customer===r.project.customer&&next.snapshot?.brand?.revision===receipt?.revision
    &&Number.isInteger(receipt?.revision)&&next.snapshot.brand.name===payload.form.name
    &&next.snapshot.brand.website===payload.form.website&&document.querySelector('#brandname')){
  window.go('diagnosis');
 }}catch(e){if(mine!==epoch)return;if(e?.uncertain){window.toast?.('结果未知，正在查询当前状态；不会自动重试');await refresh()}else{window.toast?.(e?.message||'操作失败');if(e?.status===401||e?.status===403)await refresh()}}};
 for(const [name,type] of Object.entries(ACTIONS))window[name]=run(type);
 window.issueDetail=i=>{const r=getRuntime(),x=buildGeoView(r).diagnosis?.items?.[i];if(!x||typeof window.drawer!=='function')return blocked();window.drawer('<div class="eyebrow">诊断详情</div><h1>'+safe(x.title||'诊断项')+'</h1><div class="evidencebox"><h3>为什么值得处理</h3><p>'+safe(x.cause||'诊断依据未接入')+'</p><p>'+safe(x.evidence||'证据数据未接入')+'</p></div><h3>用户会怎样问</h3><div class="quotebox">'+safe(x.question||'问题样本未接入')+'</div><h3>对应页面</h3><div class="evidencebox">'+safe(x.page||'页面未接入')+'</div>');};
 window.sampleScope=()=>{const x=buildGeoView(getRuntime()).scope;if(!x||typeof window.drawer!=='function')return blocked();window.drawer('<div class="eyebrow">数据范围与口径</div><h1>同范围，才比较。</h1><div class="evidencebox">'+safe(x.summary||'范围说明未接入')+'</div>')};
 const hydrateButtons=()=>{for(const b of document.querySelectorAll('button')){const t=b.textContent?.trim()||'';const type=t.includes('接受计划')?'ADVANCE_OPTIMIZATION':t==='刷新诊断'?'REFRESH_DIAGNOSIS':null;if(type)b.onclick=canAction(getRuntime(),type)?run(type):blocked};hydrateBrandStart(window,document,getRuntime,refresh);hydrateManualEvidence(window,document,getRuntime,refresh);hydrateSampling(window,document,getRuntime,refresh);hydrateSearchReceipts(window,document,getRuntime,refresh);hydrateSearchComparison(window,document,getRuntime)};
 hydrateButtons();return{blocked,run,hydrateButtons,cancelLate:()=>{epoch++}};
}

export async function installGeoV4Runtime({window=globalThis.window,document=globalThis.document,api=makeApi(),service=globalThis[GEO_SERVICE_HOOK]||null}={}){
 let current=closed('LOADING');
 let guards;
 let observer;
 const observationOptions={subtree:true,childList:true};
 function updateView(){
  // Applying the trusted view changes the DOM as well. Observe only changes
  // made outside this update so our own writes cannot schedule another update.
  observer?.disconnect();
  try {
   applyGeoRuntimeView(document,current);
   const account=document.querySelector('.geo-account');
   if(account){
    const login=['SIGNED_OUT','ACCOUNT_ACCESS_DENIED','PROJECT_SELECTION_REQUIRED'].includes(current.mode);
    const hints=new URLSearchParams(window.location.search).getAll('project');
    const hint=hints.length===1?cleanProjectId(hints[0]):null;
    const destination=hint?'#xj-geo?project='+encodeURIComponent(hint):'#xj-geo';
    account.href=login&&(!hints.length||hint)?'/customer/center/'+destination:'/customer/center/';
    account.textContent=current.mode==='PROJECT_SELECTION_REQUIRED'?'选择项目':login?'登录统一账号':'统一账号';
   }
   guards?.hydrateButtons();
   hydrateOptimizationReview(window,document,current,refresh);
  } finally {
   observer?.observe(document.body,observationOptions);
  }
 }
 async function refresh(){
  current=await loadGeoRuntime({api,service,search:window?.location?.search||''});
  updateView();
  return current;
 }
 updateView();
 guards=installGeoActionGuards(window,document,()=>current,refresh);
 try{await refresh()}catch(error){current=closed('INTEGRITY_ERROR',null,null,error);updateView()}
 const original=typeof window.render==='function'?window.render.bind(window):null;
 if(original)window.render=()=>{original();updateView()};
 if(typeof MutationObserver!=='undefined'&&document.body){
  observer=new MutationObserver(updateView);
  observer.observe(document.body,observationOptions);
 }
 return current;
}

if(typeof window!=='undefined'&&typeof document!=='undefined')installGeoV4Runtime({service:globalThis[GEO_SERVICE_HOOK]||makeGeoHttpService()}).catch(error=>{try{applyGeoRuntimeView(document,closed('INTEGRITY_ERROR',null,null,error))}catch{}});
