function displayAdminNumber(prefix,value){
 if(value===null||value===undefined||value==='')return '';
 const raw=String(value);
 if(/^[0-9]+$/.test(raw))return prefix+raw.padStart(10,'0');
 let code=14695981039346656037n;
 for(const byte of new TextEncoder().encode(raw)){
  code=BigInt.asUintN(64,(code^BigInt(byte))*1099511628211n);
 }
 return prefix+(code%10000000000n).toString(10).padStart(10,'0');
}

;(function(){
'use strict';
/* Mount inside the ORIGINAL receiver panel. api must reuse its authenticated
   directory request function; this module never reads/stores tokens or OpenID. */
(function(root){
 function mount(host,api,context){
  let generation=0,busy=false,version=0,cursor='',selection=null,selectedContext=null,selectedExecution=null;
  const doc=host.ownerDocument,form=doc.createElement('section');host.appendChild(form);
  const heading=doc.createElement('h3');heading.textContent='接收方资料与微信登记';form.appendChild(heading);
  const note=doc.createElement('p');note.textContent='仅平台负责人管理，目录上限 20,000。登记不执行分账，不自动修改已有分账规则。个人账户使用已绑定对应小程序的用户，不填写 OpenID。';form.appendChild(note);
  const controls={};
  function field(key,label,choices){const wrap=doc.createElement('label');wrap.appendChild(doc.createTextNode(label));const el=doc.createElement(choices?'select':'input');
   if(choices)choices.forEach(([value,text])=>{const option=doc.createElement('option');option.value=value;option.textContent=text;el.appendChild(option);});
   el.name=key;wrap.appendChild(el);form.appendChild(wrap);controls[key]=el;return el;}
  field('id','接收方编号');
  field('type','账户类型',[['MERCHANT_ID','商户号'],['PERSONAL_OPENID','服务商小程序个人'],['PERSONAL_SUB_OPENID','子商户小程序个人']]);
  field('account','接收商户号');field('receiver_user_id','对应小程序已绑定用户编号');field('name','接收方名称');field('label','显示名称');
  field('relation_type','与商家的关系',Object.entries({SERVICE_PROVIDER:'服务商',STORE:'门店',STAFF:'员工',STORE_OWNER:'店主',PARTNER:'合作伙伴',HEADQUARTER:'总公司',BRAND:'品牌方',DISTRIBUTOR:'分销商',USER:'用户',SUPPLIER:'供应商',CUSTOM:'自定义'}));field('custom_relation','自定义关系');
  const status=doc.createElement('p');status.setAttribute('role','status');form.appendChild(status);
  const list=doc.createElement('div');form.appendChild(list);const buttons=[];
  function enable(){buttons.forEach(b=>{b.disabled=busy;});Object.values(controls).forEach(el=>{el.disabled=busy;});}
  function shape(){const personal=controls.type.value!=='MERCHANT_ID';controls.account.closest('label').hidden=personal;controls.receiver_user_id.closest('label').hidden=!personal;controls.custom_relation.closest('label').hidden=controls.relation_type.value!=='CUSTOM';}
  controls.type.addEventListener('change',shape);controls.relation_type.addEventListener('change',shape);shape();
  function base(){const c=context();if(!c||c.role!=='PLATFORM_OWNER')throw Error('仅平台负责人可管理');if(!c.community_id||!c.provider_workspace)throw Error('请先选择原社区和商户工作区');return {community_id:c.community_id,provider_workspace:c.provider_workspace};}
  async function run(operation,extra,accept){if(busy)return;const own=++generation;busy=true;enable();status.textContent='处理中';try{const boundary=base();const result=await api('community_receiver_'+operation,Object.assign({},boundary,extra));if(own!==generation)return;if(JSON.stringify(base())!==JSON.stringify(boundary))throw Error('社区或商户工作区已变化，请重新查询');accept(result);}catch(e){if(own===generation)status.textContent=e.message||'操作未完成';}finally{if(own===generation){busy=false;enable();}}}
  function button(text,fn){const b=doc.createElement('button');b.type='button';b.textContent=text;b.addEventListener('click',fn);form.appendChild(b);buttons.push(b);return b;}
  function display(r){selectedExecution=null;selection=r.id;selectedContext=JSON.stringify(base());version=r.version;status.textContent='状态：'+r.state+'；版本：'+r.version+(r.error_code?'；微信错误码：'+r.error_code:'');}
  function fill(r){display(r);selectedExecution=r.execution;controls.id.value=r.id;controls.receiver_user_id.value=r.receiver_user_id||'';Object.keys(r.draft).forEach(k=>{if(controls[k])controls[k].value=r.draft[k]||'';});shape();}
  function listing(r){list.textContent='';r.records.forEach(record=>{const b=doc.createElement('button');b.type='button';b.textContent=record.label+' · '+record.state;b.addEventListener('click',()=>run('directory_read',{receiver_id:record.id},fill));list.appendChild(b);});cursor=r.next_cursor||'';next.hidden=!r.has_more;status.textContent='本扫描页 '+r.records.length+' 条；'+(r.has_more?'仍有下一页；':'')+'目录上限 '+r.directory_limit;}
  button('查询接收方',()=>run('directory_list',{after_id:''},listing));const next=button('下一页',()=>run('directory_list',{after_id:cursor},listing));next.hidden=true;
  button('新增资料',()=>{if(busy)return;selection=null;selectedContext=null;version=0;Object.values(controls).forEach(el=>{if(el.tagName==='INPUT')el.value='';});status.textContent='新资料，尚未登记微信';shape();});
  button('保存资料',()=>{const id=controls.id.value.trim();if(selection&&selectedContext!==JSON.stringify(base())){status.textContent='社区或商户工作区已变化，请重新查询';return;}if(selection&&selection!==id){status.textContent='请用“新增资料”创建不同接收方';return;}
   const personal=controls.type.value!=='MERCHANT_ID';const draft={type:controls.type.value,account:personal?null:controls.account.value.trim(),name:controls.name.value.trim()||null,label:controls.label.value.trim(),relation_type:controls.relation_type.value,custom_relation:controls.relation_type.value==='CUSTOM'?controls.custom_relation.value.trim():null};
   run('directory_save',{receiver_id:id,expected_version:version,draft,receiver_user_id:personal?controls.receiver_user_id.value.trim():null},display);});
  button('向微信登记此已保存版本',()=>{if(!selection){status.textContent='请先保存或选择资料';return;}if(selectedContext!==JSON.stringify(base())){status.textContent='社区或商户工作区已变化，请重新查询';return;}run('register',{receiver_id:selection,expected_version:version},display);});
  button('复用原已准入接收方绑定社区',()=>{if(!selection||!selectedExecution){status.textContent='请先回读资料，核对原执行配置';return;}if(!selectedExecution.admitted_receiver_id){status.textContent='此账户尚未匹配原受保护执行配置；登记不会自动扩大执行授权';return;}if(selectedContext!==JSON.stringify(base())){status.textContent='工作区已变化，请重新查询';return;}run('bind',{receiver_id:selectedExecution.admitted_receiver_id,expected_version:selectedExecution.expected_binding_version},r=>{status.textContent='已沿原接收关系绑定 '+r.receiver_id+'；原分账规则未改变';selectedExecution=null;});});
  button('查询商户分账能力',()=>run('capability',{},r=>{status.textContent='微信实测最高比例：'+(r.observed_max_bps===null?'未知':r.observed_max_bps/100+'%')+'；原配置：'+r.configured_max_bps/100+'%。未改变分账规则。';}));
  return {reset(){generation++;busy=false;version=0;selection=null;selectedContext=null;selectedExecution=null;cursor='';list.textContent='';status.textContent='';Object.values(controls).forEach(el=>{if(el.tagName==='INPUT')el.value='';});enable();},destroy(){generation++;form.remove();}};
 }
 root.CommunityReceiverDirectoryUI={mount};
 if(typeof module!=='undefined')module.exports={mount};
})(typeof window==='undefined'?globalThis:window);

}).call(window);
var receiverDirectoryBundleLoaded=true;
"use strict";
(()=>{
 const main=document.querySelector('main'),nav=document.getElementById('admin-sections');
 if(!main||!nav)return;
 const authorityPanel=document.createElement('section'),authorityHeading=document.createElement('h2'),authorityContent=document.createElement('div');
 authorityPanel.id='community-admin-permissions';authorityHeading.textContent='管理员设置';authorityContent.id='community-admin-permissions-content';authorityPanel.append(authorityHeading,authorityContent);main.append(authorityPanel);
 const securityPanel=document.createElement('section'),securityHeading=document.createElement('h2');
 securityPanel.id='community-account-security';securityHeading.textContent='账号安全';
 securityPanel.append(securityHeading);main.append(securityPanel);
 const sections=Array.from(main.children).filter(el=>el.tagName==='SECTION');
 const result=sections.find(el=>el.querySelector('#result'));
 const panels=sections.filter(el=>el!==result);
 const authorityIndex=panels.indexOf(authorityPanel);
 const securityIndex=panels.indexOf(securityPanel);
 const home=document.createElement('section');home.className='admin-home';
 const heading=document.createElement('h2');heading.textContent='社区运营工作台';home.append(heading);
 const intro=document.createElement('p');intro.textContent='选择功能查看和处理业务。';home.append(intro);
 const cards=document.createElement('div');cards.className='admin-cards';home.append(cards);
 const back=document.createElement('button');back.type='button';back.className='admin-back';back.textContent='返回工作台';
 main.insertBefore(home,sections[0]);main.insertBefore(back,home);
 // HOME_MOBILE_NAV_BEGIN: move original navigation, never clone authority controls.
 let navigationDisclosure=null;
 const sidebar=document.querySelector('.admin-sidebar');
 if(sidebar&&typeof window.matchMedia==='function'){
  const navigationSummary=document.createElement('summary'),navigationBackdrop=document.createElement('button');navigationDisclosure=document.createElement('details');
  navigationDisclosure.className='admin-navigation-disclosure';navigationSummary.textContent='功能导航';navigationBackdrop.type='button';navigationBackdrop.className='admin-navigation-backdrop';navigationBackdrop.ariaLabel='关闭功能导航';navigationDisclosure.append(navigationSummary,navigationBackdrop);
  for(const node of Array.from(sidebar.children))navigationDisclosure.append(node);
  sidebar.append(navigationDisclosure);const mobileNavigation=window.matchMedia('(max-width:900px)');
  const syncNavigation=()=>{navigationDisclosure.open=!mobileNavigation.matches;};syncNavigation();
  if(typeof mobileNavigation.addEventListener==='function')mobileNavigation.addEventListener('change',syncNavigation);
  navigationBackdrop.onclick=()=>{navigationDisclosure.open=false;};
 }
 // HOME_MOBILE_NAV_END
 const buttons=[];
 const profileForm=document.getElementById('profile');
 const profilePanel=profileForm.closest('section');
 const profileIndex=panels.indexOf(profilePanel);
 profilePanel.classList.add('community-profile-panel');
 const pageTitle=main.querySelector('h1');
 const originalMessage=document.getElementById('message');if(originalMessage){const syncReadMessage=()=>{originalMessage.dataset.genericComplete=['操作完成','记录查询完成'].includes(originalMessage.textContent)?'true':'false';};new MutationObserver(syncReadMessage).observe(originalMessage,{childList:true,characterData:true,subtree:true});syncReadMessage();}
 const account=document.querySelector('.admin-account'),accountRoot=document.getElementById('community-session');
 let accountReady=false;
 if(account&&accountRoot){
  const syncAccount=()=>{const ready=accountRoot.querySelector('select').options.length>0;if(ready&&!accountReady)account.open=false;else if(!ready&&accountReady)account.open=true;accountReady=ready;};
  new MutationObserver(syncAccount).observe(accountRoot,{childList:true,subtree:true});syncAccount();
 }
 const detail=document.createElement('div');detail.className='community-profile-detail';detail.hidden=true;
 const profileStats=document.createElement('div');profileStats.className='management-stats';
 const profileStatNodes=new Map();
 for(const [key,label]of [['records','社区档案'],['state','当前状态'],['version','资料版本']]){const card=document.createElement('article'),caption=document.createElement('span'),value=document.createElement('strong'),note=document.createElement('small');card.className='management-stat';caption.textContent=label;value.textContent='—';note.textContent=key==='records'?'等待查询':key==='state'?'未选择记录':'以最新资料为准';card.append(caption,value,note);profileStats.append(card);profileStatNodes.set(key,{value,note});}
 profilePanel.prepend(profileStats);
 const detailTitle=document.createElement('h3');detailTitle.textContent='记录详情';detail.append(detailTitle);
 const fields=document.createElement('dl');detail.append(fields);
 const edit=document.createElement('button');edit.type='button';edit.textContent='编辑资料';
 const reread=document.createElement('button');reread.type='button';reread.textContent='刷新当前记录';
 const toList=document.createElement('button');toList.type='button';toList.textContent='返回记录列表';
 const create=document.createElement('button');create.type='button';create.textContent='登记新社区';create.className='primary-action';
 const submit=document.getElementById('submit'),mine=document.getElementById('mine');
 mine.textContent='管理社区';
 const editor=document.createElement('aside');editor.className='community-profile-editor';editor.hidden=true;
 const editorHeader=document.createElement('header'),editorTitle=document.createElement('h3'),editorClose=document.createElement('button');editorTitle.textContent='编辑社区资料';editorClose.type='button';editorClose.textContent='关闭编辑';editorHeader.append(editorTitle,editorClose);editor.append(editorHeader,profileForm);
 const actions=document.createElement('div');actions.className='profile-actions';actions.style.justifyContent='flex-start';actions.append(create,mine);
 function selectProfileAction(selected){
  for(const button of [create,mine]){
   button.classList.toggle('primary-action',button===selected);
   button.setAttribute('aria-pressed',String(button===selected));
  }
 }
 selectProfileAction(mine);
 mine.addEventListener('click',event=>{
  selectProfileAction(mine);
  if(!platformOwnerHome()||buttons[reviewIndex].hidden)return;
  event.preventDefault();
  event.stopImmediatePropagation();
  buttons[reviewIndex].click();
 },true);
 create.addEventListener('click',()=>selectProfileAction(create),true);
 toList.addEventListener('click',()=>selectProfileAction(mine),true);

 const hint=document.createElement('p');hint.className='profile-hint';hint.textContent='点击“管理社区”查看当前账号负责的社区。';
 profilePanel.insertBefore(actions,profileStats);profilePanel.append(hint,detail);detail.append(edit,submit,reread,toList,editor);
 profileForm.hidden=true;submit.hidden=true;editor.hidden=true;
 let profileRecord=null,activeIndex=null;
 const workspaceRouteNavigation=new Map();
 const profileStateLabel=value=>({DRAFT:'草稿',PENDING:'待审核',CORRECTION:'待补充资料',REJECTED:'已驳回',APPROVED:'已通过',PAUSED:'已暂停'}[value]||String(value));
 function closeProfileEditor(){fields.hidden=false;profileForm.hidden=true;submit.hidden=true;editor.hidden=true;}
 function emptyProfile(message){closeProfileEditor();profileRecord=null;detail.hidden=true;fields.replaceChildren();hint.textContent=message;profileStatNodes.get('records').value.textContent='—';profileStatNodes.get('records').note.textContent='等待查询';profileStatNodes.get('state').value.textContent='—';profileStatNodes.get('state').note.textContent='未选择记录';profileStatNodes.get('version').value.textContent='—';}
 window.communityProfileView=({type,record})=>{
  if(type==='reset'){emptyProfile('请选择查询条件。');return;}
  if(type==='error'){emptyProfile('操作未完成，请刷新后重试。');return;}
  if(type==='list'){detail.hidden=true;closeProfileEditor();if(result)result.hidden=false;hint.textContent='正在查询社区资料…';profileStatNodes.get('records').value.textContent='查询中';profileStatNodes.get('records').note.textContent='正在读取社区资料';return;}
  if(type==='listed'){hint.textContent=record.count?'当前页共 '+record.count+' 条记录。':'当前页没有记录。';profileStatNodes.get('records').value.textContent=String(record.count);profileStatNodes.get('records').note.textContent='当前页记录';return;}
  if(type!=='detail'||activeIndex!==profileIndex)return;
  profileRecord=record;fields.hidden=false;fields.replaceChildren();
  for(const [label,key] of [['社区名称','name'],['社区介绍','description'],['联系人及联系方式','contact'],['状态','state'],['当前版本','version']]){
   const term=document.createElement('dt'),value=document.createElement('dd');term.textContent=label;value.textContent=record[key]===undefined?'暂无数据':key==='state'?profileStateLabel(record[key]):String(record[key]);fields.append(term,value);
  }
  detail.hidden=false;closeProfileEditor();
  edit.disabled=!['DRAFT','CORRECTION','REJECTED'].includes(record.state);submit.hidden=edit.disabled||homeContext?.role!=='COMMUNITY_ADMIN'||!record.owner;
  hint.textContent=edit.disabled?'当前状态仅可查看资料。':'资料已读取，可查看或编辑。';
  profileStatNodes.get('records').value.textContent='1';profileStatNodes.get('records').note.textContent='当前选中档案';profileStatNodes.get('state').value.textContent=profileStateLabel(record.state);profileStatNodes.get('state').note.textContent=edit.disabled?'当前只读':'允许修改资料';profileStatNodes.get('version').value.textContent=record.version===undefined?'—':String(record.version);
  if(result)result.hidden=true;
 };
 edit.addEventListener('click',()=>{if(!profileRecord||edit.disabled)return;fields.hidden=true;editor.hidden=false;profileForm.hidden=false;submit.hidden=true;editorTitle.textContent='编辑社区资料';});
 editorClose.addEventListener('click',()=>{closeProfileEditor();submit.hidden=!profileRecord||edit.disabled||homeContext?.role!=='COMMUNITY_ADMIN'||!profileRecord.owner;});
 reread.addEventListener('click',()=>{if(profileRecord)document.getElementById('read').click();});
 toList.addEventListener('click',()=>{detail.hidden=true;closeProfileEditor();if(result)result.hidden=false;hint.textContent='已返回社区列表。';});
 create.addEventListener('click',()=>{document.getElementById('directoryStatus').onchange();profileRecord=null;fields.hidden=true;fields.replaceChildren();detail.hidden=false;editor.hidden=false;profileForm.hidden=false;submit.hidden=true;edit.disabled=true;editorTitle.textContent='登记新社区';hint.textContent='填写社区资料后保存草稿，核对无误再提交审核。';profileStatNodes.get('state').value.textContent='新建草稿';profileStatNodes.get('state').note.textContent='尚未提交审核';profileStatNodes.get('version').value.textContent='—';});

 // Page 19 uses only original status/membership responses. A selected kind is not proof of membership.
 const openPanel=document.getElementById('reference').closest('section'),openIndex=panels.indexOf(openPanel);
 openPanel.classList.add('community-open-panel');
 const openHeader=document.createElement('header');openHeader.className='management-page-header';
 const openHeaderCopy=document.createElement('div'),openEyebrow=document.createElement('span'),openHeading=document.createElement('h3'),openDescription=document.createElement('p');openEyebrow.className='management-page-eyebrow';openEyebrow.textContent='社区经营';openHeading.textContent='社区开通管理';openDescription.textContent='按社区编号查询社区资料、当前关系和成员。';openHeaderCopy.append(openEyebrow,openHeading,openDescription);openHeader.append(openHeaderCopy);
 const openStats=document.createElement('div');openStats.className='management-stats';const openStatNodes=new Map();for(const [key,label,note]of [['record','查询结果','尚未查询'],['relation','当前关系','尚未确认'],['status','社区状态','以最新资料为准']]){const card=document.createElement('article'),caption=document.createElement('span'),value=document.createElement('strong'),small=document.createElement('small');card.className='management-stat';caption.textContent=label;value.textContent='—';small.textContent=note;card.append(caption,value,small);openStats.append(card);openStatNodes.set(key,{value,note:small});}openPanel.prepend(openHeader,openStats);
 const openHint=document.createElement('p');openHint.className='profile-hint';openHint.textContent='输入社区编号，查询您有权查看的社区资料。';
 const openCard=document.createElement('article');openCard.className='community-record-card';openCard.hidden=true;
 const openCardTitle=document.createElement('h3');openCardTitle.textContent='记录列表 · 当前范围';openCard.append(openCardTitle);
 const openSummary=document.createElement('dl');openCard.append(openSummary);
 const openDetails=document.createElement('div');openDetails.className='community-profile-detail';openDetails.hidden=true;
 const openTitle=document.createElement('h3');openTitle.textContent='记录详情';openDetails.append(openTitle);
 const openFields=document.createElement('dl');openDetails.append(openFields);
 const showOpen=document.createElement('button');showOpen.type='button';showOpen.className='open-detail-action';showOpen.textContent='查看社区详情';showOpen.hidden=true;
 const backOpen=document.createElement('button');backOpen.type='button';backOpen.textContent='返回社区记录';
 const refreshOpen=document.createElement('button');refreshOpen.type='button';refreshOpen.textContent='刷新社区资料';
 openDetails.append(backOpen,refreshOpen);openPanel.append(openHint,openCard,showOpen,openDetails);
 const kindNote=document.createElement('p');kindNote.className='profile-hint';kindNote.textContent='选择本次加入或退出的身份，不代表您当前的社区关系。';
 document.getElementById('kind').closest('label').append(kindNote);
 // Keep original IDs/listeners: query first, field card next, optional actions last.
 const openQuery=document.createElement('div');openQuery.className='open-query';
 openQuery.append(document.getElementById('reference').closest('label'),document.getElementById('read'));
 const openActions=document.createElement('details');openActions.className='open-actions';
 const actionsTitle=document.createElement('summary');actionsTitle.textContent='关系与成员操作';openActions.append(actionsTitle);
 const relationButtons=document.createElement('div');relationButtons.className='open-action-buttons';
 relationButtons.append(document.getElementById('join'),document.getElementById('leave'),document.getElementById('members'));
 openActions.append(document.getElementById('kind').closest('label'),relationButtons);
 openPanel.append(openQuery,openHint,openCard,showOpen,openDetails,openActions);
 let openRecord=null,openMembers=false;
 function clearOpen(message){openActions.open=false;openRecord=null;openMembers=false;openCard.hidden=true;showOpen.hidden=true;openDetails.hidden=true;openSummary.replaceChildren();openFields.replaceChildren();openHint.textContent=message;openStatNodes.get('record').value.textContent='—';openStatNodes.get('record').note.textContent='尚未查询';openStatNodes.get('relation').value.textContent='—';openStatNodes.get('relation').note.textContent='尚未确认';openStatNodes.get('status').value.textContent='—';}
 function openPair(target,label,value){const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=value;target.append(dt,dd);}
 // CURRENT_SUBJECT_RELATION_BEGIN
 function currentSubjectRelation(record){
  const r=record?.current_subject_relation;
  if(!r||r.community_id!==record.id)return '当前关系未确认';
  if(r.state==='NOT_APPLICABLE'&&r.kind===null)return '当前工作区角色不适用加入关系';
  if(!['CUSTOMER','MERCHANT'].includes(r.kind))return '当前关系未确认';
  const state={ACTIVE:'已加入当前社区',INACTIVE:'已退出当前社区',NOT_JOINED:'未加入当前社区'}[r.state];
  return state?state+' · '+(r.kind==='CUSTOMER'?'消费者':'商家'):'当前关系未确认';
 }
 // CURRENT_SUBJECT_RELATION_END
 window.communityOpenView=({type,record})=>{
  if(type==='reset'||type==='error'||type==='loading'){clearOpen(type==='error'?'资料未确认，请重新查询。':type==='loading'?'正在查询社区资料…':'请查询社区。');if(activeIndex===openIndex&&result)result.hidden=true;return;}
  if(type==='members'){clearOpen('社区成员');openMembers=true;openStatNodes.get('record').value.textContent='读取中';openStatNodes.get('record').note.textContent='正在查询成员';if(activeIndex===openIndex&&result)result.hidden=false;return;}
  if(type==='members-listed'){if(openMembers&&activeIndex===openIndex){openHint.textContent=record.count?'已读取当前页 '+record.count+' 位成员。':record.has_more?'当前扫描页暂无可见成员，可读取下一页。':'当前页暂无成员。';openStatNodes.get('record').value.textContent=String(record.count);openStatNodes.get('record').note.textContent='当前页社区成员';}return;}
  if(type==='relation'){clearOpen(record.active?'已加入社区，请刷新社区资料。':'已退出社区，请刷新社区资料。');if(activeIndex===openIndex&&result)result.hidden=true;return;}
  if(type!=='status')return;
  clearOpen('资料已读取，可查看详情；'+currentSubjectRelation(record)+'。');openRecord=record;
  openStatNodes.get('record').value.textContent='已读取';openStatNodes.get('record').note.textContent='社区档案';openStatNodes.get('relation').value.textContent=currentSubjectRelation(record).replace('当前关系未确认','未确认').replace('当前工作区角色不适用加入关系','不适用');openStatNodes.get('relation').note.textContent='当前身份';openStatNodes.get('status').value.textContent=profileStateLabel(record.state);openStatNodes.get('status').note.textContent='社区目录状态';
  openPair(openSummary,'社区编号',displayAdminNumber('C',record.id));openPair(openSummary,'关系类型',currentSubjectRelation(record));openPair(openSummary,'列表说明','点击下方按钮查看完整社区资料。');
  for(const [label,key] of [['社区编号','id'],['社区名称','name'],['社区介绍','description'],['状态','state'],['当前版本','version'],['联系人及联系方式','contact']]){
   if(record[key]===undefined)continue;
   const value=key==='state'?({DRAFT:'草稿',PENDING:'待审核',CORRECTION:'待补充资料',REJECTED:'已驳回',APPROVED:'已通过',PAUSED:'已暂停'}[record[key]]||String(record[key])):String(record[key]);openPair(openFields,label,value);
  }
  openPair(openFields,'本人当前社区关系',currentSubjectRelation(record));
  openCard.hidden=false;showOpen.hidden=false;if(activeIndex===openIndex&&result)result.hidden=true;
 };
 document.getElementById('reference').addEventListener('input',()=>{clearOpen('社区编号已改变，请查询所选社区。');if(activeIndex===openIndex&&result)result.hidden=true;});
 showOpen.addEventListener('click',()=>{if(!openRecord)return;openCard.hidden=true;showOpen.hidden=true;openDetails.hidden=false;});
 backOpen.addEventListener('click',()=>{if(!openRecord)return;openDetails.hidden=true;openCard.hidden=false;showOpen.hidden=false;});
 refreshOpen.addEventListener('click',()=>document.getElementById('read').click());


 // Page20: only original order/verified split observations; never a payment action.
 // COMMUNITY_SNAPSHOT_BEGIN
 const reportPanel=document.getElementById('communityEarnings').closest('section'),reportIndex=panels.indexOf(reportPanel);
 reportPanel.classList.add('community-report-panel');
 const legacyReportCopy=reportPanel.querySelector('p');if(legacyReportCopy)legacyReportCopy.hidden=true;
 const reportQuery=document.createElement('div');reportQuery.className='management-filter-bar report-filter-bar';
 const reportControls=document.createElement('section');reportControls.className='report-query-controls';reportControls.append(reportQuery);
 const reportKeywordLabel=document.createElement('label');reportKeywordLabel.ariaLabel='关键字';const reportKeyword=document.createElement('input');reportKeyword.type='search';reportKeyword.ariaLabel='关键字';reportKeyword.placeholder='订单号、分账单号、接收方';reportKeywordLabel.append(reportKeyword);
 const reportStatusLabel=document.createElement('label');reportStatusLabel.ariaLabel='处理状态';const reportStatus=document.createElement('select');reportStatus.ariaLabel='处理状态';for(const [value,label]of [['ALL','全部状态'],['PENDING','待处理'],['FINISHED','已完成'],['UNKNOWN','待核实']]){const option=document.createElement('option');option.value=value;option.textContent=label;reportStatus.append(option);}reportStatusLabel.append(reportStatus);
 reportStatus.value='ALL';
 const reportStartLabel=document.createElement('label'),reportStart=document.createElement('input');reportStart.type='date';reportStart.ariaLabel='开始日期';reportStartLabel.textContent='开始日期';reportStartLabel.append(reportStart);
 const reportEndLabel=document.createElement('label'),reportEnd=document.createElement('input');reportEnd.type='date';reportEnd.ariaLabel='结束日期';reportEndLabel.textContent='结束日期';reportEndLabel.append(reportEnd);
 const communityLabel=document.createElement('label');communityLabel.textContent='社区';
 const communitySelect=document.createElement('select');communityLabel.append(communitySelect);
 let communityVersion=0,communityLoading=false;
 const resetReportCommunities=(label='请选择社区')=>{
  communityVersion++;communityLoading=false;const choice=document.createElement('option');choice.value='';choice.textContent=label;
  communitySelect.replaceChildren(choice);communitySelect.disabled=true;
 };
 resetReportCommunities();
 async function loadReportCommunities(){
  if(communityLoading||typeof window.communityReportCommunities!=='function')return;
  const previous=communitySelect.value;
  resetReportCommunities('正在读取社区…');
  const revision=communityVersion;
  communityLoading=true;
  try{
   const items=await window.communityReportCommunities();
   if(revision!==communityVersion)return;
   resetReportCommunities(items.length?'请选择社区':'没有可查询的社区');
   for(const item of items){
    const option=document.createElement('option');option.value=item.id;option.textContent=item.name+(item.state==='PAUSED'?'（已停用）':'');communitySelect.append(option);
   }
   communitySelect.disabled=!items.length;
   if(items.some(item=>item.id===previous))communitySelect.value=previous;
   else if(items.length===1)communitySelect.value=items[0].id;
  }catch(_){
   if(revision===communityVersion)resetReportCommunities('读取失败，请重新打开分账明细');
  }
 }
 window.communityReportSelection=()=>{
  if(communitySelect.disabled||!communitySelect.value)throw Error('请选择要查询的社区。');
  return communitySelect.value;
 };
 communitySelect.addEventListener('change',()=>{
  const ref=document.getElementById('reference');
  if(ref.value!==communitySelect.value){ref.value=communitySelect.value;ref.dispatchEvent(new Event('input'));}
 });
 const periodLabel=document.createElement('label');periodLabel.textContent='时间范围';
 const periodMode=document.createElement('select');
 for(const [value,label] of [['range','指定起止日期'],['month','按月'],['quarter','按季度'],['year','按年度']]){
  const option=document.createElement('option');option.value=value;option.textContent=label;periodMode.append(option);
 }
 const now=new Date(), beijing=new Date(now.getTime()+8*60*60*1000), currentMonth=beijing.toISOString().slice(0,7);
 periodMode.value='month';periodLabel.append(periodMode);
 const monthLabel=document.createElement('label'), monthInput=document.createElement('input');
 monthLabel.textContent='月份';monthInput.type='month';monthInput.value=currentMonth;monthLabel.append(monthInput);
 const yearLabel=document.createElement('label'), yearInput=document.createElement('input');
 yearLabel.textContent='年份';yearInput.type='number';yearInput.min='1';yearInput.max='9998';yearInput.value=currentMonth.slice(0,4);yearLabel.append(yearInput);
 const quarterLabel=document.createElement('label'), quarterInput=document.createElement('select');
 quarterLabel.textContent='季度';
 for(let number=1;number<=4;number++){const option=document.createElement('option');option.value=number;option.textContent='第 '+number+' 季度';quarterInput.append(option);}
 quarterInput.value=String(Math.ceil(Number(currentMonth.slice(5))/3));quarterLabel.append(quarterInput);
 function updatePeriodInputs(split=false){
  const mode=periodMode.value;
  communityLabel.hidden=false;periodLabel.hidden=!split;
  reportStartLabel.hidden=reportEndLabel.hidden=split&&mode!=='range';
  monthLabel.hidden=!split||mode!=='month';
  yearLabel.hidden=!split||mode!=='quarter'&&mode!=='year';
  quarterLabel.hidden=!split||mode!=='quarter';
 }
 periodMode.addEventListener('change',()=>updatePeriodInputs(reportRoute!=='refund'));updatePeriodInputs();
 window.communityEarningsPeriod=()=>{
  const mode=periodMode.value;
  if(mode==='range'){
   const start=reportStart.value,end=reportEnd.value;
   if(!start||!end||start>end)throw Error('请选择有效的开始日期和结束日期。');
   return {mode,start,end};
  }
  if(mode==='month'){
   if(!/^\d{4}-\d{2}$/.test(monthInput.value))throw Error('请选择月份。');
   const [year,month]=monthInput.value.split('-').map(Number);
   return {mode,year,month};
  }
  const year=Number(yearInput.value);
  if(!Number.isInteger(year)||year<1||year>9998)throw Error('请选择有效的年份。');
  return mode==='quarter'?{mode,year,quarter:Number(quarterInput.value)}:{mode,year};
 };
 const reportSearch=document.createElement('button');reportSearch.type='button';reportSearch.className='primary-action';reportSearch.textContent='查询';reportSearch.onclick=()=>{
  if(!communitySelect.value){clearReport('请先选择要查询的社区。');return;}
  const ref=document.getElementById('reference');
  if(ref.value!==communitySelect.value){ref.value=communitySelect.value;ref.dispatchEvent(new Event('input'));}
  if(reportRoute==='refund')window.communityReadRefunds();else if(reportRoute==='orders')document.getElementById('communityOrders').click();else document.getElementById('communityEarnings').click();
 };
 const readRefundObservations=document.createElement('button');readRefundObservations.type='button';readRefundObservations.hidden=true;readRefundObservations.textContent='查询原订单退款观察';readRefundObservations.onclick=()=>window.communityReadRefunds();
 const originalReportActions=[document.getElementById('communityOrders'),document.getElementById('communityEarnings')];for(const action of originalReportActions)action.hidden=true;
 reportQuery.append(reportKeywordLabel,reportStatusLabel,communityLabel,periodLabel,reportStartLabel,reportEndLabel,monthLabel,yearLabel,quarterLabel,reportSearch,readRefundObservations,...originalReportActions);
 for(const field of [reportKeyword,reportStart,reportEnd])field.addEventListener('keydown',event=>{if(event.key==='Enter'){event.preventDefault();reportSearch.click();}});
 const reportHint=document.createElement('p');reportHint.className='profile-hint';reportHint.setAttribute('role','status');
 const reportCard=document.createElement('article');reportCard.className='community-record-card';
 const reportTitle=document.createElement('h3');reportTitle.textContent='记录列表 · 当前范围';
 const reportSummary=document.createElement('dl');reportCard.append(reportTitle,reportSummary);
 const reportShow=document.createElement('button');reportShow.type='button';reportShow.className='open-detail-action';reportShow.textContent='查看分账详情';reportShow.disabled=true;
 const reportDetail=document.createElement('div');reportDetail.className='community-report-detail';reportDetail.hidden=true;
 const reportRows=document.createElement('div');reportRows.className='report-rows';
 const reportBack=document.createElement('button');reportBack.type='button';reportBack.textContent='返回记录列表';
 const reportNext=document.createElement('button');
 reportNext.type='button';reportNext.textContent='下一页明细';reportNext.hidden=true;
 reportNext.onclick=()=>document.getElementById('more').click();
 reportDetail.append(reportControls,reportRows,reportNext,reportBack);
 const reportConfig=document.createElement('details');reportConfig.className='open-actions';
 const configTitle=document.createElement('summary');configTitle.textContent='平台配置社区分账接收关系';reportConfig.append(configTitle);
 for(const key of ['receiverWorkspace','receiverId','receiverVersion'])reportConfig.append(document.getElementById(key).closest('label'));
 reportConfig.append(document.getElementById('bindReceiver'));
 reportConfig.hidden=true;
 const oldConfigTitle=reportPanel.querySelector('h3');if(oldConfigTitle)oldConfigTitle.hidden=true;
 reportPanel.append(reportHint,reportCard,reportShow,reportDetail,reportConfig);
 let reportRecord=null,reportViewRevision=0,snapshotMode='overview',snapshotKind='split',reportRoute='orders';
 const snapshotDetail=document.createElement('div');snapshotDetail.className='community-snapshot-detail';snapshotDetail.hidden=true;reportDetail.append(snapshotDetail);
 function syncSnapshotTitle(){if(activeIndex===reportIndex&&pageTitle)pageTitle.textContent=(reportRoute==='revenue'?'分账金额列表':reportRoute==='orders'?'订单与结算':reportRoute==='refund'?'退款观察':'分账明细')+(snapshotMode==='detail'?' · 详情':'');}
 const reportColumns=()=>reportRoute==='orders'?['订单号','商家','门店','订单金额','订单状态','操作']:snapshotKind==='refund'?['退款单号','订单号','用户','商家','退款金额','退款状态','退款原因','申请时间','处理时间','操作']:['分账编号','商家订单号','商家','接收方','订单金额','分账金额','微信处理状态','发生时间','操作'];
 function emptyReportTable(message){const table=document.createElement('table'),head=document.createElement('thead'),headRow=document.createElement('tr'),body=document.createElement('tbody'),row=document.createElement('tr'),cell=document.createElement('td');table.className='management-data-table';for(const label of reportColumns()){const th=document.createElement('th');th.scope='col';th.textContent=label;headRow.append(th);}head.append(headRow);cell.colSpan=reportColumns().length;cell.className='report-empty';cell.textContent=message||'当前条件下无记录';row.append(cell);body.append(row);table.append(head,body);reportRows.replaceChildren(table);}
 function snapshotList(){snapshotMode='list';reportCard.hidden=!reportRecord||!['community_earnings','community_orders'].includes(reportRecord.operation);reportNext.hidden=!reportRecord||!['community_earnings','community_orders','community_refunds'].includes(reportRecord.operation)||!reportRecord.result.has_more;reportShow.hidden=true;reportDetail.hidden=false;reportRows.hidden=false;snapshotDetail.hidden=true;snapshotDetail.replaceChildren();reportBack.hidden=true;if(!reportRows.children.length&&!reportHint.textContent)emptyReportTable(reportRecord?'当前条件下无记录':'请先选择社区及查询条件，再点击查询。');syncSnapshotTitle();}

 const money=(value,currency)=>Number.isSafeInteger(value)&&currency==='CNY'?(value<0?'-':'')+'¥'+Math.floor(Math.abs(value)/100)+'.'+String(Math.abs(value)%100).padStart(2,'0')+' CNY':'—';
 const reportValue=value=>value===undefined||value===null||value===''?'—':String(value);
 const reportState=value=>({FINISHED:'已完成',SUCCESS:'已完成',REFUNDED:'已退款',PENDING:'待处理',PROCESSING:'处理中',UNCONFIRMED:'待核实',FAILED:'失败',CANCELLED:'已取消'})[value]||reportValue(value);
 function clearReport(message){reportViewRevision++;reportNext.hidden=true;snapshotDetail.replaceChildren();snapshotDetail.hidden=true;reportRows.hidden=false;reportBack.hidden=true;reportRecord=null;reportHint.textContent=message;reportHint.hidden=!message;reportCard.hidden=true;reportShow.hidden=true;reportShow.disabled=true;reportDetail.hidden=true;reportRows.replaceChildren();reportSummary.replaceChildren();
  if(snapshotMode!=='overview')snapshotList();
 }
 window.communityReportView=({type,record})=>{
  if(type==='identity-reset')resetReportCommunities();
  if(type==='binding'){clearReport('接收关系已保存，版本 '+reportValue(record.version)+'；仅适用于新分账规则版本，不执行资金操作。');return;}
  if(type!=='listed'){clearReport(type==='loading'?'正在查询…':type==='error'?'未能读取记录，请重试。':'');return;}
  clearReport('');reportRecord=record;
  const r=record.result,earnings=record.operation==='community_earnings',refunds=record.operation==='community_refunds',revision=reportViewRevision;if(refunds){reportRoute='refund';snapshotKind='refund';snapshotMode='list';}else if(earnings){if(reportRoute!=='revenue')reportRoute='split';snapshotKind='split';snapshotMode='list';}else{reportRoute='orders';snapshotMode='list';}reportSummary.replaceChildren();
  const summaryPairs=earnings?[['分账汇总',''+(Number.isSafeInteger(r.period_gross_minor)?'查询期间 ':'当前页 ')+money(r.period_gross_minor??r.page_gross_minor,r.currency)+'；回退 '+money(r.period_returns_minor??r.page_returns_minor,r.currency)+'；净额 '+money(r.period_net_minor??r.page_net_minor,r.currency)],['待确认','金额 '+money(r.period_pending_minor??r.page_pending_minor,r.currency)],['分账范围','当前社区分账规则与接收方'],['无日期凭证','分账 '+money(r.period_undated_received_minor??r.page_undated_received_minor,r.currency)+'；回退 '+money(r.period_undated_returned_minor??r.page_undated_returned_minor,r.currency)],['财务状态',r.finance_status==='UNCONFIRMED'?'待确认':reportValue(r.finance_status)]]:refunds?[['退款汇总','当前页退款/回退 '+money(r.page_returns_minor,r.currency)],['财务状态',r.finance_status==='UNCONFIRMED'?'待确认':reportValue(r.finance_status)]]:[['交易总额',(Number.isSafeInteger(r.period_gross_minor)?'查询期间 ':'当前页 ')+money(r.period_gross_minor??r.page_gross_minor,r.currency)],['交易笔数',r.period_transaction_count??r.records.length],['缺支付日期',Number.isSafeInteger(r.period_undated_transaction_count)?r.period_undated_transaction_count+' 笔 · '+money(r.period_undated_received_minor,r.currency):'未统计'],['财务状态',r.finance_status==='UNCONFIRMED'?'待确认':reportValue(r.finance_status)]];for(const pair of summaryPairs)openPair(reportSummary,...pair);
  reportShow.textContent=refunds?'查看退款记录':earnings?'查看分账明细':'查看订单';reportShow.disabled=false;reportShow.hidden=false;
  const visibleRecords=r.records.filter(item=>{const keyword=reportKeyword.value.trim().toLowerCase(),raw=JSON.stringify(item).toLowerCase(),state=reportStatus.value,stateValues=Object.values(item||{}),occurred=[item.observed_at,item.created_at,item.updated_at,...(item.refund_observations||[]).map(value=>value.observed_at)].find(Number.isInteger),day=Number.isInteger(occurred)?new Date(occurred*1000).toISOString().slice(0,10):'',dateMatch=earnings||!!r.report_period_start||((!reportStart.value||day>=reportStart.value)&&(!reportEnd.value||day<=reportEnd.value));const stateMatch=state==='ALL'||state==='PENDING'&&stateValues.some(value=>['PENDING','PROCESSING'].includes(value))||state==='FINISHED'&&stateValues.some(value=>['FINISHED','SUCCESS','REFUNDED'].includes(value))||state==='UNKNOWN'&&stateValues.includes('UNCONFIRMED');const numbers=[displayAdminNumber('M',item.reference),displayAdminNumber('S',item.request_id),...(item.refund_observations||[]).map(value=>displayAdminNumber('F',value.out_refund_no))];return(!keyword||raw.includes(keyword)||numbers.some(value=>value.toLowerCase().includes(keyword)))&&stateMatch&&dateMatch;});
  reportRows.replaceChildren();const table=document.createElement('table'),head=document.createElement('thead'),body=document.createElement('tbody'),headRow=document.createElement('tr');table.className='management-data-table';
  const columns=earnings?['订单号','分账单号','商家','接收方','分账金额（元）','回退金额（元）','待确认（元）','净额（元）','状态','操作']:refunds?['退款单号','订单号','用户','商家','退款金额（元）','退款状态','退款原因','申请时间','处理时间','操作']:['订单号','商家','门店','订单金额（元）','订单状态','操作'];for(const label of columns){const th=document.createElement('th');th.scope='col';th.textContent=label;headRow.append(th);}head.append(headRow);table.append(head,body);reportRows.append(table);if(!visibleRecords.length){const row=document.createElement('tr'),cell=document.createElement('td');cell.colSpan=columns.length;cell.className='report-empty';cell.textContent=r.records.length?'没有符合条件的记录':'当前条件下无记录';row.append(cell);body.append(row);}
  const openDetail=(item,keys,fieldValue)=>{if(revision!==reportViewRevision||reportRecord!==record)return;snapshotMode='detail';reportNext.hidden=true;snapshotDetail.replaceChildren();const card=document.createElement('article'),h=document.createElement('h3'),dl=document.createElement('dl'),back=document.createElement('button');card.className='community-record-card';h.textContent=refunds?'退款详情':earnings?'分账详情':'订单详情';card.append(h,dl);for(const [label,key]of keys)openPair(dl,label,fieldValue(key));if(refunds){openPair(dl,'订单退款状态',item.order_state==='SUCCESS'?'支付成功，仍可能存在部分退款':reportState(item.order_state));openPair(dl,'退款观测',item.refund_observation_status==='NO_RECORDED_VERIFIED_REFUND'?'未记录已签验退款事件，不等于未退款':'以下为原签验后存储观察，不是本轮重新验签或财务核销');for(const observation of item.refund_observations||[]){openPair(dl,'退款单号',displayAdminNumber('F',observation.out_refund_no)||'—');openPair(dl,'退款金额',money(observation.refund_minor,observation.currency));openPair(dl,'记录时间',Number.isInteger(observation.observed_at)?new Date(observation.observed_at*1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}):'—');openPair(dl,'状态',observation.finance_status==='UNCONFIRMED'?'未确认':reportState(observation.finance_status));}openPair(dl,'财务核销',item.finance_status==='UNCONFIRMED'?'未确认':reportState(item.finance_status));openPair(dl,'可用操作','仅查看，不执行退款或分账');}back.type='button';back.className='snapshot-detail-action';back.textContent=refunds?'返回退款观察列表':'返回列表';back.onclick=()=>{if(revision===reportViewRevision&&reportRecord===record)snapshotList();};snapshotDetail.append(card,back);snapshotDetail.hidden=false;reportRows.hidden=true;reportBack.hidden=true;syncSnapshotTitle();};
  const addRow=(values,item,keys,fieldValue)=>{const tr=document.createElement('tr');for(const value of values){const td=document.createElement('td');td.textContent=value;tr.append(td);}const action=document.createElement('td'),open=document.createElement('button');open.type='button';open.className='table-row-action';open.textContent=refunds?'查看退款观察详情':'查看';open.onclick=()=>openDetail(item,keys,fieldValue);action.append(open);tr.append(action);body.append(tr);};
  for(const item of visibleRecords){const keys=earnings?[['订单号','reference'],['分账单号','request_id'],['商家','merchant_id'],['接收方','receiver_id'],['待确认金额','pending_minor'],['规则编号','rule_id'],['规则版本','rule_version'],['分账金额','received_minor'],['回退金额','returned_minor'],['净额','net_minor'],['微信处理状态','provider_state'],['接收方状态','receiver_state'],['财务状态','finance_status']]:[['订单号','reference'],['用户','user_id'],['商家','merchant_id'],['门店','store_id'],['订单金额','amount_minor'],['订单状态','order_state'],['申请时间','created_at']];const numberPrefixes={reference:'M',order_reference:'M',request_id:'S',rule_id:'P',user_id:'U',merchant_id:'B',store_id:'D',receiver_id:'R'};const fieldValue=key=>numberPrefixes[key]?displayAdminNumber(numberPrefixes[key],item[key])||'—':key.endsWith('_minor')?money(item[key],r.currency):['provider_state','receiver_state','order_state','finance_status'].includes(key)?reportState(item[key]):Number.isInteger(item[key])&&key.endsWith('_at')?new Date(item[key]*1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}):reportValue(item[key]);if(earnings)addRow([fieldValue('reference'),fieldValue('request_id'),fieldValue('merchant_id'),fieldValue('receiver_id'),fieldValue('received_minor'),fieldValue('returned_minor'),fieldValue('pending_minor'),fieldValue('net_minor'),reportState(item.receiver_state||item.provider_state)],item,keys,fieldValue);else if(refunds){const observations=item.refund_observations?.length?item.refund_observations:[null];for(const observation of observations)addRow([displayAdminNumber('F',observation?.out_refund_no)||'—',fieldValue('reference'),fieldValue('user_id'),fieldValue('merchant_id'),money(observation?.refund_minor,observation?.currency),(item.order_state==='SUCCESS'?'支付成功，仍可能存在部分退款 · ':'')+reportState(observation?.finance_status||item.order_state),item.refund_observation_status==='NO_RECORDED_VERIFIED_REFUND'?'未记录已签验退款事件，不等于未退款':reportValue(item.reason),fieldValue('created_at'),Number.isInteger(observation?.observed_at)?new Date(observation.observed_at*1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}):'—'],item,keys,fieldValue);}else addRow([fieldValue('reference'),fieldValue('merchant_id'),fieldValue('store_id'),fieldValue('amount_minor')+'（'+item.amount_minor+'分）',fieldValue('order_state')],item,keys,fieldValue);}
  if(snapshotMode!=='overview')snapshotList();if(!earnings&&!refunds&&!r.records.length&&activeIndex===reportIndex&&pageTitle)pageTitle.textContent=reportPanel.querySelector('h2').textContent;
 };
 reportShow.addEventListener('click',()=>{if(!reportRecord)return;if(['community_earnings','community_refunds'].includes(reportRecord.operation)){snapshotKind=reportRecord.operation==='community_refunds'?'refund':'split';snapshotList();return;}reportCard.hidden=true;reportShow.hidden=true;reportDetail.hidden=false;});
 reportBack.addEventListener('click',()=>{snapshotMode='overview';snapshotDetail.hidden=true;reportRows.hidden=false;reportDetail.hidden=true;reportCard.hidden=false;reportShow.hidden=false;if(activeIndex===reportIndex&&pageTitle)pageTitle.textContent=reportPanel.querySelector('h2').textContent;});
 clearReport('请输入条件后查询');
 // COMMUNITY_SNAPSHOT_END

 // Page21: field cards use original scoped promotion responses, never link views as members.
 const promotionPanel=document.getElementById('listPromotions').closest('section'),promotionIndex=panels.indexOf(promotionPanel);
 promotionPanel.classList.add('community-promotion-panel');
 const promotionHeader=document.createElement('header');promotionHeader.className='management-page-header';const promotionHeaderCopy=document.createElement('div'),promotionEyebrow=document.createElement('span'),promotionHeading=document.createElement('h3'),promotionDescription=document.createElement('p');promotionEyebrow.className='management-page-eyebrow';promotionEyebrow.textContent='社区经营';promotionHeading.textContent='社区推广管理';promotionDescription.textContent='查看推广入口、有效状态与已认证去重参与；创建和状态修改仅在操作面板中展开。';promotionHeaderCopy.append(promotionEyebrow,promotionHeading,promotionDescription);promotionHeader.append(promotionHeaderCopy);
 const promotionStats=document.createElement('div');promotionStats.className='management-stats';const promotionStatNodes=new Map();for(const [key,label,note]of [['records','推广记录','尚未查询'],['active','有效推广','当前页统计'],['members','新增成员','已认证去重参与']]){const card=document.createElement('article'),caption=document.createElement('span'),value=document.createElement('strong'),small=document.createElement('small');card.className='management-stat';caption.textContent=label;value.textContent='—';small.textContent=note;card.append(caption,value,small);promotionStats.append(card);promotionStatNodes.set(key,{value,note:small});}promotionPanel.prepend(promotionHeader,promotionStats);
 const promotionQuery=document.createElement('div');promotionQuery.className='open-query';
 const promotionLabel=document.createElement('label');promotionLabel.textContent='社区编号';
 const promotionReference=document.createElement('input');promotionReference.id='promotionReference';promotionLabel.append(promotionReference);
 promotionReference.addEventListener('input',()=>{document.getElementById('reference').value=promotionReference.value;document.getElementById('reference').oninput();});
 promotionQuery.append(promotionLabel,document.getElementById('listPromotions'));
 const promotionHint=document.createElement('p');promotionHint.className='profile-hint';
 const promotionRows=document.createElement('div');promotionRows.className='promotion-records';
 const promotionDetail=document.createElement('div');promotionDetail.className='community-promotion-detail';promotionDetail.hidden=true;
 const promotionFields=document.createElement('dl'),promotionBack=document.createElement('button');promotionBack.type='button';promotionBack.textContent='返回推广记录';
 const promotionDetailHeading=document.createElement('h3');promotionDetailHeading.textContent='记录详情';promotionDetail.append(promotionDetailHeading,promotionFields,promotionBack);
 const promotionActions=document.createElement('details');promotionActions.className='open-actions';
 const promotionSummary=document.createElement('summary');promotionSummary.textContent='创建推广及更新状态';promotionActions.append(promotionSummary);
 for(const key of ['promotionScene','promotionTitle','promotionExpiry','promotionCode','promotionVersion','promotionState'])promotionActions.append(document.getElementById(key).closest('label'));
 promotionActions.append(document.getElementById('createPromotion'),document.getElementById('savePromotionState'));
 const promotionNote=document.createElement('p');promotionNote.className='profile-hint';promotionNote.textContent='请选择社区和推广状态。';promotionActions.append(promotionNote);
 promotionPanel.append(promotionQuery,promotionHint,promotionRows,promotionDetail,promotionActions);
 const expiry=value=>Number.isInteger(value)?new Date(value*1000).toISOString().replace('T',' ').replace('.000Z',' UTC'):'暂无有效时间';
 const promotionValue=(record,key)=>record[key]===undefined?'暂无数据':key==='expires_at'?expiry(record[key]):key==='status'?({ACTIVE:'有效',PAUSED:'已暂停'}[record[key]]||String(record[key])):String(record[key]);
 function clearPromotion(message){promotionActions.open=false;promotionRows.replaceChildren();promotionFields.replaceChildren();promotionRows.hidden=false;promotionDetail.hidden=true;promotionHint.textContent=message;for(const node of promotionStatNodes.values())node.value.textContent='—';promotionStatNodes.get('records').note.textContent='尚未查询';}
 function promotionDetails(record){promotionFields.replaceChildren();for(const [label,key]of [['小程序门店场景','scene'],['推广标题','title'],['到期时间','expires_at'],['推广码','id'],['当前版本','version'],['状态','status'],['新成员','new_members'],['已认证去重参与','authenticated_redemptions']])openPair(promotionFields,label,promotionValue(record,key));promotionRows.hidden=true;promotionDetail.hidden=false;}
 window.communityPromotionView=({type,record})=>{
  if(type==='identity-reset')promotionReference.value='';
  if(type==='saved'){clearPromotion('推广记录已保存。');promotionDetails(record);return;}
  if(type!=='listed'){clearPromotion(type==='loading'?'正在处理…':type==='error'?'操作失败，请重新查询。':'尚未查询推广记录');return;}
  clearPromotion('已读取当前页 '+record.result.records.length+' 条推广记录；统计为已认证去重参与，不是浏览量。');
  promotionStatNodes.get('records').value.textContent=String(record.result.records.length);promotionStatNodes.get('records').note.textContent='当前页记录';promotionStatNodes.get('active').value.textContent=String(record.result.records.filter(item=>item.status==='ACTIVE').length);promotionStatNodes.get('active').note.textContent='当前页有效状态';promotionStatNodes.get('members').value.textContent=String(record.result.records.reduce((sum,item)=>sum+(Number.isSafeInteger(item.new_members)?item.new_members:0),0));promotionStatNodes.get('members').note.textContent='当前页已认证去重';
  if(!record.result.records.length){const empty=document.createElement('p');empty.textContent='当前页没有推广记录；其他页及未读取范围不作推断。';promotionRows.append(empty);}
  for(const item of record.result.records){
   const card=document.createElement('article');card.className='community-record-card';const title=document.createElement('h3');title.textContent='记录列表 · 当前范围';const fields=document.createElement('dl');
   for(const [label,key]of [['小程序门店场景','scene'],['推广标题','title'],['到期时间','expires_at']])openPair(fields,label,promotionValue(item,key));
   openPair(fields,'列表说明','点击下方按钮查看完整资料。');card.append(title,fields);
   const show=document.createElement('button');show.type='button';show.className='open-detail-action';show.textContent='查看推广详情';show.addEventListener('click',()=>{if(record.select(item))promotionDetails(item);});promotionRows.append(card,show);
  }
 };
 promotionBack.addEventListener('click',()=>{promotionDetail.hidden=true;promotionRows.hidden=false;});
 clearPromotion('尚未查询推广记录');

 // Pages22/49: scoped original merchant-name projection; membership never implies payment admission.
 const memberPanel=document.getElementById('communityMerchantMembers'),memberIndex=panels.indexOf(memberPanel);
 memberPanel.querySelector(':scope > p')?.remove();
 memberPanel.classList.add('community-members-panel');
 const memberHeader=document.createElement('header');memberHeader.className='management-page-header';const memberHeaderCopy=document.createElement('div'),memberEyebrow=document.createElement('span'),memberHeading=document.createElement('h3'),memberDescription=document.createElement('p');memberEyebrow.className='management-page-eyebrow';memberEyebrow.textContent='商家管理';memberHeading.textContent='社区商家';memberDescription.textContent='';memberHeaderCopy.append(memberEyebrow,memberHeading,memberDescription);memberHeader.append(memberHeaderCopy);
 const memberStats=document.createElement('div');memberStats.className='management-stats';const memberStatNodes=new Map();for(const [key,label,note]of [['records','参与商家','尚未查询'],['signed','微信签约完成','仅签验查询记录'],['unknown','待核验渠道','不从成员关系推断']]){const card=document.createElement('article'),caption=document.createElement('span'),value=document.createElement('strong'),small=document.createElement('small');card.className='management-stat';caption.textContent=label;value.textContent='—';small.textContent=note;card.append(caption,value,small);memberStats.append(card);memberStatNodes.set(key,{value,note:small});}memberPanel.append(memberStats);
 const memberFilters=document.createElement('div'),memberKeywordLabel=document.createElement('label'),memberKeyword=document.createElement('input'),memberStateLabel=document.createElement('label'),memberState=document.createElement('select'),memberFilterButton=document.createElement('button');memberFilters.className='management-filter-bar';memberKeyword.type='search';memberKeyword.placeholder='商家名称或账号编号';memberKeywordLabel.textContent='商家关键词';memberKeywordLabel.append(memberKeyword);memberStateLabel.textContent='签约状态';for(const [value,label]of [['ALL','全部状态'],['SIGNED','微信签约完成'],['UNKNOWN','待核验渠道']]){const option=document.createElement('option');option.value=value;option.textContent=label;memberState.append(option);}memberStateLabel.append(memberState);memberFilterButton.type='button';memberFilterButton.textContent='查询';memberFilterButton.className='primary-action';memberFilters.append(memberKeywordLabel,memberStateLabel,memberFilterButton);memberPanel.append(memberFilters);
 const memberQuery=document.createElement('div');memberQuery.className='open-query';memberQuery.append(document.getElementById('memberCommunityReference').closest('label'),document.getElementById('queryMerchantMembers'));
 const memberHint=document.createElement('p');memberHint.className='profile-hint';
 const memberRows=document.createElement('div');memberRows.className='member-records';
 const memberDetail=document.createElement('div');memberDetail.className='community-member-detail';memberDetail.hidden=true;
 const memberFields=document.createElement('dl'),memberBack=document.createElement('button'),memberRefresh=document.createElement('button');memberBack.type='button';memberBack.textContent='返回社区商家列表';memberRefresh.type='button';memberRefresh.textContent='重新查询当前社区';const memberDetailHeading=document.createElement('h3');memberDetailHeading.textContent='社区商家详情';memberDetail.append(memberDetailHeading,memberFields,memberBack,memberRefresh);
 memberPanel.append(memberQuery,memberHint,memberRows,memberDetail);
 function memberName(item){
  if(item.merchant_name_status==='MATCHED'&&typeof item.merchant_name==='string'&&item.merchant_name)return item.merchant_name;
  if(item.merchant_name_status==='MULTIPLE'&&Array.isArray(item.merchant_names))return '多个门店：'+item.merchant_names.filter(v=>typeof v==='string').join('、');
  return ({NO_PROFILE:'商家资料尚未建立',NO_ADMITTED_MAPPING:'暂无已准入商家资料',MAPPING_UNAVAILABLE:'商家资料当前不可用'}[item.merchant_name_status]||'商家名称未填写');
 }
 function memberWechat(item){
  if(item.wechat_status_source!=='SIGNED_PROVIDER_QUERY')return item.wechat_status_source==='MULTIPLE_MERCHANT_WORKSPACES'?'多个门店，签约状态需分别核验':'签约状态待核验';
  const states={APPLYMENT_STATE_EDITTING:'待完善资料',APPLYMENT_STATE_AUDITING:'微信审核中',APPLYMENT_STATE_REJECTED:'微信已驳回',APPLYMENT_STATE_TO_BE_CONFIRMED:'待确认',APPLYMENT_STATE_TO_BE_SIGNED:'待签约',APPLYMENT_STATE_SIGNING:'签约中',APPLYMENT_STATE_FINISHED:'微信进件签约已完成',APPLYMENT_STATE_CANCELED:'已取消'};
  return states[item.wechat_status]?states[item.wechat_status]:'未核验的渠道状态';
 }
 const memberColumns=['商家编号','商家名称','门店名称','所属社区','分账参与状态','微信签约状态','累计分账金额','最近分账时间','经营状态','操作'];
 function emptyMemberTable(message){const table=document.createElement('table'),head=document.createElement('thead'),headRow=document.createElement('tr'),body=document.createElement('tbody'),row=document.createElement('tr'),cell=document.createElement('td');table.className='member-record-table';for(const label of memberColumns){const th=document.createElement('th');th.textContent=label;headRow.append(th);}head.append(headRow);cell.colSpan=memberColumns.length;cell.textContent=message;row.append(cell);body.append(row);table.append(head,body);memberRows.append(table);}
 function clearMembers(message){memberRows.replaceChildren();memberFields.replaceChildren();memberRows.hidden=false;memberDetail.hidden=true;memberHint.textContent=message;emptyMemberTable('请设置条件后查询');for(const node of memberStatNodes.values())node.value.textContent='—';memberStatNodes.get('records').note.textContent='等待查询';}
 const memberCommunityLabel=document.createElement('label'),memberCommunity=document.createElement('select');
 memberCommunityLabel.textContent='社区';memberCommunityLabel.append(memberCommunity);memberFilters.insertBefore(memberCommunityLabel,memberFilterButton);
 memberCommunity.replaceChildren(new Option('请选择社区',''));
 let memberLoadRevision=0;
 async function loadMemberCommunities(){
  const context=homeContext, ticket=++memberLoadRevision, previous=memberCommunity.value;
  memberCommunity.replaceChildren(new Option('正在读取社区…',''));memberCommunity.disabled=true;
  try{
   const items=await window.communityReportCommunities();
   if(ticket!==memberLoadRevision||context!==homeContext||activeIndex!==memberIndex)return;
   memberCommunity.replaceChildren(new Option(items.length?'请选择社区':'没有可查社区',''),...items.map(item=>new Option(item.name,item.id)));
   memberCommunity.disabled=!items.length;
   memberCommunity.value=items.some(item=>item.id===previous)?previous:items.length===1?items[0].id:'';
   if(items.length===1)queryMembers();
  }catch(_){if(ticket===memberLoadRevision&&context===homeContext&&activeIndex===memberIndex)memberCommunity.replaceChildren(new Option('读取社区失败，请重新打开页面',''));}
 }
 let memberSnapshot=null;
 function queryMembers(){
  if(!memberCommunity.value){clearMembers('请先选择要查询的社区。');return;}
  const field=document.getElementById('memberCommunityReference');
  field.value=memberCommunity.value;
  field.dispatchEvent(new Event('input'));
  document.getElementById('queryMerchantMembers').click();
 }memberFilterButton.addEventListener('click',queryMembers);memberKeyword.addEventListener('keydown',event=>{if(event.key==='Enter'){event.preventDefault();queryMembers();}});
 window.communityMerchantMembersView=({type,record,filtered=false})=>{
  if(type==='identity-reset')document.getElementById('memberCommunityReference').value='';
  if(type!=='listed'){clearMembers(type==='loading'?'正在查询参与分账商家…':type==='error'?'查询失败，请重试。':'请设置条件后查询');return;}
  if(!filtered)memberSnapshot=record;const keyword=memberKeyword.value.trim().toLowerCase(),state=memberState.value,visible=record.result.records.filter(item=>(!keyword||[memberName(item),item.user_id].join(' ').toLowerCase().includes(keyword))&&(state==='ALL'||state==='SIGNED'&&item.wechat_status_source==='SIGNED_PROVIDER_QUERY'&&item.wechat_status==='APPLYMENT_STATE_FINISHED'||state==='UNKNOWN'&&item.wechat_status_source!=='SIGNED_PROVIDER_QUERY'));clearMembers('当前筛选显示 '+visible.length+' 家参与分账商家。');memberRows.replaceChildren();
  memberStatNodes.get('records').value.textContent=String(visible.length);memberStatNodes.get('records').note.textContent='当前筛选商家';memberStatNodes.get('signed').value.textContent=String(visible.filter(item=>item.wechat_status_source==='SIGNED_PROVIDER_QUERY'&&item.wechat_status==='APPLYMENT_STATE_FINISHED').length);memberStatNodes.get('unknown').value.textContent=String(visible.filter(item=>item.wechat_status_source!=='SIGNED_PROVIDER_QUERY').length);
  const table=document.createElement('table'),head=document.createElement('thead'),headRow=document.createElement('tr'),body=document.createElement('tbody');table.className='member-record-table';for(const label of memberColumns){const th=document.createElement('th');th.textContent=label;headRow.append(th);}head.append(headRow);table.append(head,body);
  if(!visible.length){const row=document.createElement('tr'),empty=document.createElement('td');empty.colSpan=10;empty.textContent=record.result.has_more?'本页暂无符合条件的商家，可继续查询下一页':'暂无符合条件的社区商家';row.append(empty);body.append(row);}
  for(const item of visible){const row=document.createElement('tr'),updated=Number.isInteger(item.updated_at)?new Date(item.updated_at*1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}):'—',name=memberName(item),stores=Array.isArray(item.merchant_store_names)&&item.merchant_store_names.length?item.merchant_store_names.join('、'):name,business=({ACTIVE:'营业中',PAUSED:'已暂停',MULTIPLE:'多门店状态',UNKNOWN:'待核验'}[item.business_status]||'待核验');for(const value of [item.user_id,name,stores,record.community_id,'已参与',memberWechat(item),Number.isSafeInteger(item.completed_split_minor)?'¥'+(item.completed_split_minor/100).toFixed(2):'—',Number.isInteger(item.last_split_at)?new Date(item.last_split_at*1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}):'—',business]){const td=document.createElement('td');td.textContent=value||'—';row.append(td);}const actionCell=document.createElement('td'),show=document.createElement('button');show.type='button';show.className='table-action';show.textContent='查看';show.addEventListener('click',()=>{if(!record.select())return;memberFields.replaceChildren();for(const pair of [['商家名称',name],['门店名称',stores],['商家账号编号',item.user_id],['关系类型','社区分账商家'],['所属范围','当前社区 '+record.community_id],['累计分账',Number.isSafeInteger(item.completed_split_minor)?'¥'+(item.completed_split_minor/100).toFixed(2):'—'],['经营状态',business],['关系更新时间',updated],['微信进件与签约',memberWechat(item)],['渠道记录时间',item.wechat_status_source==='SIGNED_PROVIDER_QUERY'&&Number.isInteger(item.wechat_observed_at)?new Date(item.wechat_observed_at*1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}):'暂无记录']])openPair(memberFields,...pair);memberRows.hidden=true;memberDetail.hidden=false;});actionCell.append(show);row.append(actionCell);body.append(row);}
  memberRows.append(table);
 };
 memberBack.addEventListener('click',()=>{memberDetail.hidden=true;memberRows.hidden=false;});memberRefresh.addEventListener('click',queryMembers);clearMembers('请设置条件后查询');

 // Insert before select() in the original admin shell. Reuse original controls, not copies.
 const receiverPanel=document.getElementById('receiverRelations'),receiverIndex=panels.indexOf(receiverPanel);
 receiverPanel.classList.add('community-receiver-panel');
 const receiverHint=document.createElement('p');receiverHint.className='profile-hint';
 const receiverRows=document.createElement('div'),receiverDetail=document.createElement('article');receiverRows.className='receiver-records';receiverDetail.className='community-receiver-detail';receiverDetail.hidden=true;
 const receiverFields=document.createElement('dl'),receiverBack=document.createElement('button');receiverBack.type='button';receiverBack.className='platform-order-button';receiverBack.textContent='返回接收关系列表';receiverBack.hidden=true;const receiverDetailTitle=document.createElement('h3');receiverDetailTitle.textContent='记录详情';receiverDetail.append(receiverDetailTitle,receiverFields);
 const receiverActions=document.createElement('details');receiverActions.className='open-actions';const receiverSummary=document.createElement('summary');receiverSummary.textContent='接收关系配置';receiverActions.append(receiverSummary);
 const receiverQueryControls=document.createElement('details'),receiverQuerySummary=document.createElement('summary');receiverQueryControls.className='receiver-query-controls open-actions';receiverQueryControls.open=true;receiverQuerySummary.textContent='查询接收关系';receiverQueryControls.append(receiverQuerySummary);
 const receiverQuery=document.createElement('div');receiverQuery.className='open-query';receiverQuery.append(document.getElementById('receiverCommunityReference').closest('label'),document.getElementById('receiverWorkspace').closest('label'),document.getElementById('listReceiverRelations'));
 receiverActions.append(document.getElementById('receiverId').closest('label'),document.getElementById('receiverVersion').closest('label'),document.getElementById('readReceiverRelation'),document.getElementById('bindReceiver'));
 const receiverNotice=document.createElement('p');receiverNotice.textContent='保存后仅影响新分账规则；不会执行资金操作。';receiverActions.append(receiverNotice);
 const receiverReference=receiverQuery.querySelector('#receiverCommunityReference');
 const receiverWorkspaceField=receiverQuery.querySelector('#receiverWorkspace');
 if(receiverWorkspaceField)receiverWorkspaceField.placeholder='请选择已授权的财务工作区';
 const receiverCommunityLabel=document.createElement('label');receiverCommunityLabel.textContent='社区';
 const receiverCommunitySelect=document.createElement('select');receiverCommunityLabel.append(receiverCommunitySelect);
 receiverCommunityLabel.hidden=true;receiverQuery.prepend(receiverCommunityLabel);
 const receiverCommunityPrompt=(text,choices=[])=>{
  receiverCommunitySelect.replaceChildren(new Option(text,''));
  for(const item of choices)receiverCommunitySelect.add(new Option(item.name,item.id));
  receiverCommunitySelect.disabled=choices.length===0;
 };
 receiverCommunitySelect.onchange=()=>{
  receiverReference.value=receiverCommunitySelect.value;
  receiverReference.dispatchEvent(new Event('input',{bubbles:true}));
 };
 async function loadReceiverCommunities(){
  const context=homeContext;
  receiverCommunityPrompt('正在读取社区…');
  try{
   const records=(await window.communityReportCommunities()).filter(item=>item.state==='APPROVED');
   if(homeContext!==context||activeIndex!==receiverIndex)return;
   receiverCommunityPrompt(records.length?'请选择社区':'没有已通过的社区',records);
   receiverCommunitySelect.value=receiverReference.value;
   if(!receiverCommunitySelect.value)receiverReference.value='';
  }catch(_){
   if(homeContext===context&&activeIndex===receiverIndex){receiverCommunityPrompt('读取失败，请重新打开页面');receiverReference.value='';}
  }
 }
 receiverQueryControls.append(receiverQuery);reportConfig.hidden=true;receiverPanel.append(receiverHint,receiverRows,document.getElementById('moreReceiverRelations'),receiverDetail,receiverBack,receiverQueryControls,receiverActions);
 const receiverDirectory=window.CommunityReceiverDirectoryUI?.mount(receiverPanel,window.communityReceiverDirectoryRequest,window.communityReceiverDirectoryContext);
 // Original receiver/configuration panel: owner-selected community/default maximum.
 const donationModeLabel=document.createElement('label'),donationMode=document.createElement('select');donationModeLabel.textContent='配置类型';for(const [value,title] of [['LOCAL','本地业务默认设置'],['PROVIDER','已配置支付服务商']]){const option=document.createElement('option');option.value=value;option.textContent=title;donationMode.append(option);}donationMode.value='LOCAL';donationModeLabel.append(donationMode);
 const donationPanel=document.createElement('section'),donationHeading=document.createElement('h3'),donationInfo=document.createElement('p'),donationReceiverLabel=document.createElement('label'),donationReceiver=document.createElement('input'),donationRateLabel=document.createElement('label'),donationRate=document.createElement('input'),donationRead=document.createElement('button'),donationSave=document.createElement('button'),donationStatus=document.createElement('p');
 donationPanel.className='community-donation-settings';donationHeading.textContent='社区爱心捐助设置';donationInfo.textContent='本地设置只使用上方选定的已审核社区，无需填写支付服务商或接收方。已有支付配置可选择服务商模式，沿用原参数。后台比例同时作为后续新客户的默认值与最高值；新客户可填0及范围内的值。已有客户及其未来新订单继续按原比例执行。';donationReceiverLabel.textContent='原已准入接收方编号';donationReceiverLabel.append(donationReceiver);donationRateLabel.textContent='默认 / 最高捐助比例（%）';donationRate.type='number';donationRate.min='0';donationRate.max='100';donationRate.step='0.01';donationRateLabel.append(donationRate);donationRead.type=donationSave.type='button';donationRead.textContent='读取捐助设置';donationSave.textContent='保存捐助设置';donationStatus.setAttribute('role','status');donationReceiverLabel.hidden=true;donationPanel.append(donationHeading,donationInfo,donationModeLabel,donationReceiverLabel,donationRateLabel,donationRead,donationSave,donationStatus);receiverPanel.append(donationPanel);
 let donationUiGeneration=0,donationUiVersion=0,donationUiLoaded=false,donationUiBusy=false,donationUiScope=null;
 const donationScope=()=>{const c=window.communityReceiverDirectoryContext();return donationMode.value==='LOCAL'?{community_id:c.community_id}:{community_id:c.community_id,provider_workspace:c.provider_workspace};};
 function resetDonationUi(){donationUiGeneration++;donationUiVersion=0;donationUiLoaded=false;donationUiBusy=false;donationUiScope=null;donationReceiver.value=donationRate.value='';donationRate.max='100';donationReceiverLabel.hidden=donationMode.value==='LOCAL';donationStatus.textContent='';donationRead.disabled=donationSave.disabled=false;}
 function showDonationUi(record){const settings=record.settings;donationUiVersion=settings?.version||0;donationUiLoaded=true;donationUiScope=JSON.stringify(donationScope());donationReceiver.value=settings?.receiver_id||'';donationRate.value=settings?String(settings.maximum_bps/100):'';donationRate.max=Number.isSafeInteger(record.provider_maximum_bps)?String(record.provider_maximum_bps/100):'100';donationStatus.textContent=settings?'当前默认和最高比例 '+(settings.maximum_bps/100)+'%，设置版本 '+settings.version+'；商家实际选择另行保存。':(donationMode.value==='LOCAL'?'尚未配置，请为选定社区设置新客户默认比例。':'尚未配置，请选择原已准入接收方并设置比例。');if(record.payment_configuration_pending===true||donationMode.value==='LOCAL')donationStatus.textContent+=' 本地业务默认值不代表微信支付或分账已开通；支付配置需另行完成。';}
 async function donationUiRequest(save){if(donationUiBusy)return;const scope=donationScope(),key=JSON.stringify(scope),gen=donationUiGeneration;if(save&&(!donationUiLoaded||donationUiScope!==key)){donationStatus.textContent='请先读取当前社区及工作区的捐助设置。';return;}const maximum=Math.round(Number(donationRate.value)*100);if(save&&(donationRate.value.trim()===''||!Number.isSafeInteger(maximum)||maximum<0||maximum>Number(donationRate.max)*100)){donationStatus.textContent='请填写0至已核最高比例范围内的数值。';return;}donationUiBusy=true;donationRead.disabled=donationSave.disabled=true;try{const result=await window.communityReceiverDirectoryRequest(save?'community_donation_save':'community_donation_read',save?{...scope,...(donationMode.value==='LOCAL'?{}:{receiver_id:donationReceiver.value.trim()}),maximum_bps:maximum,expected_version:donationUiVersion}:scope);if(gen!==donationUiGeneration||key!==JSON.stringify(donationScope()))return;showDonationUi(result);if(save)donationStatus.textContent+=' 已保存，仅影响后续新客户；已有客户及其未来订单比例不变。';}catch(error){if(gen===donationUiGeneration){donationUiLoaded=false;donationStatus.textContent='操作未确认，请重新读取核实；不会自动重发。';}}finally{if(gen===donationUiGeneration){donationUiBusy=false;donationRead.disabled=donationSave.disabled=false;}}}
 donationMode.onchange=()=>resetDonationUi();
 donationRead.onclick=()=>donationUiRequest(false);donationSave.onclick=()=>donationUiRequest(true);
 window.communityReceiverDirectoryReset=()=>{receiverDirectory?.reset();resetDonationUi();};

 const workspaceText=r=>r.provider_workspace_status==='LEGACY_NOT_RECORDED'?'历史记录未保存管理范围':typeof r.provider_workspace==='string'?r.provider_workspace:'未返回';
 const receiverPairs=r=>[['财务管理范围',workspaceText(r)],['本次查询范围',r.requested_provider_workspace||'待确认'],['接收方编号',r.receiver_id],['当前版本',r.version],['适用范围','新分账规则']];
 function syncReceiverTitle(){if(activeIndex===receiverIndex&&pageTitle)pageTitle.textContent=receiverPanel.querySelector('h2').textContent+(receiverDetail.hidden?'':' · 详情');}
 function clearReceiverUi(message){receiverRows.replaceChildren();receiverFields.replaceChildren();receiverDetail.hidden=true;receiverBack.hidden=true;receiverRows.hidden=false;receiverHint.textContent=message;syncReceiverTitle();}
 window.communityReceiverView=({type,record})=>{
  if(type==='identity-reset'||type==='error')receiverActions.open=false;
  if(type==='detail'||type==='saved'){receiverActions.open=false;clearReceiverUi(type==='saved'?'接收关系已保存。':'已读取接收关系。');for(const pair of receiverPairs(record))openPair(receiverFields,...pair);receiverDetail.hidden=false;receiverBack.hidden=false;receiverRows.hidden=true;syncReceiverTitle();return;}
  if(type!=='listed'){if(type==='error'||type==='reset')receiverQueryControls.open=true;clearReceiverUi(type==='error'?'操作失败，请重试。':type==='loading'?'正在查询接收关系…':'尚未查询接收关系');return;}
  receiverQueryControls.open=false;clearReceiverUi('已读取当前扫描页 '+record.result.records.length+' 条；不是全部关系汇总。');
  if(!record.result.records.length){const p=document.createElement('p');p.textContent=record.result.has_more?'本扫描页没有可显示关系，仍有下一页。':'本页没有可显示关系；不自动推定可用初始版本。';receiverRows.append(p);}
  for(const item of record.result.records){const card=document.createElement('article');card.className='community-record-card';const title=document.createElement('h3');title.textContent='记录列表 · 当前范围';const fields=document.createElement('dl');for(const pair of receiverPairs(item))openPair(fields,...pair);card.append(title,fields);const show=document.createElement('button');show.type='button';show.className='open-detail-action';show.textContent='查看接收关系详情';show.addEventListener('click',()=>record.select(item));receiverRows.append(card,show);}
 };
 receiverBack.addEventListener('click',()=>window.communityReceiverReturn());
 clearReceiverUi('尚未查询接收关系');

 // PLATFORM_ORDER_CARDS_BEGIN: original platform_orders only, no provider actions.
 const platformResult=document.getElementById('platformViewResult'),platformPanel=platformResult.closest('section');
 platformPanel.classList.add('platform-orders-panel');
 const orderQuery=document.createElement('details'),orderSummary=document.createElement('summary');orderSummary.textContent='运营查询与筛选';orderQuery.append(orderSummary);
 for(const id of ['platformView','platformOrderStatus'])orderQuery.append(document.getElementById(id).closest('label'));
 orderQuery.append(document.getElementById('readPlatformView'));
 const orderTitle=document.createElement('h3'),orderHint=document.createElement('p'),orderRows=document.createElement('div'),orderDetail=document.createElement('div'),orderBack=document.createElement('button');
 orderTitle.textContent='支付证据';orderRows.className='platform-order-rows';orderDetail.className='platform-order-detail';orderBack.textContent='返回原列表';orderBack.type='button';orderBack.className='platform-order-button';
 platformPanel.append(orderTitle,orderHint,orderRows,orderDetail,orderBack,document.getElementById('morePlatformView'),platformResult,orderQuery);
 let orderViewRevision=0;
 function syncOrderPageTitle(){platformPanel.querySelector('h2').hidden=document.getElementById('platformView').value==='platform_orders';orderTitle.hidden=true;if(!pageTitle||activeIndex!==panels.indexOf(platformPanel))return;pageTitle.textContent=document.getElementById('platformView').value==='platform_orders'?orderTitle.textContent:platformPanel.querySelector('h2').textContent;}
 function clearOrderView(message){orderViewRevision++;orderRows.replaceChildren();orderDetail.replaceChildren();orderRows.hidden=false;orderDetail.hidden=true;orderBack.hidden=true;orderTitle.textContent='支付证据';orderHint.textContent=message;platformResult.hidden=false;syncOrderPageTitle();}
 const orderValue=v=>v===undefined||v===null?'暂无数据':String(v);
 function orderFields(r,detail){const scope=r.scope||{};const state=({PENDING:'待处理',SUCCESS:'支付成功',FAILED:'支付失败',CANCELLED:'已取消',REFUNDED:'已退款'}[r.order_state]||'状态待确认'),money=Number.isSafeInteger(r.amount_minor)&&typeof r.currency==='string'&&r.currency?(r.currency==='CNY'?'¥':'')+(r.amount_minor/100).toFixed(2)+' '+r.currency:'金额未返回';const fields=[['订单号',displayAdminNumber('M',r.reference)],['商家',orderValue(scope.merchant_id)],['门店',orderValue(scope.store_id)],['订单金额',money],['订单状态',state],['支付状态',r.payment_evidence?'已核验':'待核验'],['核销状态',r.finance_status==='UNCONFIRMED'?'未确认':r.finance_status]];
  if(detail)fields.push(['租户',orderValue(scope.tenant_id)],['支付证据',r.payment_evidence||'当前未返回已验证支付证据；不据此断言未支付']);return fields;}
 function orderCard(title,fields){const card=document.createElement('article'),h=document.createElement('h3'),dl=document.createElement('dl');card.className='platform-order-card';h.textContent=title;card.append(h);for(const [label,value]of fields){const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=orderValue(value);dl.append(dt,dd);}card.append(dl);return card;}
 window.communityPlatformOrdersView=({type,record,current})=>{
  clearOrderView('请选择订单并查询。');
  const orders=type==='listed'||document.getElementById('platformView').value==='platform_orders';orderTitle.hidden=true;orderHint.hidden=!orders;orderRows.hidden=!orders;
  if(type!=='listed')return;
  const revision=orderViewRevision;platformResult.hidden=true;
  orderHint.textContent=record.coverage_complete===false?'部分商家资料暂不可用；当前仅显示可查看订单。':'当前可查看订单。';
  if(!Array.isArray(record.records)){clearOrderView('本次记录格式未确认，请重新读取；不会把错误显示为空列表。');return;}
  if(!record.records.length){orderRows.textContent=record.has_more?'当前扫描页没有可显示订单，仍有下一页。':'当前筛选没有可显示订单。';return;}
  for(const r of record.records){const card=orderCard('记录列表 · 当前范围',orderFields(r,false)),show=document.createElement('button');show.type='button';show.className='platform-order-button';show.textContent='查看支付证据详情';
   show.onclick=()=>{if(revision!==orderViewRevision||!current())return;orderRows.hidden=true;orderDetail.replaceChildren(orderCard('记录详情',orderFields(r,true)));orderDetail.hidden=false;orderBack.hidden=false;orderTitle.textContent='支付证据详情';syncOrderPageTitle();};orderRows.append(card,show);}
  orderBack.onclick=()=>{if(revision!==orderViewRevision||!current())return;orderDetail.replaceChildren();orderDetail.hidden=true;orderRows.hidden=false;orderBack.hidden=true;orderTitle.textContent='支付证据';syncOrderPageTitle();};
 };
 clearOrderView('请选择订单并查询。');
 // PLATFORM_ORDER_CARDS_END

 // PLATFORM_COMMUNITY_REVIEW_BEGIN: original list/status/review only.
 const reviewPanel=document.getElementById('review').closest('section'),reviewIndex=panels.indexOf(reviewPanel);
 reviewPanel.classList.add('platform-review-panel');
 const reviewQuery=document.createElement('details'),reviewSummary=document.createElement('summary');reviewSummary.textContent='社区筛选与查询';reviewQuery.append(reviewSummary,document.getElementById('pending'),document.getElementById('directoryStatus').closest('label'),document.getElementById('listDirectory'));
 const reviewHint=document.createElement('p'),reviewRows=document.createElement('div'),reviewDetail=document.createElement('div'),reviewEditor=document.createElement('div'),reviewBack=document.createElement('button'),reviewEdit=document.createElement('button'),reviewRead=document.createElement('button'),reviewMore=document.createElement('button');
 reviewRows.className='platform-review-rows';reviewDetail.className='platform-review-detail';reviewEditor.className='platform-review-editor';reviewBack.textContent='返回社区列表';reviewEdit.textContent='打开原审核界面';reviewRead.textContent='回读当前社区'+'版本';reviewMore.textContent='下一页社区记录';for(const b of [reviewBack,reviewEdit,reviewRead,reviewMore]){b.type='button';b.className='platform-review-button';}
 reviewEditor.append(document.getElementById('decision').closest('label'),document.getElementById('opinion').closest('label'),document.getElementById('review'));
 reviewPanel.append(reviewHint,reviewRows,reviewDetail,reviewEditor,reviewBack,reviewEdit,reviewRead,reviewMore,reviewQuery);
 const platformCommunityActions=document.createElement('div');
 const platformCommunityCreate=document.createElement('button');
 const platformCommunityEdit=document.createElement('button');
 const platformCommunityPause=document.createElement('button');
 const platformCommunityForm=document.createElement('form');
 const platformCommunitySave=document.createElement('button');
 const platformCommunityMessage=document.createElement('p');
 platformCommunityActions.className='profile-actions';
 platformCommunityActions.hidden=platformCommunityForm.hidden=true;
 for(const [button,label] of [[platformCommunityCreate,'新增社区'],[platformCommunityEdit,'编辑并启用'],[platformCommunityPause,'停用社区']]){
  button.type='button';button.textContent=label;platformCommunityActions.append(button);
 }
 platformCommunityCreate.className='primary-action';
 platformCommunityEdit.hidden=platformCommunityPause.hidden=true;
 platformCommunityMessage.setAttribute('role','status');
 platformCommunityMessage.hidden=true;
 new MutationObserver(()=>{platformCommunityMessage.hidden=!platformCommunityMessage.textContent.trim();})
   .observe(platformCommunityMessage,{childList:true,characterData:true,subtree:true});

 const platformCommunityFields=new Map();
 for(const [key,label,limit] of [['name','社区名称',120],['description','社区介绍',2000],['contact_name','联系人姓名',80],['contact_phone','联系电话',32]]){
  const wrapper=document.createElement('label');
  const input=document.createElement(key==='description'?'textarea':'input');
  wrapper.textContent=label;input.maxLength=limit;input.required=key==='name';
  if(key==='contact_phone')input.type='tel';
  if(key==='contact_name')input.autocomplete='name';
  wrapper.append(input);platformCommunityForm.append(wrapper);platformCommunityFields.set(key,input);
 }
 platformCommunitySave.type='submit';platformCommunitySave.className='primary-action';platformCommunitySave.textContent='保存并启用';
 platformCommunityForm.append(platformCommunitySave);
 reviewPanel.prepend(platformCommunityActions,platformCommunityForm,platformCommunityMessage);
 let platformCommunityTarget=null,platformCommunitySaving=false;
 function showPlatformCommunityForm(record){
  if(platformCommunitySaving)return;
  platformCommunityTarget=record;
  platformCommunityMessage.textContent='';
  for(const [key,input] of platformCommunityFields)input.value=record?.[key]||'';
  platformCommunityForm.hidden=false;platformCommunityFields.get('name').focus();
 }
 async function writePlatformCommunity(operation,params){
  if(platformCommunitySaving)return;
  platformCommunitySaving=true;
  for(const button of [platformCommunitySave,platformCommunityCreate,platformCommunityEdit,platformCommunityPause])button.disabled=true;
  const revision=reviewRevision;
  try{
   const record=await window.communityPlatformDirectoryWrite(operation,params);
   if(revision!==reviewRevision)return;
   document.getElementById('directoryStatus').value='ALL';
   await document.getElementById('listDirectory').onclick();
   if(homeContext?.platformDirectoryWorkspace&&activeIndex===reviewIndex){
    platformCommunityMessage.textContent=record.name+(operation==='platform_save'?'已保存并启用。':'已停用。');
   }
  }catch(error){
   if(revision===reviewRevision)platformCommunityMessage.textContent=({COMMUNITY_NAME_EXISTS:'已存在同名社区。',COMMUNITY_VERSION_CONFLICT:'资料已更新，请重新打开最新记录。'})[error.message]||'操作未确认，请刷新社区列表核对。';
  }finally{
   platformCommunitySaving=false;
   for(const button of [platformCommunitySave,platformCommunityCreate,platformCommunityEdit,platformCommunityPause])button.disabled=false;
  }
 }
 platformCommunityCreate.onclick=()=>showPlatformCommunityForm(null);
 platformCommunityEdit.onclick=()=>{if(reviewRecord)showPlatformCommunityForm(reviewRecord);};
 platformCommunityPause.onclick=()=>{
  if(reviewRecord?.state!=='APPROVED'||!window.confirm('停用此社区？已有交易记录仍可查，新申请将无法选择该社区。'))return;
  void writePlatformCommunity('platform_pause',{community_id:reviewRecord.id,expected_version:reviewRecord.version});
 };
 platformCommunityForm.onsubmit=event=>{
  event.preventDefault();
  const record=platformCommunityTarget;
  const fields=Object.fromEntries(Array.from(platformCommunityFields,([key,input])=>[key,input.value]));
  void writePlatformCommunity('platform_save',{...fields,community_id:record?.id??'',expected_version:record?.version??0});
 };
 let reviewSnapshot=null,reviewRecord=null,reviewReadCurrent=null,reviewRevision=0,reviewMode='list';
 const reviewState=s=>({DRAFT:'草稿',PENDING:'待审核',APPROVED:'已通过',CORRECTION:'待补充资料',REJECTED:'已驳回',PAUSED:'已暂停'}[s]||String(s));
 function reviewFields(r,detail){if(!detail)return [['社区名称',r.name],['社区状态',reviewState(r.state)],].filter(Boolean);const fields=[['社区状态',reviewState(r.state)],['审核决定',['APPROVED','CORRECTION','REJECTED','PAUSED'].includes(r.state)?reviewState(r.state):'尚未形成审核决定'],['审核意见',r.opinion||'暂无审核意见']];if(detail)fields.push(['社区编号',r.id],['社区名称',r.name],['社区介绍',r.description],['联系人及联系方式',r.contact],['当前版本',r.version]);return fields;}
 function reviewCard(title,record,detail){const card=document.createElement('article'),h=document.createElement('h3'),dl=document.createElement('dl');card.className='community-record-card';h.textContent=title;card.append(h,dl);for(const [label,value]of reviewFields(record,detail)){const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=value===undefined||value===null?'未填写':String(value);dl.append(dt,dd);}return card;}
 function syncReviewTitle(){if(activeIndex!==reviewIndex)return;reviewPanel.querySelector('h2').hidden=true;if(pageTitle)pageTitle.textContent=reviewMode==='detail'?'社区审核 · 详情':reviewMode==='edit'?'社区审核 · 审核界面':'全部社区';}
 function clearReview(message){reviewRevision++;reviewSnapshot=null;reviewRecord=null;reviewReadCurrent=null;reviewMode='list';reviewRows.replaceChildren();reviewDetail.replaceChildren();reviewEditor.hidden=true;reviewRows.hidden=false;reviewDetail.hidden=true;for(const b of [reviewBack,reviewEdit,reviewRead,reviewMore])b.hidden=true;reviewHint.textContent=message;reviewHint.hidden=!message;syncReviewTitle();}
 function showReviewList(){reviewRevision++;const revision=reviewRevision;reviewMode='list';reviewRows.replaceChildren();reviewRows.hidden=false;reviewDetail.hidden=true;reviewEditor.hidden=true;reviewBack.hidden=true;reviewEdit.hidden=true;reviewRead.hidden=true;reviewMore.hidden=!reviewSnapshot?.result.has_more;reviewHint.textContent='';reviewHint.hidden=true;if(reviewSnapshot){for(const r of reviewSnapshot.result.records){const open=document.createElement('button');open.textContent='查看社区详情';open.type='button';open.className='platform-review-button';open.onclick=()=>{if(revision!==reviewRevision)return;return reviewSnapshot.select(r);};reviewRows.append(reviewCard(r.name||'未命名社区',r,false),open);}if(!reviewSnapshot.result.records.length)reviewRows.textContent=reviewSnapshot.result.has_more?'当前页暂无记录，仍可查看下一页。':'当前筛选暂无社区记录。';}syncReviewTitle();}
 reviewMore.onclick=()=>document.getElementById('more').onclick();
 reviewBack.onclick=()=>{
  platformCommunityForm.hidden=platformCommunityEdit.hidden=platformCommunityPause.hidden=true;
  platformCommunityTarget=null;
  if(reviewSnapshot)showReviewList();else clearReview('请重新查询社区列表。');
 };
 reviewEdit.onclick=()=>{if(!reviewRecord)return;reviewMode='edit';reviewDetail.hidden=true;reviewEditor.hidden=false;reviewEdit.hidden=true;reviewHint.textContent='请选择审核结果并填写审核意见。';syncReviewTitle();};
 reviewRead.onclick=()=>{if(reviewReadCurrent)return reviewReadCurrent();};
 window.communityPlatformReviewView=({type,record})=>{
  platformCommunityForm.hidden=true;
  platformCommunityTarget=null;
  platformCommunityMessage.textContent='';
  const platformRecord=type==='detail'?record.record:null;
  platformCommunityEdit.hidden=platformCommunityActions.hidden||!['DRAFT','PENDING','APPROVED','PAUSED'].includes(platformRecord?.state);
  platformCommunityEdit.textContent=platformRecord?.state==='APPROVED'?'编辑资料':'编辑并启用';
  platformCommunityPause.hidden=platformCommunityActions.hidden||platformRecord?.state!=='APPROVED';
  if(type==='reset'||type==='error'||type==='loading'){clearReview(type==='error'?'读取或审核未确认，请重新查询。':type==='loading'?'正在读取社区目录…':'请选择状态并查询。');return;}
  if(type==='loading-detail'){reviewRevision++;reviewRecord=null;reviewReadCurrent=null;reviewRows.hidden=true;reviewDetail.replaceChildren();reviewDetail.hidden=true;reviewEditor.hidden=true;reviewEdit.hidden=true;reviewRead.hidden=true;reviewBack.hidden=true;reviewMore.hidden=true;reviewHint.textContent='正在处理社区审核…';return;}
  if(type==='listed'){reviewSnapshot=record;reviewRecord=null;showReviewList();return;}
  if(type==='detail'){reviewRevision++;reviewRecord=record.record;document.getElementById('opinion').value=reviewRecord.opinion||'';reviewReadCurrent=record.read;reviewMode='detail';reviewRows.hidden=true;reviewDetail.replaceChildren(reviewCard('记录详情',reviewRecord,true));reviewDetail.hidden=false;reviewEditor.hidden=true;reviewBack.hidden=false;reviewEdit.hidden=!!homeContext?.platformDirectoryWorkspace;reviewRead.hidden=false;reviewMore.hidden=true;reviewHint.textContent='当前申请状态：'+reviewState(reviewRecord.state)+'。';syncReviewTitle();}
 };
 clearReview('请按状态查询社区申请。');
 // PLATFORM_COMMUNITY_REVIEW_END

 // PLATFORM_OPERATIONS_CARDS_BEGIN: original non-order views; orders stay in original31.
 const operationRows=document.createElement('div'),operationDetail=document.createElement('div'),operationHint=document.createElement('p'),operationBack=document.createElement('button'),operationQuery=document.createElement('button'),operationFilterButton=document.createElement('button'),operationFilters=document.createElement('div'),operationKeywordLabel=document.createElement('label'),operationKeyword=document.createElement('input'),operationTypeLabel=document.createElement('label'),operationType=document.createElement('select'),customerTypeLabel=document.createElement('label'),customerType=document.createElement('select'),customerStatusLabel=document.createElement('label'),customerStatus=document.createElement('select');
 operationFilters.className='management-filter-bar';operationKeyword.type='search';operationKeyword.placeholder='用户编号、昵称或推荐人';operationKeywordLabel.textContent='关键字';operationKeywordLabel.append(operationKeyword);operationTypeLabel.textContent='业务视图';for(const [value,label]of [['ALL','全部业务'],['platform_overview','经营总览'],['platform_customers','用户列表'],['platform_audit','审计记录']]){const option=document.createElement('option');option.value=value;option.textContent=label;operationType.append(option);}operationType.value='ALL';operationTypeLabel.append(operationType);customerTypeLabel.textContent='用户类型';for(const [value,label]of [['ALL','全部类型'],['ORDINARY_USER','普通用户'],['SPLIT_MERCHANT','分账商家']]){const option=document.createElement('option');option.value=value;option.textContent=label;customerType.append(option);}customerType.value='ALL';customerTypeLabel.append(customerType);customerStatusLabel.textContent='账户状态';for(const [value,label]of [['ALL','全部状态'],['ACTIVE','正常'],['INACTIVE','停用']]){const option=document.createElement('option');option.value=value;option.textContent=label;customerStatus.append(option);}customerStatus.value='ALL';customerStatusLabel.append(customerStatus);operationFilterButton.type='button';operationFilterButton.className='primary-action operation-filter-submit';operationFilterButton.textContent='查询';operationFilters.append(operationKeywordLabel,operationTypeLabel,customerTypeLabel,customerStatusLabel,operationFilterButton);
 operationRows.className='platform-operation-rows';operationDetail.className='platform-operation-detail';operationBack.textContent='返回运营查询列表';operationQuery.textContent='打开运营查询条件';operationQuery.className='operation-query-action';for(const b of [operationBack,operationQuery]){b.type='button';b.className='platform-order-button';}platformPanel.append(operationFilters,operationHint,operationRows,operationDetail,operationBack,operationQuery);
 let operationRevision=0,operationSnapshot=null,operationMode='list',pendingCustomerReadback=null;
 const operationNames={platform_overview:'经营总览',platform_customers:'项目客户',platform_audit:'项目审计'};
 const operationText=v=>v===undefined||v===null?'暂无数据':String(v),operationBool=v=>v===true?'是':v===false?'否':'暂无数据';
 const operationOrderState=value=>({PENDING:'待处理',SUCCESS:'支付成功',FAILED:'支付失败',CANCELLED:'已取消',REFUNDED:'已退款'}[value]||'其他状态');
 const operationProjectRole=value=>value===null?'无项目成员角色':({OWNER:'项目所有者',EDITOR:'运营编辑',REVIEWER:'审核人员',VIEWER:'只读成员'}[value]||'角色待确认');
 const operationAuditEvent=value=>({READ:'读取记录',CREATE:'创建记录',UPDATE:'更新记录',DELETE:'删除记录',EMAIL_VERIFIED:'邮箱已验证',MERCHANT_ONBOARDING_REVIEW:'商家入驻审核',COMMUNITY_ORDER_CANCELLED:'社区订单已取消',COMMUNITY_ORDER_RECONCILED:'社区订单已对账',CANCELLED_ORDER_STOCK_RELEASED:'取消订单已释放库存',PROVIDER_BILL_HASH_VERIFIED:'微信账单已核验'}[value]||'业务操作记录');
 const operationFinanceState=value=>({UNCONFIRMED:'未确认',CONFIRMED:'已确认'}[value]||'状态待确认');
 const operationCustomerActive=r=>r.customer_active??r.membership_active;
 const operationCustomerSource=r=>(Array.isArray(r.identity_sources)?r.identity_sources:[]).map(x=>({PROJECT_MEMBER:'项目成员',WECHAT_CONSUMER:'微信用户',MERCHANT_APPLICANT:'商家申请人'}[x]||'其他来源')).join('、')||'来源未记录';
 const operationCustomerAssociation=r=>r.project_association==='UNRECORDED'?'项目归属未记录':r.project_association==='CURRENT_PROJECT'?'当前项目':'项目关联待确认';
 function operationMoney(v,c){return Number.isSafeInteger(v)&&typeof c==='string'&&c?(c==='CNY'?'¥':'')+(v/100).toFixed(2)+(c==='CNY'?'':' '+c):'暂无金额';}
 function customerNumber(uid){
  return displayAdminNumber('U',uid);
 }
 function operationFields(op,r,detail){if(op==='platform_overview'){const counts=Object.entries(r.order_counts||{}).map(([state,count])=>operationOrderState(state)+'：'+operationText(count)).join('；')||'当前范围无订单',daily=r.daily_overview||{};const fields=[['查看数据','经营总览'],['今日交易',operationMoney(daily.transaction_amount_minor,r.currency)],['今日已完成分账',operationMoney(daily.completed_split_minor,r.currency)],['参与商家',r.admitted_store_count],['平台用户',r.project_user_count],['订单状态分布',counts]];if(detail)fields.push(['今日交易笔数',daily.transaction_count],['今日分账笔数',daily.completed_split_count],['待审商家',daily.pending_merchant_count],['投放中广告',daily.active_ad_count],['支付金额',operationMoney(r.signed_gross_payment_minor,r.currency)],['已退款金额',operationMoney(r.signed_refund_minor,r.currency)],['实收金额',operationMoney(r.signed_net_payment_minor,r.currency)],['待核验订单数',r.unverified_paid_state_count],['财务核销',operationFinanceState(r.finance_status)]);return fields;}
 if(op==='platform_customers'){const fields=[['用户编号',customerNumber(r.user_id)],['用户名称',r.nickname||'未填写昵称'],['联系方式',r.contact||'未填写'],['用户类型',r.user_type==='SPLIT_MERCHANT'?'分账商家':'普通用户'],['消费金额',operationMoney(r.consumption_minor,'CNY')],['积分余额',r.points_balance===null?'—':r.points_balance],['关联订单',r.owned_order_count]];if(detail)fields.push(['推荐人',customerNumber(r.referrer_user_id)||'无'],['项目角色',operationProjectRole(r.project_role)],['账户状态',operationCustomerActive(r)?'正常':'停用'],['社区归属',r.community_id||'未记录社区归属'],['身份来源',operationCustomerSource(r)],['项目关联',operationCustomerAssociation(r)],['客户编号',r.project_customer_id??'未记录']);return fields;}
 const fields=[['查看数据','项目审计'],['审计序号',r.id],['业务事件',operationAuditEvent(r.event)],['关联对象',r.object_id]];if(detail)fields.push(['操作账户',r.actor],['发生时间',r.at],['范围说明','仅本项目过滤记录，不代表全局完整链已验证']);return fields;}
 function operationCard(title,fields){const card=document.createElement('article'),h=document.createElement('h3'),dl=document.createElement('dl');card.className='community-record-card';h.textContent=title;card.append(h,dl);for(const [k,v]of fields){const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=k;dd.textContent=operationText(v);dl.append(dt,dd);}return card;}
 function syncOperationsTitle(){const active=document.getElementById('platformView').value!=='platform_orders',users=operationSnapshot?.operation==='platform_customers'||document.getElementById('platformView').value==='platform_customers',base=users?'用户列表':'运营查询';operationTypeLabel.hidden=users;customerTypeLabel.hidden=customerStatusLabel.hidden=!users;operationQuery.hidden=!active||users;orderQuery.hidden=users;for(const e of [operationRows,operationHint])e.hidden=!active||operationMode!=='list'&&e===operationRows;operationDetail.hidden=!active||!['detail','edit-user'].includes(operationMode);operationBack.hidden=!active||operationMode==='list';if(active)platformResult.hidden=true;if(activeIndex===panels.indexOf(platformPanel)&&active){platformPanel.querySelector('h2').hidden=true;if(pageTitle)pageTitle.textContent=operationMode==='detail'?base+' · 详情':operationMode==='edit-user'?base+' · 编辑':operationMode==='edit'?base+' · 查询条件':base;}}
 function emptyCustomerTable(message='等待查询用户列表。'){const scroll=document.createElement('div'),table=document.createElement('table'),thead=document.createElement('thead'),tbody=document.createElement('tbody'),head=document.createElement('tr'),row=document.createElement('tr'),cell=document.createElement('td');scroll.className='management-table-scroll';table.className='management-data-table';for(const label of ['用户编号','用户名称','用户类型','消费金额','积分余额','关联订单','推荐人','状态','操作']){const th=document.createElement('th');th.scope='col';th.textContent=label;head.append(th);}thead.append(head);cell.colSpan=9;cell.className='operation-empty';cell.textContent=message;row.append(cell);tbody.append(row);table.append(thead,tbody);scroll.append(table);operationRows.replaceChildren(scroll);}
 function clearOperations(){operationRevision++;operationSnapshot=null;operationMode='list';operationRows.replaceChildren();operationDetail.replaceChildren();const users=document.getElementById('platformView').value==='platform_customers';operationHint.textContent=users?'请设置条件后查询。':'请选择查询条件。';if(users)emptyCustomerTable();syncOperationsTitle();}
 function operationsList(){operationRevision++;const revision=operationRevision,s=operationSnapshot;operationMode='list';operationRows.replaceChildren();operationDetail.replaceChildren();if(!s){syncOperationsTitle();return;}const raw=s.operation==='platform_overview'?[s.record]:s.record.records;if(!Array.isArray(raw)){clearOperations();operationHint.textContent='查询失败，请重试。';return;}const keyword=operationKeyword.value.trim().toLowerCase(),records=raw.filter(r=>(!operationType.value||operationType.value==='ALL'||operationType.value===s.operation)&&(!keyword||[customerNumber(r.user_id),customerNumber(r.referrer_user_id),r.user_id,r.nickname,r.referrer_user_id,r.user_type,...Object.values(r)].map(operationText).join(' ').toLowerCase().includes(keyword))&&(s.operation!=='platform_customers'||customerType.value==='ALL'||r.user_type===customerType.value)&&(s.operation!=='platform_customers'||customerStatus.value==='ALL'||customerStatus.value==='ACTIVE'&&operationCustomerActive(r)||customerStatus.value==='INACTIVE'&&!operationCustomerActive(r)));operationHint.textContent=s.operation==='platform_customers'&&s.record.merchant_applicant_coverage===false?'当前账号未取得原入驻审核范围，申请人未合并。当前显示 '+records.length+' 位可见用户。':s.record.coverage_complete===false?'部分商家资料暂不可用；当前仅显示可查看门店。':s.operation==='platform_customers'?'共显示 '+records.length+' 位用户。':s.operation==='platform_audit'?'当前项目操作记录。':'当前可查看门店；支付与财务核销分别记录。';
 if(s.operation==='platform_customers'){const scroll=document.createElement('div'),table=document.createElement('table'),thead=document.createElement('thead'),tbody=document.createElement('tbody'),tr=document.createElement('tr');scroll.className='management-table-scroll';table.className='management-data-table';for(const label of ['用户编号','用户名称','用户类型','消费金额','积分余额','关联订单','推荐人','状态','操作']){const th=document.createElement('th');th.textContent=label;tr.append(th);}thead.append(tr);table.append(thead,tbody);scroll.append(table);operationRows.append(scroll);for(const r of records){const row=document.createElement('tr'),values=[customerNumber(r.user_id)||'—',r.nickname||'未填写',r.user_type==='SPLIT_MERCHANT'?'分账商家':'普通用户',operationMoney(r.consumption_minor,'CNY'),r.points_balance===null?'—':r.points_balance,r.owned_order_count,customerNumber(r.referrer_user_id)||'—',operationCustomerActive(r)?'正常':'停用'];for(const value of values){const td=document.createElement('td');td.textContent=String(value);row.append(td);}const action=document.createElement('td'),open=document.createElement('button'),edit=document.createElement('button');open.type=edit.type='button';open.textContent='查看';edit.textContent='编辑';open.onclick=()=>{if(revision!==operationRevision||!s.current())return;operationMode='detail';operationDetail.replaceChildren(operationCard('用户详情',operationFields(s.operation,r,true)));syncOperationsTitle();};edit.onclick=()=>{if(revision!==operationRevision||!s.current())return;showCustomerEditor(r,s);};action.append(open);if(r.profile_edit_allowed!==false)action.append(edit);row.append(action);tbody.append(row);}if(!records.length){const row=document.createElement('tr'),cell=document.createElement('td');cell.colSpan=9;cell.textContent=s.record.has_more?'本页暂无用户，可继续查询下一页。':'暂无用户记录。';row.append(cell);tbody.append(row);}}else for(const r of records){const b=document.createElement('button');b.type='button';b.className='platform-order-button';b.textContent='查看运营记录详情';b.onclick=()=>{if(revision!==operationRevision||!s.current())return;operationMode='detail';operationDetail.replaceChildren(operationCard('记录详情',operationFields(s.operation,r,true)));syncOperationsTitle();};operationRows.append(operationCard('记录列表 · 当前范围',operationFields(s.operation,r,false)),b);}if(!records.length&&s.operation!=='platform_customers')operationRows.textContent=s.record.has_more?'本页暂无记录，可继续查询下一页。':'暂无记录。';platformResult.hidden=true;syncOperationsTitle();}
 async function saveCustomerProfile(record,snapshot,nickname,contact,button,status){if(!snapshot.current()){status.textContent='列表已变化，请重新查询后编辑。';return;}if(typeof window.communityUpdatePlatformCustomer!=='function'){status.textContent='保存入口暂不可用，请刷新后重试。';return;}button.disabled=true;status.textContent='正在保存…';try{pendingCustomerReadback=await window.communityUpdatePlatformCustomer({user_id:record.user_id,nickname,contact,expected_version:record.profile_version});status.textContent='已保存，正在重新查询回读…';document.getElementById('readPlatformView').click();}catch(error){pendingCustomerReadback=null;status.textContent=error.message;}finally{button.disabled=false;}}
 function showCustomerEditor(record,snapshot){if(record.profile_edit_allowed===false)return;operationMode='edit-user';operationDetail.replaceChildren();const form=document.createElement('form'),heading=document.createElement('h3'),id=document.createElement('p'),nicknameLabel=document.createElement('label'),nickname=document.createElement('input'),contactLabel=document.createElement('label'),contact=document.createElement('input'),save=document.createElement('button'),status=document.createElement('p');form.className='platform-customer-editor';heading.textContent='编辑用户资料';id.textContent='用户编号：'+(customerNumber(record.user_id)||'—');nicknameLabel.textContent='用户昵称';nickname.value=record.nickname||'';nickname.maxLength=80;nickname.required=true;contactLabel.textContent='联系方式';contact.value=record.contact||'';contact.maxLength=200;save.type='submit';save.className='primary-action';save.textContent='保存';status.setAttribute('role','status');nicknameLabel.append(nickname);contactLabel.append(contact);form.append(heading,id,nicknameLabel,contactLabel,save,status);form.onsubmit=event=>{event.preventDefault();saveCustomerProfile(record,snapshot,nickname.value,contact.value,save,status);};operationDetail.append(form);syncOperationsTitle();}
 operationBack.onclick=()=>{if(operationSnapshot?.current())operationsList();else clearOperations();};operationQuery.onclick=()=>{operationMode='edit';orderQuery.open=true;syncOperationsTitle();};
 window.communityPlatformOperationsView=event=>{if(event.type!=='listed'||!operationNames[event.operation]){clearOperations();return;}operationSnapshot=event;operationsList();if(pendingCustomerReadback&&event.operation==='platform_customers'){const readback=event.record.records.find(item=>item.user_id===pendingCustomerReadback.user_id),matched=readback&&readback.nickname===pendingCustomerReadback.nickname&&readback.contact===pendingCustomerReadback.contact&&readback.profile_version===pendingCustomerReadback.version;operationHint.textContent=matched?'用户资料已保存并回读。':'保存结果未确认，请重新查询后再操作。';pendingCustomerReadback=null;}};
 const queryOperations=()=>{const field=document.getElementById('platformView');if(!operationTypeLabel.hidden&&operationType.value!=='ALL')field.value=operationType.value;document.getElementById('readPlatformView').click();};operationFilterButton.addEventListener('click',queryOperations);
 const platformQueryStatus=document.getElementById('message');
 if(platformQueryStatus){
  new MutationObserver(()=>{
   if(activeIndex!==panels.indexOf(platformPanel)||platformQueryStatus.dataset.outcome!=='unconfirmed')return;
   const message=platformQueryStatus.textContent.trim();
   if(!message)return;
   const operation=document.getElementById('platformView').value;
   const hint=operation==='platform_orders'?orderHint:operationHint;
   hint.hidden=false;
   hint.textContent='查询失败：'+message;
  }).observe(platformQueryStatus,{childList:true,characterData:true,subtree:true,attributes:true,attributeFilter:['data-outcome']});
 }
operationKeyword.addEventListener('keydown',event=>{if(event.key==='Enter'){event.preventDefault();queryOperations();}});operationType.addEventListener('change',queryOperations);customerType.addEventListener('change',()=>operationSnapshot?.operation==='platform_customers'&&operationsList());customerStatus.addEventListener('change',()=>operationSnapshot?.operation==='platform_customers'&&operationsList());
 clearOperations();
 // PLATFORM_OPERATIONS_CARDS_END

 // PLATFORM_MERCHANT_CARDS_BEGIN: original scoped lifecycle, never WeChat signing state.
 const merchantPanel=document.getElementById('platformMerchants').closest('section'),merchantIndex=panels.indexOf(merchantPanel),merchantQuery=document.createElement('details'),merchantSummary=document.createElement('summary');merchantPanel.classList.add('platform-merchant-panel');merchantSummary.textContent='查询条件';merchantQuery.open=true;document.getElementById('platformMerchants').textContent='查询';merchantQuery.append(merchantSummary,document.getElementById('platformMerchants'));
 const merchantHeader=document.createElement('header');merchantHeader.className='management-page-header';const merchantHeaderCopy=document.createElement('div'),merchantEyebrow=document.createElement('span'),merchantHeading=document.createElement('h3'),merchantDescription=document.createElement('p');merchantEyebrow.className='management-page-eyebrow';merchantEyebrow.textContent='商家管理';merchantHeading.textContent='商家管理';merchantDescription.textContent='管理平台已准入商家的生命周期状态；微信进件、签约、收款与分账状态分别核验。';merchantHeaderCopy.append(merchantEyebrow,merchantHeading,merchantDescription);merchantHeader.append(merchantHeaderCopy);
 const merchantStats=document.createElement('div');merchantStats.className='management-stats';const merchantStatNodes=new Map();for(const [key,label,note]of [['records','准入商家','尚未查询'],['active','正常经营','当前页平台状态'],['restricted','暂停或停用','仅影响新交易']]){const card=document.createElement('article'),caption=document.createElement('span'),value=document.createElement('strong'),small=document.createElement('small');card.className='management-stat';caption.textContent=label;value.textContent='—';small.textContent=note;card.append(caption,value,small);merchantStats.append(card);merchantStatNodes.set(key,{value,note:small});}merchantPanel.append(merchantStats);
 const merchantRows=document.createElement('div'),merchantDetail=document.createElement('div'),merchantEditor=document.createElement('div'),merchantHint=document.createElement('p'),merchantBack=document.createElement('button'),merchantEdit=document.createElement('button'),merchantRead=document.createElement('button');merchantRows.className='platform-merchant-rows';merchantDetail.className='platform-merchant-detail';merchantEditor.className='platform-merchant-editor';merchantBack.textContent='返回商家列表';merchantEdit.textContent='编辑商家状态';merchantRead.textContent='刷新商家详情';for(const b of [merchantBack,merchantEdit,merchantRead]){b.type='button';b.className='platform-order-button';}
 for(const id of ['platformMerchantWorkspace','platformMerchantVersion','platformMerchantState','platformMerchantReason'])merchantEditor.append(document.getElementById(id).closest('label'));merchantEditor.append(document.getElementById('saveMerchantState'));merchantPanel.append(merchantQuery,merchantHint,merchantRows,merchantDetail,merchantEditor,merchantBack,merchantEdit,merchantRead,document.getElementById('moreMerchants'));
 document.getElementById('merchantRecords').hidden=true;document.getElementById('merchantResult').hidden=true;
 let merchantViewRevision=0,merchantSnapshot=null,merchantItem=null,merchantSavedBase=null,merchantMode='list';
 const merchantState=v=>({ACTIVE:'正常',PAUSED:'暂停新交易',DISABLED:'停用新交易'}[v]||'状态待确认');
 function merchantFields(item,detail){const life=item.lifecycle||{},storeState=({NOT_CREATED:'尚未创建',ACTIVE:'营业中',PAUSED:'已暂停',DISABLED:'已停用'}[item.store_status]||'状态待确认');const fields=[['商家编号',displayAdminNumber('B',item.workspace)],['商家名称',item.name||'未填写'],['经营状态',storeState],['平台状态',merchantState(life.status)],['当前版本',life.version]];if(detail)fields.push(['状态原因',life.reason||'未填写'],['微信进件状态','在商家入驻审核中查询'],['分账状态','在分账配置中查询']);return fields;}
 function syncMerchantTitle(){if(activeIndex!==merchantIndex)return;merchantPanel.querySelector('h2').hidden=true;if(pageTitle)pageTitle.textContent=merchantMode==='detail'?'平台商家管理 · 详情':merchantMode==='edit'?'平台商家管理 · 编辑':'平台商家管理';}
 const merchantColumns=['商家编号','商家名称','经营状态','平台状态','当前版本','操作'];
 function emptyMerchantTable(message){const table=document.createElement('table'),head=document.createElement('thead'),headRow=document.createElement('tr'),body=document.createElement('tbody'),row=document.createElement('tr'),cell=document.createElement('td');table.className='management-data-table';for(const label of merchantColumns){const th=document.createElement('th');th.textContent=label;headRow.append(th);}head.append(headRow);cell.colSpan=merchantColumns.length;cell.textContent=message;row.append(cell);body.append(row);table.append(head,body);merchantRows.append(table);}
 function clearMerchantView(message){merchantViewRevision++;merchantSnapshot=null;merchantItem=null;merchantSavedBase=null;merchantMode='list';merchantRows.replaceChildren();emptyMerchantTable('等待查询商家列表');merchantDetail.replaceChildren();merchantRows.hidden=false;merchantDetail.hidden=true;merchantEditor.hidden=true;merchantBack.hidden=true;merchantEdit.hidden=true;merchantRead.hidden=!document.getElementById('platformMerchantWorkspace').value;merchantHint.textContent=message;for(const node of merchantStatNodes.values())node.value.textContent='—';merchantStatNodes.get('records').note.textContent='尚未查询';syncMerchantTitle();}
 function showMerchantList(){merchantViewRevision++;const revision=merchantViewRevision,s=merchantSnapshot;merchantMode='list';merchantRows.replaceChildren();merchantRows.hidden=false;merchantDetail.hidden=true;merchantEditor.hidden=true;merchantBack.hidden=true;merchantEdit.hidden=true;merchantRead.hidden=true;if(!s){emptyMerchantTable('等待查询商家列表');syncMerchantTitle();return;}merchantHint.textContent=s.result.coverage_complete===false?'部分商家资料暂不可用；当前仅显示可查看商家。':'当前商家列表；修改前请刷新详情。';merchantStatNodes.get('records').value.textContent=String(s.result.records.length);merchantStatNodes.get('records').note.textContent='当前页记录';merchantStatNodes.get('active').value.textContent=String(s.result.records.filter(item=>item.lifecycle?.status==='ACTIVE').length);merchantStatNodes.get('restricted').value.textContent=String(s.result.records.filter(item=>['PAUSED','DISABLED'].includes(item.lifecycle?.status)).length);const table=document.createElement('table'),head=document.createElement('thead'),headRow=document.createElement('tr'),body=document.createElement('tbody');table.className='management-data-table';for(const label of merchantColumns){const th=document.createElement('th');th.textContent=label;headRow.append(th);}head.append(headRow);for(const item of s.result.records){const row=document.createElement('tr'),life=item.lifecycle||{},storeState=({NOT_CREATED:'尚未创建',ACTIVE:'营业中',PAUSED:'已暂停',DISABLED:'已停用'}[item.store_status]||'状态待确认');for(const value of [displayAdminNumber('B',item.workspace),item.name||'未填写',storeState,merchantState(life.status),life.version]){const td=document.createElement('td');td.textContent=String(value);row.append(td);}const action=document.createElement('td'),open=document.createElement('button');open.type='button';open.textContent='查看';open.onclick=()=>{if(revision!==merchantViewRevision)return;s.select(item);};action.append(open);row.append(action);body.append(row);}if(!s.result.records.length){const row=document.createElement('tr'),cell=document.createElement('td');cell.colSpan=merchantColumns.length;cell.textContent=s.result.has_more?'当前页无可见商家，仍有下一页。':'当前范围暂无可见商家。';row.append(cell);body.append(row);}table.append(head,body);merchantRows.append(table);for(const missing of s.result.unavailable_mappings||[]){const note=document.createElement('p');note.textContent=displayAdminNumber('B',missing.workspace)+'：商家资料不可用，未读取门店及订单。';merchantRows.append(note);}syncMerchantTitle();}
 function showMerchantDetail(){merchantMode='detail';merchantRows.hidden=true;merchantDetail.replaceChildren(operationCard('记录详情',merchantFields(merchantItem,true)));merchantDetail.hidden=false;merchantEditor.hidden=true;merchantBack.hidden=false;merchantEdit.hidden=false;merchantRead.hidden=false;syncMerchantTitle();}
 merchantBack.onclick=()=>showMerchantList();merchantEdit.onclick=()=>{if(!merchantItem)return;merchantMode='edit';merchantDetail.hidden=true;merchantEditor.hidden=false;merchantEdit.hidden=true;merchantHint.textContent='仅平台管理员可修改；保存后请刷新核对结果。';syncMerchantTitle();};merchantRead.onclick=()=>window.communityReadMerchant();
 window.communityPlatformMerchantView=({type,record})=>{if(type==='reset'||type==='error'){clearMerchantView(record?.message||'查询失败，请重新选择商家。');return;}if(type==='loading'||type==='saving'){merchantViewRevision++;merchantSavedBase=type==='saving'?merchantItem:null;merchantItem=null;merchantMode='list';syncMerchantTitle();merchantDetail.replaceChildren();merchantDetail.hidden=true;merchantEditor.hidden=true;merchantBack.hidden=true;merchantEdit.hidden=true;merchantRead.hidden=true;merchantHint.textContent=type==='saving'?'正在保存商家状态…':'正在查询商家资料…';return;}if(type==='temporary'){merchantHint.textContent='暂时无法读取，请稍后重试。';return;}if(type==='listed'){merchantSnapshot=record;showMerchantList();return;}if(type==='detail'){merchantViewRevision++;merchantItem=record.item;showMerchantDetail();return;}if(type==='saved'){merchantViewRevision++;merchantItem={...(merchantSavedBase||{}),workspace:record.workspace,lifecycle:record.lifecycle};showMerchantDetail();merchantHint.textContent='商家状态已保存，请刷新核对结果。';}};
 clearMerchantView('请选择查询条件。');
 // PLATFORM_MERCHANT_CARDS_END

 // PLATFORM_BRAND_SCOPE_BEGIN: presentation only, no role or permission selection.
 const platformBrand=document.querySelector('.admin-brand'),platformBrandText=platformBrand?.querySelector('strong');
 const platformBrandOriginal=platformBrandText?.textContent,platformBrandSubtitle=platformBrand?.querySelector('.admin-brand-role'),platformBrandSubtitleOriginal=platformBrandSubtitle?.textContent;
 function syncPlatformBrand(index){const selected=[reviewIndex,panels.indexOf(platformPanel),merchantIndex,receiverIndex].includes(index);if(platformBrandText)platformBrandText.textContent=platformBrandOriginal;if(platformBrandSubtitle)platformBrandSubtitle.textContent=selected?'平台管理者后台':platformBrandSubtitleOriginal;}
 // PLATFORM_BRAND_SCOPE_END

 // CUSTOMER_PROFILE_CARDS_BEGIN: original current-user profile and referral actions only.
 const customerForm=document.getElementById('customerProfile'),customerPanel=customerForm.closest('section'),customerIndex=panels.indexOf(customerPanel);customerPanel.classList.add('customer-profile-panel');
 const customerRows=document.createElement('div'),customerDetail=document.createElement('div'),customerHint=document.createElement('p'),customerBack=document.createElement('button'),customerEdit=document.createElement('button'),customerControls=document.createElement('details'),customerSummary=document.createElement('summary'),customerReferral=document.createElement('div');
 customerRows.className='customer-profile-rows';customerDetail.className='customer-profile-detail';customerReferral.className='customer-referral-result';customerBack.textContent='返回个人资料列表';customerEdit.textContent='编辑个人资料';customerControls.className='customer-retained-controls';customerSummary.textContent='推荐关系与通知';customerControls.append(customerSummary);for(const id of ['referralCode','referralInput','bindReferrer','notices']){const e=document.getElementById(id);customerControls.append(id==='referralInput'?e.closest('label'):e);}customerControls.append(customerReferral);customerControls.hidden=true;for(const b of [customerBack,customerEdit]){b.type='button';b.className='customer-profile-button';}
 const passwordPanel=document.createElement('section'),passwordHeading=document.createElement('h3'),passwordForm=document.createElement('form'),currentPassword=document.createElement('input'),newPassword=document.createElement('input'),confirmPassword=document.createElement('input'),passwordResult=document.createElement('p'),passwordSubmit=document.createElement('button');passwordPanel.className='current-admin-password';passwordHeading.textContent='修改当前账号密码';for(const [input,label,autocomplete]of [[currentPassword,'当前密码','current-password'],[newPassword,'新密码','new-password'],[confirmPassword,'确认新密码','new-password']]){input.type='password';input.minLength=12;input.maxLength=128;input.required=true;input.autocomplete=autocomplete;const wrapper=document.createElement('label');wrapper.textContent=label;wrapper.append(input);passwordForm.append(wrapper);}passwordSubmit.type='submit';passwordSubmit.textContent='修改密码';passwordForm.append(passwordSubmit);if(typeof passwordResult.setAttribute==='function')passwordResult.setAttribute('role','status');else passwordResult.role='status';passwordPanel.append(passwordHeading,passwordForm,passwordResult);passwordForm.onsubmit=async event=>{event.preventDefault();if(newPassword.value!==confirmPassword.value){passwordResult.textContent='两次输入的新密码不一致。';return;}passwordSubmit.disabled=true;try{await window.communityChangePassword(currentPassword.value,newPassword.value);passwordResult.textContent='密码已修改，请重新登录。';passwordForm.reset();}catch(error){passwordResult.textContent=error.message;}finally{passwordSubmit.disabled=false;}};
 customerPanel.append(customerHint,customerRows,customerDetail,customerBack,customerEdit,customerForm,customerControls);securityPanel.append(passwordPanel);document.getElementById('customerResult').hidden=true;
 let customerSnapshot=null,customerMode='list',customerViewRevision=0;
 function syncCustomerTitle(){if(activeIndex!==customerIndex)return;customerPanel.querySelector('h2').hidden=true;if(pageTitle)pageTitle.textContent=customerMode==='detail'?'个人资料 · 详情':customerMode==='edit'?'个人资料 · 编辑':'个人资料';}
 function customerCard(record,title){const article=document.createElement('article'),h=document.createElement('h3'),dl=document.createElement('dl');article.className='community-record-card';h.textContent=title;article.append(h,dl);for(const [label,key]of [['昵称','nickname'],['联系方式','contact']]){const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=record[key]||'未填写';dl.append(dt,dd);}return article;}
 function showCustomerDetail(){if(!customerSnapshot)return;customerMode='detail';customerRows.hidden=true;customerDetail.replaceChildren(customerCard(customerSnapshot,'当前管理员资料'));const scope=document.createElement('dl');for(const [label,key]of [['账户编号','user_id'],['客户编号','project_customer_id'],['资料版本','version']]){const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=customerSnapshot[key]===undefined?'暂无数据':String(customerSnapshot[key]);scope.append(dt,dd);}customerDetail.append(scope);customerDetail.hidden=false;customerBack.hidden=false;customerEdit.hidden=false;customerForm.hidden=true;syncCustomerTitle();}
 function showCustomerList(){const revision=++customerViewRevision;customerMode='list';customerRows.replaceChildren();customerRows.hidden=false;customerDetail.replaceChildren();customerDetail.hidden=true;customerBack.hidden=true;customerEdit.hidden=true;customerForm.hidden=true;if(customerSnapshot){const open=document.createElement('button');open.type='button';open.textContent='查看个人资料详情';open.className='customer-profile-button';open.onclick=()=>{if(revision===customerViewRevision)showCustomerDetail();};customerRows.append(customerCard(customerSnapshot,'记录列表 · 当前范围'),open);}syncCustomerTitle();}
 customerBack.onclick=()=>showCustomerList();customerEdit.onclick=()=>{if(!customerSnapshot)return;customerMode='edit';customerRows.hidden=true;customerDetail.hidden=true;customerForm.hidden=false;customerEdit.hidden=true;customerBack.hidden=false;syncCustomerTitle();};
 window.communityCustomerView=({type,record})=>{if(type==='notices'){if(result)result.hidden=false;return;}if(activeIndex===customerIndex&&result)result.hidden=true;customerViewRevision++;customerReferral.replaceChildren();if(type==='listed'||type==='saved'){customerSnapshot=record;showCustomerList();customerHint.textContent=type==='saved'?'个人资料已保存。':'已读取个人资料。';if(type==='saved')showCustomerDetail();return;}customerSnapshot=null;showCustomerList();customerHint.textContent=({reset:'请读取我的资料。',loading:'正在处理个人资料…',error:'操作失败，请重新读取。',unknown:'操作结果未确认，请刷新资料。',code:'已生成推荐码。',bound:'推荐关系已保存。'}[type]||'操作未完成');if(type==='code'||type==='bound'){const dt=document.createElement('p');dt.textContent=type==='code'?'我的推荐码：'+String(record.code):'推荐人账户：'+String(record.referrer_user_id);customerReferral.append(dt);customerControls.open=true;}};
 window.communityCustomerView({type:'reset'});
 // CUSTOMER_PROFILE_CARDS_END

 const navigationHashTargets=new Map([['#customer-profile',customerIndex],['#community-profile',profileIndex],['#community-opening',openIndex],['#community-promotion',promotionIndex],['#merchant-members',memberIndex],['#platform-review',reviewIndex],['#platform-operations',panels.indexOf(platformPanel)],['#merchant-management',merchantIndex],['#admin-settings',authorityIndex],['#split-configuration',receiverIndex]]);
 const navigationHashesByIndex=new Map([...navigationHashTargets].map(([hash,index])=>[index,hash.slice(1)]));

 function select(index,persist=true){
  portalAds?.hide();
  portalMerchantReview?.hide();
  portalBusinessSettings?.hide();
  closeMallPayee();
  portalMallOrders?.hide();
  portalMerchantPoints?.hide();
  portalMallCatalog?.hide();
  portalBankReconciliation?.hide();
  if(index!==activeIndex&&typeof window.communitySectionChanged==='function')window.communitySectionChanged();
  if(index!==openIndex){openMembers=false;clearOpen('输入社区编号，查询您有权查看的社区资料。');}
  if(activeIndex===profileIndex&&index!==profileIndex)emptyProfile('切换功能后请重新查询社区资料。');
  if(index!==reportIndex)snapshotMode='overview';if(index!==receiverIndex)receiverActions.open=false;activeIndex=index;syncPlatformBrand(index);
  main.classList.toggle('receiver-selected',index===receiverIndex);
  if(index===receiverIndex){
   const useCommunityPicker=!!homeContext?.splitReportWorkspace||financeDirectoryHome();
   receiverCommunityLabel.hidden=!useCommunityPicker;
   receiverReference.closest('label').hidden=useCommunityPicker;
   donationPanel.hidden=useCommunityPicker;
   receiverReference.value=document.getElementById('reference').value;
   if(useCommunityPicker)void loadReceiverCommunities();
  }
  if(pageTitle)pageTitle.hidden=false;
  if(pageTitle)pageTitle.textContent=index===null?'社区运营工作台':panels[index].querySelector('h2').textContent;
  syncOrderPageTitle();syncOperationsTitle();syncReviewTitle();syncMerchantTitle();syncCustomerTitle();syncSnapshotTitle();syncReceiverTitle();
  const compactFinance=index===receiverIndex||index===panels.indexOf(platformPanel);main.classList.toggle('compact-finance-selected',compactFinance);if(pageTitle)main.insertBefore(back,pageTitle);else main.insertBefore(back,home);
  main.classList.toggle('profile-selected',index===profileIndex);
  main.classList.toggle('members-selected',index===memberIndex);if(index===memberIndex)void loadMemberCommunities();
  main.classList.toggle('promotion-selected',index===promotionIndex);if(index===promotionIndex)promotionReference.value=document.getElementById('reference').value;
  main.classList.toggle('open-selected',index===openIndex);main.classList.toggle('report-selected',index===reportIndex);
  // Move, never clone, the original query result so list/detail uses the same cursor and handlers.
  if(index===profileIndex)profilePanel.insertBefore(result,detail);else if(index===openIndex)openPanel.append(result);else if(index===reportIndex)reportPanel.append(result);else if(index===promotionIndex)promotionPanel.append(result);else if(index===memberIndex)memberPanel.append(result);else if(index===reviewIndex)reviewPanel.append(result);else if(result)main.append(result);
  home.querySelector('[data-portal-finance-status]')?.remove();
  home.hidden=index!==null;back.hidden=index===null;
  panels.forEach((panel,i)=>{panel.hidden=i!==index;});
  // Preserve the original result DOM and business handlers without cloning or rebinding.
  if(result)result.hidden=index===customerIndex||index===merchantIndex||index===panels.indexOf(platformPanel)||index===reviewIndex||index===receiverIndex||index===null||(index===profileIndex&&!detail.hidden)||(index===openIndex&&!openMembers);
  buttons.forEach((button,i)=>{if(i===index)button.setAttribute('aria-current','page');else button.removeAttribute('aria-current');});
  for(const button of workspaceRouteNavigation.values())button.removeAttribute('aria-current');
  if(index===null)homeButton.setAttribute('aria-current','page');else homeButton.removeAttribute('aria-current');
  const selectedNavigation=index===null?homeButton:buttons[index],selectedGroup=selectedNavigation?.closest?.('details');if(selectedGroup)selectedGroup.open=true;
  orderSettlementNav.removeAttribute('aria-current');snapshotNav.removeAttribute('aria-current');refundNav.removeAttribute('aria-current');
  if(persist){if(index===null)setWorkspaceRoute('');else if(navigationHashesByIndex.has(index))setWorkspaceRoute(navigationHashesByIndex.get(index));}
  if(navigationDisclosure&&window.matchMedia('(max-width:900px)').matches)navigationDisclosure.open=false;
  if(index===null&&typeof syncHomeTitle==='function')syncHomeTitle();
  if(index!==null){const title=panels[index].querySelector('h2');title.tabIndex=-1;title.focus();}
 }
 const navigationGroups=new Map();
 function navigationGroup(key,title){
 if(navigationGroups.has(key))return navigationGroups.get(key);
  const group=document.createElement('details'),heading=document.createElement('summary'),items=document.createElement('div');
  group.className='admin-nav-group';group.dataset.group=key;group.open=key==='core'||key==='community'||key==='trade';heading.textContent=title;items.className='admin-nav-items';group.append(heading,items);nav.append(group);navigationGroups.set(key,{group,items});return navigationGroups.get(key);
 }
 function disabledNavigationGroup(title){const group=document.createElement('details'),heading=document.createElement('summary');group.className='admin-nav-group admin-nav-disabled';heading.textContent=title;heading.setAttribute('aria-disabled','true');heading.addEventListener('click',event=>event.preventDefault());group.append(heading);nav.append(group);return group;}
 const coreNavigation=navigationGroup('core','总览');
 coreNavigation.group.querySelector('summary').style.display='none';
 const communityNavigation=navigationGroup('community','社区经营');
 const userNavigation=navigationGroup('user','用户管理');
 const merchantNavigation=navigationGroup('merchant','商家管理');
 const mallNavigation=navigationGroup('mall','积分商城');
 const tradeNavigation=navigationGroup('trade','交易与分账');
 const marketingNavigation=navigationGroup('marketing','营销管理');
 const platformNavigation=navigationGroup('platform','平台管理');
 const systemNavigation=navigationGroup('system','系统设置');
 const homeButton=document.createElement('button');homeButton.type='button';homeButton.textContent='总览';homeButton.addEventListener('click',()=>select(null));coreNavigation.items.append(homeButton);
 const compactNavigation={
  '个人资料与推荐关系':'个人资料','社区资料':'社区资料','打开社区':'社区开通','平台审核':'全部社区',
  '社区订单、收益与结算观察':'订单与结算','平台运营查询':'运营查询','平台商家管理':'商家管理',
  '社区推广':'社区推广','社区商家成员':'社区商家','平台配置社区分账接收关系':'接收方资料与微信登记',
  '管理员设置':'管理员设置'
 };
 const navigationGroupFor=title=>title==='平台审核'?platformNavigation:title==='社区资料'?systemNavigation:title==='个人资料与推荐关系'||title==='打开社区'?communityNavigation:
  title==='社区商家成员'||title==='平台商家管理'?merchantNavigation:
  title==='社区订单、收益与结算观察'?tradeNavigation:title==='社区推广'?communityNavigation:
  title==='管理员设置'||title==='账号安全'||title==='平台配置社区分账接收关系'?systemNavigation:platformNavigation;
 panels.forEach((panel,index)=>{
  const title=panel.querySelector('h2').textContent;
  const button=document.createElement('button');button.type='button';button.textContent=compactNavigation[title]||title;button.addEventListener('click',()=>select(index));navigationGroupFor(title).items.append(button);buttons.push(button);

 });
 function setWorkspaceRoute(value){const next=location.pathname+location.search+(value?'#'+value:'');if(location.pathname+location.search+location.hash!==next)history.replaceState(null,'',next);}
 function markWorkspaceNavigation(target){const button=workspaceRouteNavigation.get(target);if(!button)return;button.setAttribute('aria-current','page');const group=button.closest?.('details');if(group)group.open=true;}
function createPortalMerchantReview(main, getIdentity) {
  const states = {DRAFT:'草稿', SUBMITTED:'待审核', IN_REVIEW:'审核中', CORRECTION_REQUIRED:'待补件', REJECTED:'已驳回', APPROVED:'入驻审核通过', WITHDRAWN:'已撤回'};
  const providerStates = {NOT_SUBMITTED:'尚未提交微信', APPLYMENT_STATE_EDITTING:'微信待补充资料', APPLYMENT_STATE_AUDITING:'微信审核中', APPLYMENT_STATE_REJECTED:'微信已驳回', APPLYMENT_STATE_TO_BE_CONFIRMED:'待账户验证', APPLYMENT_STATE_TO_BE_SIGNED:'待签约', APPLYMENT_STATE_SIGNING:'微信开通处理中', APPLYMENT_STATE_FINISHED:'微信进件完成', APPLYMENT_STATE_CANCELED:'微信已撤销'};
  const panel = document.createElement('section');
  panel.className = 'portal-merchant-review';
  panel.hidden = true;
  panel.innerHTML = `<p role="status"></p><div data-review-list>
    <form class="portal-review-filters">
      <label>搜索<input type="search" name="keyword" placeholder="申请编号、商家、联系人"></label>
      <label>申请状态<select name="status"><option value="ALL">全部状态</option></select></label>
      <label>微信进件<select name="wechat"><option value="ALL">全部</option></select></label>
      <label>申请范围<select name="range"><option value="SUBMITTED">已提交及待核验（不含草稿）</option><option value="DRAFT">草稿（未提交微信）</option><option value="ALL">全部（含草稿）</option></select></label>
      <button type="submit">查询</button>
    </form>
    <p data-f-review-status role="status" hidden></p>
    <div class="portal-review-table"><table><thead><tr><th>微信申请单号</th><th>商家名称</th><th>门店名称</th><th>主体类型</th><th>联系人</th><th>经营类目</th><th>微信进件</th><th>申请分账比例</th><th>微信状态更新时间</th><th>操作</th></tr></thead><tbody></tbody></table></div>
    <button type="button" data-review-next hidden>下一页</button>
    </div><article data-review-detail hidden><button type="button" data-review-back>返回商家审核列表</button><h2>申请详情</h2><dl></dl></article>`;
  main.append(panel);
  const q = selector => panel.querySelector(selector);
  const form = q('form'), rows = q('tbody'), status = q('[role=status]');
  const queue = q('[data-review-list]'), detail = q('[data-review-detail]');
  const next = q('[data-review-next]');
  const fStatus = q('[data-f-review-status]');
  let revision = 0, cursor = null, fCursor = null, fAttached = false, loaded = new Set(), identity = null;
  for (const [value,label] of Object.entries(states)) form.elements.status.add(new Option(label,value));
  for (const [value,label] of [['ACTIVE','待处理'],['PENDING_REVIEW','待审核'],['PENDING_CONFIRMATION','待认证 / 签约'],['CORRECTION_OR_REJECTION','驳回 / 待补正'],['COMPLETED','进件完成']]) {
    form.elements.wechat.add(new Option(label,value));
  }
  const value = item => item === undefined || item === null || item === '' ? '—' : String(item);
  const percent = bps => Number.isSafeInteger(bps) ? `${(bps/100).toFixed(2)}%` : '尚未核定';
  const subject = item => ({ENTERPRISE:'企业',SOLE_PROPRIETOR:'个体工商户'}[item] || '—');
  const category = item => ({FOOD:'餐饮/食品',GENERAL:'一般经营类目'}[item] || item);
  const date = stamp => Number.isSafeInteger(stamp) && stamp > 0 ? new Date(stamp * 1000).toLocaleString('zh-CN',{timeZone:'Asia/Shanghai',hour12:false}) : '—';
  const submitted = app => app.wechat_provider_workflow?.submission_class;
  function provider(app) {
    const info = app.wechat_provider_workflow || {}, name = providerStates[info.state] || '微信状态待确认';
    const result = [ 'SUBMITTED', 'DRAFT' ].includes(info.submission_class) ? name :
      (!info.state || ['NOT_SUBMITTED','NOT_VERIFIED'].includes(info.state) ? '微信提交状态待核验' : `提交证据待核验 · ${name}`);
    return info.sync_error ? `${result} · 同步异常，显示现有记录` : result;
  }
  function returnToList() {
    ++revision;
    detail.hidden = true;
    detail.querySelector('dl').replaceChildren();
    queue.hidden = false;
    status.textContent = '';
    form.elements.keyword.focus();
  }

  async function request(op, params, onResult) {
    const ticket = ++revision;
    const current = () => ticket === revision && identity && identity === getIdentity();
    if (!current()) return;
    status.textContent = '正在读取…';
    try {
      const response = await fetch('/community-preview/merchant/onboarding',{
        method:'POST', credentials:'same-origin', cache:'no-store', redirect:'error',
        headers:{'Content-Type':'application/json','X-CSRF-Token':identity.csrf},
        body:JSON.stringify({operation:op,params}),signal:AbortSignal.timeout(10000),
      });
      if (!current()) return;
      if (response.status===403) throw Error('当前账号暂无商家审核权限。');
      if (!response.ok) throw Error('读取失败，请重新查询。');
      const reply = await response.json();
      if (!current()) return;
      if (reply.payment_enabled!==false || !reply.result) throw Error('服务返回无效，请重新查询。');
      onResult(reply.result);
    } catch (error) {
      if (current()) status.textContent = error.name==='TimeoutError' ? '读取超时，请重新查询。' : error.message;
    }
  }

  function showDetail(id) {
    return request('review_read',{application:id},app=>{
      if (app.application !== id) throw Error('返回的申请记录不匹配，请重新查询。');
      const fields=app.fields||{}, workflow=app.wechat_provider_workflow||{}, list=detail.querySelector('dl');
      list.replaceChildren();
      const entries = [['微信申请单号',workflow.applyment_id],['申请编号',app.application],['版本',app.revision??app.version],
        ['商家名称',fields.legal_name],['门店名称',fields.store_name],['经营地址',fields.address],['联系人',fields.contact],
        ['主体类型',subject(app.entity_type)],['经营类目',category(app.category)],['办理人',app.delegated===true?'授权经办人':app.delegated===false?'法人或经营者本人':'—'],
        ['资料清单',app.required_materials?.join('、')],['审核状态',states[app.status]||app.status],['审核意见',app.reviewer_note],
        ['微信进件状态',provider(app)],['微信状态更新时间',date(workflow.observed_at)],
        ['分账参与意愿',app.split_participation===true?'自愿参加':'不参加'],['申请分账比例',app.split_participation===true?percent(app.requested_split_bps):'不参加'],
        ['微信核定最高比例',percent(app.provider_max_split_bps)],['最终生效分账比例',percent(app.effective_split_bps)],
        ['爱心积分抵扣比例（申请值）',app.redemption_percent==null?'—':`${app.redemption_percent}%`],
        ['爱心积分抵扣比例（审核生效）',app.approved_redemption_percent==null?'—':`${app.approved_redemption_percent}%`]];
      for (const [label,content] of entries) {
        const dt=document.createElement('dt'),dd=document.createElement('dd');
        dt.textContent=label; dd.textContent=value(content); list.append(dt,dd);
      }
      status.textContent=''; queue.hidden=true; detail.hidden=false; q('[data-review-back]').focus();
    });
  }

  function verifiedFSummary(app) {
    return app && Object.keys(app).sort().join(',')==='application,applyment_suffix,merchant_short_name,wechat_state,workbench_state' &&
      typeof app.application === 'string' && /^ma_[a-f0-9]{32}$/.test(app.application) &&
      typeof app.merchant_short_name === 'string' && app.merchant_short_name.length <= 120 &&
      typeof app.applyment_suffix === 'string' && /^\d{1,6}$/.test(app.applyment_suffix) &&
      (Object.hasOwn(providerStates,app.wechat_state) || app.wechat_state==='AWAITING_WECHAT_STATUS' || app.wechat_state==='APPLYMENT_STATE_EDITING') &&
      ['OPENED','NOT_OPENED'].includes(app.workbench_state);
  }
  const fProvider = app => providerStates[app.wechat_state] ||
    (app.wechat_state==='APPLYMENT_STATE_EDITING'?'微信待补充资料':'微信状态待确认');
  const fWorkbench = app => app.workbench_state==='OPENED'?'已开通':'未开通';
  function fBucket(phase) {
    if (phase==='APPLYMENT_STATE_FINISHED') return 'COMPLETED';
    if (phase==='APPLYMENT_STATE_AUDITING') return 'PENDING_REVIEW';
    if (['APPLYMENT_STATE_TO_BE_CONFIRMED','APPLYMENT_STATE_TO_BE_SIGNED','APPLYMENT_STATE_SIGNING'].includes(phase)) return 'PENDING_CONFIRMATION';
    if (['APPLYMENT_STATE_EDITTING','APPLYMENT_STATE_EDITING','APPLYMENT_STATE_REJECTED'].includes(phase)) return 'CORRECTION_OR_REJECTION';
    return '';
  }
  function showFDetail(app) {
    if (!identity || identity!==getIdentity()) return;
    ++revision;
    const list=detail.querySelector('dl');
    list.replaceChildren();
    for (const [label,content] of [['来源','小程序 F'],['微信申请单号尾号',app.applyment_suffix],
      ['商家简称',app.merchant_short_name],['微信进件状态',fProvider(app)],['工作台',fWorkbench(app)]]) {
      const dt=document.createElement('dt'),dd=document.createElement('dd');
      dt.textContent=label; dd.textContent=value(content); list.append(dt,dd);
    }
    status.textContent=''; queue.hidden=true; detail.hidden=false; q('[data-review-back]').focus();
  }

  function list(append=false) {
    const filterStatus = form.elements.status.value, filterWechat = form.elements.wechat.value, range = form.elements.range.value;
    const words=form.elements.keyword.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
    if (!append) {
      loaded=new Set(); cursor=null; fCursor=null; fAttached=false; rows.replaceChildren(); next.hidden=true;
      fStatus.hidden=true; fStatus.textContent='';
    }
    const params={status:filterStatus,...(append && cursor ? {cursor}: {})};
    if (append&&fAttached) {
      if (fCursor) Object.assign(params,{f_cursor:fCursor,...(!cursor?{f_only:true}:{})});
      else params.skip_f=true;
    }
    return request('review_list',params,result=>{
      if (!Array.isArray(result.applications)) throw Error('列表返回无效，请重新查询。');
      const matches=result.applications.filter(app=>{
        const f=app.fields||{}, w=app.wechat_provider_workflow||{};
        const text=[w.applyment_id,f.store_name,f.legal_name,f.contact,app.entity_type,app.category,app.status,w.bucket].join(' ').toLowerCase();
        return (range==='ALL'||(range==='DRAFT' ? submitted(app)==='DRAFT' : submitted(app)!=='DRAFT')) &&
          (filterWechat==='ALL'||(filterWechat==='ACTIVE'?w.bucket!=='COMPLETED':w.bucket===filterWechat)) && words.every(word=>text.includes(word));
      });
      for (const app of matches) {
        if (loaded.has(app.application)) continue;
        loaded.add(app.application);
        const f=app.fields||{}, w=app.wechat_provider_workflow||{}, row=rows.insertRow();
        for (const cell of [w.applyment_id,f.legal_name,f.store_name,subject(app.entity_type),f.contact,category(app.category),provider(app),app.split_participation===true?percent(app.requested_split_bps):'不参加',date(w.observed_at)]) row.insertCell().textContent=value(cell);
        const open=document.createElement('button'); open.type='button'; open.textContent='查看详情';
        open.onclick=()=>showDetail(app.application); row.insertCell().append(open);
      }
      const f=result.f_review;
      const fReady=f?.state==='READY' && Array.isArray(f.applications) && f.applications.every(verifiedFSummary) &&
        (f.next_cursor===null || typeof f.next_cursor==='string' && /^ma_[a-f0-9]{32}$/.test(f.next_cursor) && f.next_cursor!==fCursor);
      if (f) {
        fAttached=true;
        fStatus.hidden=fReady;
        fStatus.textContent=fReady?'':'暂时无法读取 F 版申请，现有列表仍可查询。';
      }
      if (fReady && range!=='DRAFT' && filterStatus==='ALL') for (const app of f.applications) {
        if (loaded.has(app.application)) continue;
        const bucket=fBucket(app.wechat_state);
        if (filterWechat!=='ALL' && (filterWechat==='ACTIVE' ? bucket==='COMPLETED' : bucket!==filterWechat)) continue;
        const text=[app.applyment_suffix,app.merchant_short_name,fProvider(app),fWorkbench(app)].join(' ').toLowerCase();
        if (!words.every(word=>text.includes(word))) continue;
        loaded.add(app.application);
        const row=rows.insertRow();
        for (const cell of ['尾号 '+app.applyment_suffix,app.merchant_short_name,'小程序 F','—','—','—',fProvider(app)+' · 工作台'+fWorkbench(app),'—','—']) row.insertCell().textContent=value(cell);
        const open=document.createElement('button'); open.type='button'; open.textContent='查看详情';
        open.onclick=()=>showFDetail(app); row.insertCell().append(open);
      }
      fCursor=fReady&&range!=='DRAFT'&&filterStatus==='ALL'?f.next_cursor:null;
      cursor=result.next_cursor||null; next.hidden=!cursor&&!fCursor;
      status.textContent=loaded.size?`已显示 ${loaded.size} 条`:(cursor||fCursor?'本页无匹配结果，可查看下一页。':'没有符合条件的申请。');
    });
  }
  form.onsubmit = event => {event.preventDefault(); list();};
  for (const element of form.querySelectorAll('select')) element.onchange=()=>list();
  next.onclick=()=>list(true);
  q('[data-review-back]').onclick=returnToList;
  return {
    open() {
      identity=getIdentity(); if (!identity) return;
      panel.hidden=false; queue.hidden=false; detail.hidden=true;
      return list();
    },
    hide() {
      ++revision; identity=null; cursor=null; fCursor=null; fAttached=false; loaded=new Set(); panel.hidden=true;
      form.reset(); rows.replaceChildren(); detail.querySelector('dl').replaceChildren(); status.textContent='';
      fStatus.hidden=true; fStatus.textContent='';
    },
  };
}
 let portalMerchantReview;
 function openMerchantReview(){
  if(!merchantReviewAllowed())return;
  select(null,false);
  home.hidden=true;
  homeButton.removeAttribute('aria-current');
  back.hidden=false;
  pageTitle.textContent='商家审核';
  pageTitle.hidden=false;
  setWorkspaceRoute('merchant-review');
  markWorkspaceNavigation('merchant-review');
  portalMerchantReview ||= createPortalMerchantReview(main,()=>merchantReviewAllowed()?homeContext:null);
  portalMerchantReview.open();
  pageTitle.tabIndex=-1;
  pageTitle.focus();
 }
function createPortalAds(main, getSession, navigate) {
  const slots = [['AD_SLOT_PAYMENT_AMOUNT', '付款金额页'], ['AD_SLOT_PAYMENT_SUCCESS', '付款成功页']];
  const labels = {DRAFT:'草稿', REVIEW:'待审核', APPROVED:'已通过', ACTIVE:'投放中', PAUSED:'已暂停', REJECTED:'已驳回', ARCHIVED:'已归档', PENDING:'待审核'};
  const panel = document.createElement('section');
  panel.className = 'portal-platform-ads';
  panel.hidden = true;
  panel.innerHTML = `<div role="status" data-status></div>
    <div data-list hidden><div class="portal-ad-toolbar"><button type="button" data-new>新建广告</button><button type="button" data-refresh>刷新</button></div>
    <div class="portal-ad-filters"><label>广告标题或编号<input type="search" data-keyword></label>
    <label>广告位<select data-slot-filter><option value="">全部广告位</option></select></label>
    <label>状态<select data-state-filter><option value="">全部状态</option></select></label></div>
    <div class="portal-ad-table"><table><thead><tr><th>广告</th><th>广告位</th><th>状态</th><th>审核</th><th>开始时间</th><th>操作</th></tr></thead><tbody></tbody></table></div><button type="button" data-more hidden>加载更多</button></div>
    <dialog class="portal-ad-detail" aria-labelledby="portal-ad-detail-title"><h2 id="portal-ad-detail-title">广告详情</h2>
      <img data-detail-image alt="广告图片" hidden><dl></dl><button type="button" data-close-detail>关闭详情</button></dialog>
    <div data-editor hidden><div class="portal-ad-placements" aria-label="平台广告投放"></div>
    <h2 data-edit-title>广告素材</h2><form class="portal-ad-form">
      <label>广告编号<input name="id" pattern="[A-Za-z0-9_\\-]{1,64}" required></label>
      <label>标题<input name="title" maxlength="160" required></label>
      <label>广告位<select name="slot"></select></label>
      <label>优先级<input name="priority" type="number" min="0" max="100000" step="1" value="0" required></label>
      <label>开始时间<input name="starts_at" type="datetime-local" required></label>
      <label>结束时间<input name="ends_at" type="datetime-local" required></label>
      <label class="ad-span">点击跳转链接<input name="target_url" type="url" required></label>
      <label class="ad-span">广告图片<input name="image" type="file" accept="image/jpeg,image/png,image/webp"><small>支持 3:1 图片，大图自动缩放并压缩。</small></label>
      <img class="ad-span" data-image alt="广告素材预览" hidden>
      <div class="ad-span portal-ad-toolbar"><button type="submit" value="draft">保存草稿</button><button type="submit" value="review">提交审核</button><button type="button" data-cancel>返回广告列表</button></div>
    </form></div>`;
  main.append(panel);
  const q = selector => panel.querySelector(selector);
  const form = q('form');
  const field = name => form.elements.namedItem(name);
  const placementArea = q('.portal-ad-placements');
  const status = q('[data-status]');
  const controls = new Map();
  let session = null, busy = false, request = 0, cursor = '', active = '', editing = null, campaigns = [];

  function button(label, run) {
    const node = document.createElement('button');
    node.type = 'button';
    node.textContent = label;
    node.onclick = run;
    return node;
  }

  async function call(identity, operation, params = {}) {
    if (!identity || identity !== getSession()) throw Error('请重新登录平台管理员账号。');
    const response = await fetch('/community-preview/community/admin', {
      method:'POST', credentials:'same-origin', cache:'no-store', redirect:'error',
      headers:{'Content-Type':'application/json','X-CSRF-Token':identity.csrf},
      body:JSON.stringify({operation, params}), signal:AbortSignal.timeout(10000),
    });
    if (identity !== getSession()) throw Error('登录状态已变化。');
    const body = await response.json();
    if (!response.ok) throw Error(response.status === 403 ? '当前账号没有平台广告权限。' : '操作未确认，请刷新广告状态后再试。');
    return body.result;
  }

  async function operate(run) {
    if (!session || busy) return;
    const identity = session, ticket = ++request;
    const current = () => ticket === request && identity === getSession();
    busy = true;
    panel.setAttribute('aria-busy', 'true');
    status.textContent = '正在读取或保存…';
    try {
      const message = await run(identity, current);
      if (current()) status.textContent = message || '';
    } catch (error) {
      if (current()) status.textContent = error.name === 'TimeoutError' ? '请求超时，请刷新广告状态后再试。' : error.message;
    } finally {
      if (current()) { busy = false; panel.removeAttribute('aria-busy'); }
    }
  }

  for (const [slot, title] of slots) {
    field('slot').add(new Option(title, slot));
    q('[data-slot-filter]').add(new Option(title, slot));
    const card = document.createElement('fieldset');
    card.innerHTML = `<legend>${title}</legend><label class="portal-ad-toggle"><input type="checkbox">开启投放</label><label>投放广告<select></select></label>`;
    const select = card.querySelector('select'), toggle = card.querySelector('input');
    const control = {select, toggle, revision:null};
    const save = button('保存此位置', () => operate(async (identity, current) => {
      if (control.revision === null) throw Error('请先刷新投放配置。');
      await call(identity, 'platform_ad_settings_save', {slot, enabled:toggle.checked, campaign_id:select.value || null, revision:control.revision});
      await loadPlacements(identity, current);
      return '投放配置已保存。';
    }));
    card.append(save);
    controls.set(slot, control);
    placementArea.append(card);
  }
  for (const [state, title] of Object.entries(labels)) {
    if (state !== 'PENDING') q('[data-state-filter]').add(new Option(title, state));
  }
  placementArea.append(button('刷新投放配置', () => operate(loadPlacements)));

  async function loadPlacements(identity, current) {
    const result = await call(identity, 'platform_ad_settings_read');
    if (!current()) return;
    for (const item of result.placement_configs) {
      const control = controls.get(item.slot);
      if (!control) continue;
      control.revision = item.revision;
      control.toggle.checked = item.enabled;
      control.select.replaceChildren(new Option('自动选择可用广告', ''));
      for (const ad of item.campaigns) control.select.add(new Option(ad.title, ad.id));
      if (item.campaign_id && !item.campaigns.some(ad => ad.id === item.campaign_id)) {
        const previous = new Option('原选广告已不可用', item.campaign_id);
        previous.disabled = true;
        control.select.add(previous);
      }
      control.select.value = item.campaign_id || '';
    }
  }

  const transitions = {DRAFT:['REVIEW'], APPROVED:['ACTIVE','ARCHIVED'], ACTIVE:['PAUSED','ARCHIVED'], PAUSED:['ACTIVE','ARCHIVED'], REJECTED:['REVIEW','ARCHIVED']};
  const actions = {REVIEW:'提交审核', ACTIVE:'启用', PAUSED:'暂停', ARCHIVED:'归档', APPROVED:'确认审核通过', REJECTED:'确认驳回'};
  const slotTitle = value => slots.find(([id]) => id === value)?.[1];
  const dateLabel = seconds => Number.isFinite(seconds) ? new Date(seconds * 1000).toLocaleString('zh-CN') : '—';
  function details(ad) {
    const dialog = q('dialog');
    const summary = dialog.querySelector('dl');
    summary.replaceChildren();
    for (const [label,value] of [['广告编号',ad.id],['广告标题',ad.title],['广告位',slotTitle(ad.slot)],
      ['状态',labels[ad.status]],['审核',labels[ad.moderation]],['开始时间',dateLabel(ad.starts_at)],
      ['结束时间',dateLabel(ad.ends_at)],['优先级',ad.priority],['跳转链接',ad.target_url]]) {
      const name = document.createElement('dt'), content = document.createElement('dd');
      name.textContent = label; content.textContent = value ?? '—'; summary.append(name, content);
    }
    placeImage(q('[data-detail-image]'),ad.image_data);
    dialog.showModal();
  }
  q('[data-close-detail]').onclick = () => q('dialog').close();

  async function loadList(identity, current, after = '') {
    const result = await call(identity, 'platform_ad_campaigns', {limit:50, after_id:after});
    if (!current()) return;
    campaigns = after ? campaigns.concat(result.campaigns) : result.campaigns;
    cursor = result.has_more ? result.next_cursor : '';
    renderList();
  }

  function renderList() {
    const rows = q('tbody');
    const keyword = q('[data-keyword]').value.trim().toLowerCase();
    const slot = q('[data-slot-filter]').value, state = q('[data-state-filter]').value;
    const filtered = campaigns.filter(ad => (!slot || ad.slot === slot) && (!state || ad.status === state) &&
      (!keyword || [ad.id,ad.title].some(value => String(value).toLowerCase().includes(keyword))));
    rows.replaceChildren();
    for (const ad of filtered) {
      const row = rows.insertRow();
      for (const value of [ad.title, slotTitle(ad.slot), labels[ad.status], labels[ad.moderation],dateLabel(ad.starts_at)]) row.insertCell().textContent = value || '—';
      const buttons = row.insertCell();
      buttons.append(button('查看详情', () => details(ad)));
      if (['DRAFT','REJECTED','PAUSED'].includes(ad.status)) buttons.append(button('编辑', () => navigate('advertising-new', ad)));
      const revise = (operation, fields) => operate(async (identity, current) => {
        await call(identity, operation, {campaign_id:ad.id, expected_version:ad.version, ...fields});
        await loadList(identity, current);
      });
      if (ad.status === 'REVIEW' && ad.moderation === 'PENDING') {
        buttons.append(button('审核通过', () => revise('platform_ad_review', {approved:true})), button('驳回', () => revise('platform_ad_review', {approved:false})));
      }
      const next = ad.status === 'REVIEW' && ['APPROVED','REJECTED'].includes(ad.moderation) ? [ad.moderation] : transitions[ad.status] || [];
      for (const state of next) buttons.append(button(actions[state], () => revise('platform_ad_state', {state})));
    }
    if (!rows.rows.length) {
      const cell = rows.insertRow().insertCell(); cell.colSpan = 6;
      cell.textContent = campaigns.length || cursor ? '已读取的广告中没有匹配项' : '暂无广告';
    }
    q('[data-more]').hidden = !cursor;
  }

  async function creative(file) {
    if (!['image/jpeg','image/png','image/webp'].includes(file.type)) throw Error('请选择 JPG、PNG 或 WebP 图片。');
    const bitmap = await createImageBitmap(file);
    try {
      if (bitmap.width !== bitmap.height * 3) throw Error('广告图片宽高比例须为 3:1。');
      let output = file;
      if (file.size > 512000 || bitmap.width !== 1200 || bitmap.height !== 400) {
        const canvas = document.createElement('canvas');
        canvas.width = 1200; canvas.height = 400;
        canvas.getContext('2d').drawImage(bitmap, 0, 0, 1200, 400);
        for (const quality of [0.9,0.75,0.6,0.45,0.3,0.15]) {
          output = await new Promise(resolve => canvas.toBlob(resolve, 'image/webp', quality));
          if (output?.size <= 512000) break;
        }
        if (!output || output.size > 512000 || output.type !== 'image/webp') throw Error('图片压缩未完成，请更换图片。');
      }
      const data = await new Promise((resolve, reject) => {
        const reader = new FileReader(); reader.onload = () => resolve(reader.result);
        reader.onerror = reject; reader.readAsDataURL(output);
      });
      return {image_data:data, image_name:output === file ? file.name : 'creative.webp'};
    } finally { bitmap.close(); }
  }

  let image = null, imageReading = false;
  function placeImage(preview, value) {
    if (/^data:image\/(?:jpeg|png|webp);base64,[A-Za-z0-9+/]+=*$/.test(value || '')) {
      preview.src = value; preview.hidden = false;
    } else { preview.removeAttribute('src'); preview.hidden = true; }
  }
  const showImage = value => placeImage(q('[data-image]'),value);
  function edit(ad) {
    editing = ad;
    imageReading = false;
    image = ad ? {image_data:ad.image_data, image_name:ad.image_name} : null;
    form.reset(); field('id').disabled = !!ad;
    q('[data-edit-title]').textContent = ad ? '编辑广告素材' : '广告素材';
    q('button[value=review]').textContent = ad?.status === 'PAUSED' ? '保存并启用' : '提交审核';
    if (ad) {
      for (const name of ['id','title','slot','target_url','priority']) field(name).value = ad[name];
      for (const name of ['starts_at','ends_at']) {
        const date = new Date(ad[name] * 1000);
        field(name).value = new Date(date.getTime() - date.getTimezoneOffset()*60000).toISOString().slice(0,16);
      }
    }
    showImage(image?.image_data);
  }
  field('image').onchange = async () => {
    const file = field('image').files[0];
    if (!file) return;
    imageReading = true;
    try {
      const next = await creative(file);
      if (session !== getSession() || field('image').files[0] !== file) return;
      image = next; showImage(image.image_data);
    } catch (error) {
      if (field('image').files[0] === file) { field('image').value = ''; status.textContent = error.message; }
    } finally {
      if (!field('image').files.length || field('image').files[0] === file) imageReading = false;
    }
  };
  form.onsubmit = event => {
    event.preventDefault();
    const submit = event.submitter?.value === 'review';
    operate(async (identity, current) => {
      if (imageReading) throw Error('图片正在压缩，请稍候。');
      if (!image?.image_data) throw Error('请添加广告图片。');
      const record = {...image};
      for (const name of ['title','slot','target_url']) record[name] = field(name).value.trim();
      if (new URL(record.target_url).protocol !== 'https:') throw Error('跳转链接须使用 HTTPS。');
      record.priority = Number(field('priority').value);
      for (const name of ['starts_at','ends_at']) record[name] = Math.floor(new Date(field(name).value).getTime()/1000);
      if (!(record.ends_at > record.starts_at)) throw Error('结束时间须晚于开始时间。');
      const params = editing ? {campaign_id:editing.id,expected_version:editing.version,record} : {record:{id:field('id').value,...record}};
      const response = await call(identity,'platform_ad_create',params);
      const saved = response.result;
      const savedId = saved.campaign_id || saved.id;
      const state = saved.status || saved.state || editing?.status || 'DRAFT';
      if (current()) {
        editing = {...record,id:savedId,version:saved.version,status:state};
        field('id').disabled = true;
      }
      if (submit) {
        const next = state === 'PAUSED' ? 'ACTIVE' : 'REVIEW';
        await call(identity,'platform_ad_state',{campaign_id:savedId,expected_version:saved.version,state:next});
      }
      if (current()) navigate('advertising');
    });
  };
  q('[data-new]').onclick = () => navigate('advertising-new');
  q('[data-cancel]').onclick = () => navigate('advertising');
  q('[data-refresh]').onclick = () => operate(loadList);
  q('[data-more]').onclick = () => operate((identity,current) => loadList(identity,current,cursor));
  q('[data-keyword]').oninput = q('[data-slot-filter]').onchange = q('[data-state-filter]').onchange = renderList;

  return {
    hide() {
      ++request; busy = false; session = null; active = ''; panel.hidden = true;
      panel.removeAttribute('aria-busy'); status.textContent = '';
      q('dialog').close(); campaigns = [];
      for (const selector of ['[data-keyword]','[data-slot-filter]','[data-state-filter]']) q(selector).value = '';
      for (const control of controls.values()) { control.revision = null; control.toggle.checked = false; control.select.replaceChildren(); }
      q('tbody').replaceChildren(); edit(null);
    },
    open(target, ad = null) {
      session = getSession();
      if (!session) return;
      if (active === target && !ad) return;
      active = target; panel.hidden = false;
      const create = target === 'advertising-new';
      q('[data-list]').hidden = create; q('[data-editor]').hidden = !create;
      if (create) { edit(ad); operate(loadPlacements); }
      else { cursor = ''; operate(loadList); }
    },
  };
}

 let portalAds;
 function openPortalAds(target, campaign){
  if(!rootAuthority())return;
  select(null,false);
  home.hidden=true;
  homeButton.removeAttribute('aria-current');
  back.hidden=false;
  pageTitle.textContent=target==='advertising-new'?'新建广告':'广告列表';
  pageTitle.hidden=false;
  const route='merchant-workbench='+target;
  setWorkspaceRoute(route);
  markWorkspaceNavigation(route);
  portalAds ||= createPortalAds(main,()=>rootAuthority()?homeContext:null,openPortalAds);
  portalAds.open(target,campaign);
  pageTitle.tabIndex=-1;
  pageTitle.focus();
 }
function createPortalBusinessSettings(main,getIdentity) {
  const panel=document.createElement('section');
  panel.className='portal-business-settings'; panel.hidden=true;
  panel.innerHTML=`<p role="status"></p>
    <form data-split hidden><fieldset><legend>分账模式</legend>
      <label class="setting-choice"><input type="radio" name="mode" value="FIXED" checked>平台统一固定比例</label>
      <label class="setting-choice"><input type="radio" name="mode" value="TIERS">商家自愿选择档次</label>
    </fieldset>
    <label data-fixed>固定分账比例（%）<input name="fixed" type="number" min="0.01" max="100" step="0.01" required></label>
    <div data-split-tiers hidden><h2>可选分账档次</h2><p>用于新分账规则，已生效档次不会批量改写。</p><div data-split-rows></div><button type="button" data-add-split>增加档次</button></div>
    <button type="submit">保存分账配置</button></form>
    <form data-points hidden><p>平台维护申请时可选择的抵扣档次，已入驻商家沿用原选择。</p><div data-points-rows></div>
    <button type="button" data-add-points>增加档次</button><button type="submit">保存抵扣档次</button></form>`;
  main.append(panel);
  const q=selector=>panel.querySelector(selector);
  const split=q('[data-split]'), points=q('[data-points]'), fixed=split.elements.fixed;
  const splitRows=q('[data-split-rows]'), pointsRows=q('[data-points-rows]'), notice=q('[role=status]');
  let identity=null, revision=0, current=null, target='', busy=false;

  function addRow(root,rate,pointsTier) {
    const row=document.createElement('div'), label=document.createElement('label');
    const input=document.createElement('input'), remove=document.createElement('button');
    row.className='portal-settings-tier'; label.textContent='比例（%）';
    input.type='number'; input.required=true; input.min=pointsTier?'0':'0.01'; input.max='100';
    input.step=pointsTier?'1':'0.01'; input.value=pointsTier?String(rate):(rate/100).toFixed(2);
    remove.type='button'; remove.textContent='删除';
    remove.onclick=()=>{if(root.children.length>1)row.remove();};
    label.append(input); row.append(label,remove); root.append(row);
  }

  function syncMode() {
    const tiered=split.elements.mode.value==='TIERS';
    q('[data-fixed]').hidden=tiered; fixed.disabled=tiered;
    q('[data-split-tiers]').hidden=!tiered;
    for(const input of splitRows.querySelectorAll('input')) input.disabled=!tiered;
  }
  function normalized(root,multiplier) {
    const entries=[...root.querySelectorAll('input')].map(input=>Math.round(Number(input.value)*multiplier));
    if (new Set(entries).size!==entries.length) throw Error('抵扣或分账档次不能重复。');
    return entries.sort((a,b)=>a-b);
  }
  function render(value) {
    if(!Number.isSafeInteger(value?.revision)||!['FIXED','TIERS'].includes(value.mode)||!Number.isInteger(value.fixed_bps)||
       !Array.isArray(value.split_tiers_bps)||!Array.isArray(value.points_tiers)) throw Error('设置返回不完整，请重新读取。');
    current=value; split.elements.mode.value=value.mode; fixed.value=(value.fixed_bps/100).toFixed(2);
    splitRows.replaceChildren(); pointsRows.replaceChildren();
    for(const rate of value.split_tiers_bps) addRow(splitRows,rate,false);
    for(const rate of value.points_tiers) addRow(pointsRows,rate,true);
    syncMode();
    const showSplit=target==='split-settings'; split.hidden=!showSplit;points.hidden=showSplit;
  }
  async function admin(session,operation,params={}) {
    const response=await fetch('/community-preview/community/admin',{
      method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(10000),
      headers:{'Content-Type':'application/json','X-CSRF-Token':session.csrf},body:JSON.stringify({operation,params}),
    });
    if(response.status===403) throw Error('当前账号无权修改平台配置。');
    if(response.status===409) {const error=Error('配置已更新，正在读取最新版本；请核对后再保存。');error.conflict=true;throw error;}
    if(!response.ok) throw Error('请求未确认，请重新打开本页核对设置。');
    return (await response.json()).result;
  }
  async function operate(run) {
    const session=identity,ticket=++revision;
    const active=()=>ticket===revision&&session&&session===getIdentity();
    if(!active())return;
    busy=true; panel.setAttribute('aria-busy','true');
    try {await run(session,active);}
    catch(error){if(active())notice.textContent=error.name==='TimeoutError'?'读取或保存超时，请重新打开本页核对。':error.message;}
    finally{if(active()){busy=false;panel.removeAttribute('aria-busy');}}
  }
  function save(patch) {
    if (busy||!current) return;
    operate(async(session,active)=>{
      const fields=patch();
      const {mode,fixed_bps,split_tiers_bps,points_tiers,revision}=current;
      notice.textContent='正在保存…';
      let acknowledgement;
      try {
        acknowledgement=await admin(session,'business_settings_save',{mode,fixed_bps,split_tiers_bps,points_tiers,...fields,
          expected_revision:revision,request_id:'settings_'+crypto.randomUUID().replaceAll('-','')});
      } catch(error) {
        if (!error.conflict || !active()) throw error;
        const fresh=await admin(session,'business_settings_read');
        if(active()){render(fresh);notice.textContent='配置已由其他人更新。已读取最新版本，请核对后再保存。';}
        return;
      }
      if(!active()) return;
      const saved=await admin(session,'business_settings_read');
      if(!active()) return;
      render(saved);
      notice.textContent=saved.revision===acknowledgement?.revision?'设置已保存并读回 · 版本 '+saved.revision:
        '保存后配置又有更新，已读回最新版本 '+saved.revision;
    });
  }
  split.querySelector('fieldset').onchange=syncMode;
  q('[data-add-split]').onclick=()=>{if(splitRows.children.length<20)addRow(splitRows,100,false);};
  q('[data-add-points]').onclick=()=>{if(pointsRows.children.length<20)addRow(pointsRows,0,true);};
  split.onsubmit=event=>{event.preventDefault();save(()=>split.elements.mode.value==='FIXED'?
    {mode:'FIXED',fixed_bps:Math.round(Number(fixed.value)*100)}:{mode:'TIERS',split_tiers_bps:normalized(splitRows,100)});};
  points.onsubmit=event=>{event.preventDefault();save(()=>({points_tiers:normalized(pointsRows,1)}));};
  return {
    open(view){identity=getIdentity();if(!identity)return;target=view;panel.hidden=false;notice.textContent='正在读取设置…';
      operate(async(session,active)=>{const result=await admin(session,'business_settings_read');if(active()){render(result);notice.textContent='当前版本 '+result.revision;}});},
    hide(){++revision;identity=null;busy=false;current=null;panel.hidden=true;panel.removeAttribute('aria-busy');
      split.hidden=true;points.hidden=true;split.reset();splitRows.replaceChildren();pointsRows.replaceChildren();notice.textContent='';},
  };
}

function mountMallPayeeSettings(container, {scene, request, merchants, heading=true}) {
  const section=document.createElement('section');
  section.innerHTML=`${heading?'<h2>爱心商城收款设置</h2>':''}
    <form>
      <label>微信支付商户 <select name="payee" required></select></label>
      <button type="submit" disabled>保存收款商户</button>
      <p>切换后，新订单使用新商户收款。旧订单仍由原商户查单与退款。</p>
      <p role="status" aria-live="polite"></p>
    </form>`;
  const form=section.querySelector('form');
  const select=form.elements.payee;
  const save=form.querySelector('button');
  const status=form.querySelector('[role="status"]');
  const byLocator=new Map(merchants.map(merchant=>[merchant.merchant_locator,merchant]));
  select.append(new Option('请选择已开通的微信商户',''));
  for(const merchant of byLocator.values()){
    select.append(new Option(merchant.payee_name+'（尾号 '+merchant.sub_mchid.slice(-4)+'）',merchant.merchant_locator));
  }
  let revision=null;
  let active=true;
  let busy=false;
  let savedLocator='';
  function syncControls(){
    select.disabled=busy||revision===null||byLocator.size===0;
    save.disabled=select.disabled||!byLocator.has(select.value)||select.value===savedLocator;
  }
  function show(record){
    revision=record?.revision??0;
    savedLocator=record?.merchant_locator??'';
    select.value=savedLocator;
    syncControls();
    status.textContent=byLocator.size===0?'暂无已开通的可用收款商户。':byLocator.has(savedLocator)&&byLocator.size===1?'当前只有一个可用商户，已是现用收款商户。':byLocator.has(savedLocator)?'已选当前收款商户，选择其他可用商户后才可保存。':'';
  }
  async function load(){
    revision=null;
    syncControls();
    try{
      const record=await request('mall_payee_read',{scene});
      if(!active)return;
      show(record);
    }catch(error){
      if(active)status.textContent=error.message;
    }
  }
  select.addEventListener('change',()=>{syncControls();if(revision!==null)status.textContent=select.value===savedLocator?'已选当前收款商户，无需保存。':select.value?'已选择其他可用商户，请核对后再保存。':'';});
  form.addEventListener('submit',async event=>{
    event.preventDefault();
    const merchant=byLocator.get(select.value);
    if(!active||!merchant||revision===null||save.disabled)return;
    busy=true;
    syncControls();
    try{
      await request('mall_payee_save',{scene,expected_revision:revision,merchant_locator:merchant.merchant_locator,
        sub_mchid:merchant.sub_mchid,payee_name:merchant.payee_name});
      if(!active)return;
      const updated=await request('mall_payee_read',{scene});
      if(!active)return;
      show(updated);
      status.textContent=updated?.merchant_locator===merchant.merchant_locator?'收款商户已保存。':'收款商户已变化，请核对当前设置。';
    }catch(error){
      if(active){status.textContent=error.message;await load();}
    }finally{
      busy=false;
      if(active)syncControls();
    }
  });
  container.append(section);
  load();
  return ()=>{active=false;section.remove();};
}

 let portalBusinessSettings;
 let mallPayeeCleanup;
 function closeMallPayee(){
  mallPayeeCleanup?.();
  mallPayeeCleanup=undefined;
 }
 async function openMallPayee(){
  if(!rootAuthority())return;
  select(null,false);
  home.hidden=true;
  homeButton.removeAttribute('aria-current');
  back.hidden=false;
  pageTitle.textContent='爱心商城收款设置';
  pageTitle.hidden=false;
  const route='merchant-workbench=mall-payee-settings';
  setWorkspaceRoute(route);
  markWorkspaceNavigation(route);
  pageTitle.tabIndex=-1;
  pageTitle.focus();
  const host=document.createElement('section');
  host.className='portal-business-settings';
  const status=document.createElement('p');
  status.setAttribute('role','status');
  status.textContent='正在读取已开通的微信商户…';
  host.append(status);
  main.append(host);
  const session=homeContext, abort=new AbortController();
  let cleanup;
  mallPayeeCleanup=()=>{abort.abort();cleanup?.();host.remove();};
  async function request(operation,params={}){
   if(session!==homeContext||!rootAuthority())throw Error('请重新登录平台后台。');
   const response=await fetch('/community-preview/community/admin',{
    method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',
    signal:AbortSignal.any([abort.signal,AbortSignal.timeout(10000)]),
    headers:{'Content-Type':'application/json','X-CSRF-Token':session.csrf},
    body:JSON.stringify({operation,params}),
   });
   if(response.status===403)throw Error('当前账号无权操作爱心商城收款设置。');
   if(response.status===409)throw Error('设置已更新，请核对当前商户后重新保存。');
   if(!response.ok)throw Error('收款设置暂时无法读取或保存，请重新打开本页。');
   return (await response.json()).result;
  }
  try{
   const {scene,merchants}=await request('mall_payee_options');
   if(abort.signal.aborted)return;
   if(typeof scene!=='string'||!Array.isArray(merchants))throw Error('收款设置返回不完整。');
   status.remove();
   cleanup=mountMallPayeeSettings(host,{scene,merchants,request,heading:false});
  }catch(error){
   if(!abort.signal.aborted)status.textContent=error.message;
  }
 }

 function openPortalBusinessSettings(target){
  if(!rootAuthority())return;
  select(null,false);
  home.hidden=true;
  homeButton.removeAttribute('aria-current');
  back.hidden=false;
  pageTitle.textContent=target==='split-settings'?'分账配置':'积分抵扣档次';
  pageTitle.hidden=false;
  const route='merchant-workbench='+target;
  setWorkspaceRoute(route);
  markWorkspaceNavigation(route);
  portalBusinessSettings ||= createPortalBusinessSettings(main,()=>rootAuthority()?homeContext:null);
  portalBusinessSettings.open(target);
  pageTitle.tabIndex=-1;
  pageTitle.focus();
 }
function createPortalMallOrders(main,getIdentity) {
  const panel=document.createElement('section');panel.className='portal-mall-view portal-mall-orders';panel.hidden=true;
  panel.innerHTML=`<p role="status"></p><div data-order-list><form class="portal-mall-filters">
    <label>商家工作区<select name="workspace" required></select></label>
    <label>订单号<input type="search" name="keyword"></label>
    <label>订单状态<select name="state"><option value="ALL">全部状态</option></select></label><button type="submit">查询</button></form>
    <div class="portal-mall-table"><table><thead><tr><th>订单号</th><th>用户 / 收货人</th><th>商品摘要</th><th>订单金额</th><th>支付状态</th><th>履约状态</th><th>下单时间</th><th>操作</th></tr></thead><tbody></tbody></table></div>
    <button type="button" data-next hidden>下一页</button></div>
    <article data-order-detail hidden><button type="button" data-back>返回订单列表</button><h2>订单详情</h2><dl></dl></article>`;
  main.append(panel);
  const q=selector=>panel.querySelector(selector), form=q('form'), rows=q('tbody'), notice=q('[role=status]');
  const list=q('[data-order-list]'),detail=q('[data-order-detail]'),next=q('[data-next]');
  const stateNames={PENDING:'待付款',SUCCESS:'待发货',SHIPPED:'已发货',COMPLETED:'已完成',FAILED:'支付失败',CANCELLED:'已取消',REFUNDED:'已退款'};
  const supported=new Set(['PENDING','SUCCESS','FAILED','CANCELLED','REFUNDED']);
  for(const [state,label] of Object.entries(stateNames))form.elements.state.add(new Option(label,state));
  const fPlatformWorkspace='f-platform-orders';
  const canReadFOrders=session=>session?.role==='PLATFORM_OWNER'&&session.admin?.kind==='ROOT';
  let identity=null,ticket=0,cursor='',orders=[];
  const print=value=>value===undefined||value===null||value===''?'—':String(value);
  const money=amount=>Number.isSafeInteger(amount)?'¥'+(amount/100).toFixed(2):'—';
  function fields(order){
    const payment=['SUCCESS','SHIPPED','COMPLETED','REFUNDED'].includes(order.state)?'已支付':order.state==='PENDING'?'待付款':'未支付';
    return [['订单号',displayAdminNumber('M',order.reference)],['用户 / 收货人',order.customer_name],['商品摘要',order.product_summary],['订单金额',money(order.amount_minor)],
      ['支付状态',payment],['履约状态',stateNames[order.state]||'状态待确认'],['下单时间',Number.isSafeInteger(order.created_at)?new Date(order.created_at*1000).toLocaleString('zh-CN'):'—']];
  }
  function showDetail(order){
    const root=detail.querySelector('dl');root.replaceChildren();
    for(const [name,value] of fields(order)){
      const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=name;dd.textContent=print(value);root.append(dt,dd);
    }
    detail.hidden=false;list.hidden=true;q('[data-back]').focus();
  }
  function render(){
    const query=form.elements.keyword.value.trim().toLowerCase(),filter=form.elements.state.value;
    const selected=orders.filter(order=>(!query||[order.reference,displayAdminNumber('M',order.reference)].some(value=>String(value).toLowerCase().includes(query)))&&(filter==='ALL'||order.state===filter));
    rows.replaceChildren();
    for(const order of selected){
      const row=rows.insertRow();for(const [,value] of fields(order))row.insertCell().textContent=print(value);
      const open=document.createElement('button');open.type='button';open.textContent='查看详情';open.onclick=()=>showDetail(order);row.insertCell().append(open);
    }
    next.hidden=!cursor;
    notice.textContent=selected.length?`已显示 ${selected.length} 条订单`:cursor?'已读取的订单中没有匹配项，可查看下一页。':'没有符合条件的订单。';
  }
  async function query(append=false){
    const session=identity,id=++ticket,workspace=form.elements.workspace.value;
    const current=()=>id===ticket&&session&&session===getIdentity()&&form.elements.workspace.value===workspace;
    const selected=form.elements.state.value;
    if(!append){orders=[];cursor='';rows.replaceChildren();next.hidden=true;}
    if(!current())return;
    const platform=workspace===fPlatformWorkspace&&canReadFOrders(session);
    if(!platform&&!session.merchantWorkspaces.includes(workspace)){notice.textContent='请先选择已授权的商家工作区。';return;}
    notice.textContent='正在查询订单…';next.disabled=true;
    try{
      const status=supported.has(selected)?selected:'ALL';
      const route=platform?'/community-preview/community/admin':'/community-preview/community/operations';
      const request=platform?
        {operation:'mall_orders',params:{after_id:append?cursor:0,status}}:
        {workspace,operation:'community.orders_page',params:{limit:50,after_id:append?cursor:'',status}};
      const response=await fetch(route,{
        method:'POST',credentials:'same-origin',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(10000),
        headers:{'Content-Type':'application/json','X-CSRF-Token':session.csrf},
        body:JSON.stringify(request),
      });
      if(!current())return;
      if(response.status===403)throw Error('当前账号无权查询该商家的订单。');
      if(!response.ok)throw Error('查询未完成，请重试。');
      const {result}=await response.json();
      if(!current())return;
      const page=platform?result?.records:result?.orders;
      if(!Array.isArray(page)||(result.has_more&&(platform?!Number.isSafeInteger(result.next_cursor):!result.next_cursor)))throw Error('订单数据回包无效。');
      orders.push(...(platform?page.map(item=>({...item,state:item.order_state})):page));cursor=result.has_more?result.next_cursor:'';render();
    }catch(error){if(current())notice.textContent=error.name==='TimeoutError'?'查询超时，请重试。':error.message;}
    finally{if(current())next.disabled=false;}
  }
  form.onsubmit=event=>{event.preventDefault();query();};
  form.elements.workspace.onchange=()=>query();
  form.elements.state.onchange=()=>query();
  next.onclick=()=>query(true);
  q('[data-back]').onclick=()=>{detail.hidden=true;list.hidden=false;form.elements.keyword.focus();};
  return {
    open(){identity=getIdentity();if(!identity)return;panel.hidden=false;list.hidden=false;detail.hidden=true;
      const workspaces=identity.merchantWorkspaces;
      form.elements.workspace.replaceChildren(new Option('选择商家工作区',''),...workspaces.map(workspace=>new Option(displayAdminNumber('B',workspace),workspace)));
      if(canReadFOrders(identity)){
        form.elements.workspace.add(new Option('F 版商城（平台只读）',fPlatformWorkspace));
        form.elements.workspace.value=fPlatformWorkspace;
      }else if(workspaces.length===1)form.elements.workspace.value=workspaces[0];
      return query();},
    hide(){++ticket;identity=null;orders=[];cursor='';panel.hidden=true;form.reset();form.elements.workspace.replaceChildren();
      rows.replaceChildren();detail.querySelector('dl').replaceChildren();next.disabled=false;notice.textContent='';},
  };
}

function createPortalMerchantPoints(main,getIdentity) {
  const panel=document.createElement('section');panel.className='portal-mall-view portal-merchant-points';panel.hidden=true;
  panel.innerHTML=`<p role="status"></p><div data-points-list>
    <form class="portal-mall-filters"><label>商家工作区<select name="workspace" required></select></label>
      <label>积分关键词<input type="search" name="keyword" placeholder="订单号或记录编号"></label>
      <label>积分类型<select name="kind"><option value="ALL">全部类型</option></select></label><button type="submit">查询</button></form>
    <dl class="portal-points-summary"><dt>可用积分</dt><dd data-available>—</dd><dt>累计捐赠积分</dt><dd data-earned>—</dd>
      <dt>可抵扣金额</dt><dd data-cash>—</dd><dt>有效期</dt><dd>1 年</dd></dl>
    <div class="portal-mall-table"><table><thead><tr><th>记录编号</th><th>关联订单</th><th>积分类型</th><th>积分数量</th><th>抵扣金额</th><th>状态</th><th>发生时间</th><th>到期时间</th><th>操作</th></tr></thead><tbody></tbody></table></div>
    </div><article data-points-detail hidden><button type="button" data-back>返回积分流水</button><h2>积分流水详情</h2><dl></dl></article>`;
  main.append(panel);
  const q=selector=>panel.querySelector(selector),form=q('form'),table=q('tbody'),notice=q('[role=status]');
  const list=q('[data-points-list]'),detail=q('[data-points-detail]');
  const types={EARN:'获得积分',REDEEM:'使用积分',RETURN:'退回积分',EXPIRE:'过期积分'};
  for(const [type,name] of Object.entries(types))form.elements.kind.add(new Option(name,type));
  let identity=null,ticket=0,ledger=[];
  const text=value=>value===undefined||value===null||value===''?'—':String(value);
  const money=value=>Number.isSafeInteger(value)?'¥'+(value/100).toFixed(2):'—';
  const date=value=>Number.isSafeInteger(value)?new Date(value*1000).toLocaleString('zh-CN'):'—';
  function fields(record){
    return [['记录编号',record.id],['关联订单',record.reference],['积分类型',types[record.type]||'积分变动'],['积分数量',record.points],
      ['抵扣金额',money(record.points*10)],['状态',record.type==='EXPIRE'||Number.isSafeInteger(record.expires_at)&&record.expires_at<=Date.now()/1000?'已过期':'已生效'],
      ['发生时间',date(record.created_at)],['到期时间',date(record.expires_at)]];
  }
  function show(record){
    const root=detail.querySelector('dl');root.replaceChildren();
    for(const [label,value] of fields(record)){
      const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=text(value);root.append(dt,dd);
    }
    detail.hidden=false;list.hidden=true;q('[data-back]').focus();
  }
  function render(){
    const type=form.elements.kind.value,term=form.elements.keyword.value.trim().toLowerCase();
    const matches=ledger.filter(record=>(type==='ALL'||record.type===type)&&(!term||[record.id,record.reference].join(' ').toLowerCase().includes(term)));
    table.replaceChildren();
    for(const record of matches){
      const row=table.insertRow();for(const [,value] of fields(record))row.insertCell().textContent=text(value);
      const button=document.createElement('button');button.type='button';button.textContent='查看';button.onclick=()=>show(record);row.insertCell().append(button);
    }
    notice.textContent=matches.length?`已显示 ${matches.length} 条积分流水`:'暂无符合条件的积分流水。';
  }
  async function read(session,workspace,operation){
    const response=await fetch('/community-preview/community/operations',{
      method:'POST',credentials:'same-origin',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(10000),
      headers:{'Content-Type':'application/json','X-CSRF-Token':session.csrf},body:JSON.stringify({workspace,operation,params:{}}),
    });
    if(response.status===403)throw Error('当前账号无权读取该商家的积分。');
    if(!response.ok)throw Error('积分读取失败，请重新查询。');
    return (await response.json()).result;
  }
  async function query(){
    const session=identity,id=++ticket,workspace=form.elements.workspace.value;
    const current=()=>id===ticket&&session&&session===getIdentity()&&form.elements.workspace.value===workspace;
    ledger=[];table.replaceChildren();for(const name of ['available','earned','cash'])q('[data-'+name+']').textContent='—';
    if(!current())return;
    if(!session.merchantWorkspaces.includes(workspace)){notice.textContent='请先选择已授权的商家工作区。';return;}
    notice.textContent='正在读取积分…';
    try{
      const [summary,records]=await Promise.all([read(session,workspace,'community.points_summary'),read(session,workspace,'community.points_records')]);
      if(!current())return;
      if(!summary||!Array.isArray(records?.records))throw Error('积分返回无效，请重新查询。');
      q('[data-available]').textContent=text(summary.available_points);q('[data-earned]').textContent=text(summary.total_earned_points);
      q('[data-cash]').textContent=money(summary.cash_value_minor);ledger=records.records;render();
    }catch(error){if(current())notice.textContent=error.name==='TimeoutError'?'读取超时，请重新查询。':error.message;}
  }
  form.onsubmit=event=>{event.preventDefault();query();};form.elements.workspace.onchange=query;
  form.elements.kind.onchange=render;q('[data-back]').onclick=()=>{detail.hidden=true;list.hidden=false;form.elements.keyword.focus();};
  return {
    open(){identity=getIdentity();if(!identity)return;panel.hidden=false;list.hidden=false;detail.hidden=true;
      const workspaces=identity.merchantWorkspaces;
      form.elements.workspace.replaceChildren(new Option('选择商家工作区',''),...workspaces.map(workspace=>new Option(displayAdminNumber('B',workspace),workspace)));
      if(workspaces.length===1)form.elements.workspace.value=workspaces[0];return query();},
    hide(){++ticket;identity=null;ledger=[];panel.hidden=true;form.reset();form.elements.workspace.replaceChildren();table.replaceChildren();
      detail.querySelector('dl').replaceChildren();for(const name of ['available','earned','cash'])q('[data-'+name+']').textContent='—';notice.textContent='';},
  };
}

function createPortalMallCatalog(main,getIdentity) {
  const panel=document.createElement('section');panel.className='portal-mall-view portal-mall-catalog';panel.hidden=true;
  panel.innerHTML=`<p role="status"></p><div data-platform-showcase></div>
    <div data-catalog-list><form class="portal-mall-filters">
      <label>商家工作区<select name="workspace" required></select></label><label>搜索商品<input type="search" name="keyword" placeholder="商品名称或编号"></label>
      <label>商品状态<select name="status"><option value="ALL">全部状态</option><option value="ACTIVE">销售中</option><option value="HIDDEN">已隐藏</option></select></label>
      <button type="submit">查询</button></form>
      <button type="button" data-add>新建商品</button>
      <div class="portal-mall-table"><table><thead><tr><th>商品</th><th>编号</th><th>名称</th><th>状态</th><th>单价</th><th>可售库存</th><th>操作</th></tr></thead><tbody></tbody></table></div>
      <button type="button" data-next hidden>下一页</button></div>
    <article data-detail hidden><button type="button" data-detail-back>返回商品列表</button><h2>商品详情</h2><dl></dl></article>
    <form class="portal-catalog-editor" hidden><h2 data-editor-title></h2><div data-item-fields>
      <label>商品编号<input name="id" pattern="[A-Za-z0-9_\\-]{1,64}" required></label>
      <label>商品名称<input name="name" maxlength="120" required></label>
      <label>商品描述<textarea name="description" maxlength="2000"></textarea></label>
      <label>商品图片<input name="image" type="file" accept="image/jpeg,image/png,image/webp"><small>800 × 800 像素，最大 500KB。</small></label>
      <img data-preview alt="商品图片预览" hidden>
      <label>展示顺序<input name="sort" type="number" step="1" value="0" required></label>
      <label>销售状态<select name="status"><option value="ACTIVE">销售中</option><option value="HIDDEN">已隐藏</option></select></label>
    </div><div data-price-fields>
      <label>单价（元）<input name="price" type="number" min="0.01" max="1000000" step="0.01" required></label>
      <label>可售库存<input name="stock" type="number" min="0" max="100000000" step="1" value="0" required></label>
      <label class="catalog-toggle"><input name="enabled" type="checkbox" checked>允许购买</label>
    </div><div class="catalog-actions"><button type="submit">保存</button><button type="button" data-cancel>取消</button></div></form>`;
  main.append(panel);
  const q=selector=>panel.querySelector(selector), list=q('[data-catalog-list]'), edit=q('.portal-catalog-editor');
  const filters=list.querySelector('form'), tbody=q('tbody'), detail=q('[data-detail]'), next=q('[data-next]'), notice=q('[role=status]');
  const itemFields=q('[data-item-fields]'), showcase=q('[data-platform-showcase]');
  const field=name=>edit.elements.namedItem(name);
  let identity=null,page='',version=0,busy=false,items=[],prices=new Map(),cursor='',record=null,priceRevision=0,image=null,imagePending=false;
  const text=value=>value===undefined||value===null||value===''?'—':String(value);
  const money=amount=>Number.isSafeInteger(amount)?'¥'+(amount/100).toFixed(2):'未设置';
  const activeImage=value=>typeof value==='string'&&/^data:image\/(?:png|jpeg|webp);base64,[A-Za-z0-9+/]+=*$/.test(value);
  async function request(session,workspace,service,operation,params={}) {
    if(session!==getIdentity()||!session.merchantWorkspaces.includes(workspace))throw Error('商家工作区授权已变化。');
    const response=await fetch('/community-preview/community/'+service,{method:'POST',credentials:'same-origin',redirect:'error',cache:'no-store',
      headers:{'Content-Type':'application/json','X-CSRF-Token':session.csrf},signal:AbortSignal.timeout(12000),
      body:JSON.stringify({workspace,operation:service==='operations'?'community.'+operation:operation,params})});
    if(response.status===403)throw Error('当前账号无权操作该商家的商品。');
    if(response.status===409)throw Error('数据版本已变化，请重新查询后再操作。');
    if(!response.ok)throw Error('操作未确认，请重新查询核对。');
    const reply=await response.json();
    if(!reply||!Object.prototype.hasOwnProperty.call(reply,'result'))throw Error('接口返回不完整，请重新查询。');
    return reply.result;
  }
  async function act(operation) {
    if(busy||!identity)return;
    const session=identity,ticket=++version,workspace=filters.elements.workspace.value;
    const current=()=>ticket===version&&session===getIdentity()&&workspace===filters.elements.workspace.value;
    if(!current())return;
    if(!workspace){notice.textContent='请先选择已授权的商家工作区。';return;}
    busy=true;panel.setAttribute('aria-busy','true');
    try{await operation(session,workspace,current);}
    catch(error){if(current())notice.textContent=error.name==='TimeoutError'?'请求超时，请重新查询核对。':error.message;}
    finally{if(current()){busy=false;panel.removeAttribute('aria-busy');}}
  }
  const button=(label,run)=>{const node=document.createElement('button');node.type='button';node.textContent=label;node.onclick=run;return node;};
  function imageNode(item){
    if(!activeImage(item.image_data))return document.createTextNode('—');
    const node=document.createElement('img');node.src=item.image_data;node.alt=item.name||'商品图片';node.className='portal-catalog-thumb';return node;
  }
  function itemDetails(item){
    const price=prices.get(item.id),root=detail.querySelector('dl');root.replaceChildren();
    for(const [label,value] of [['商品编号',displayAdminNumber('P',item.id)],['商品名称',item.name],['商品描述',item.description],['单价',money(price?.unit_minor)],['可售库存',price?.stock],['购买状态',price?.enabled?'允许购买':price?'已暂停':'未设置'],['展示顺序',item.sort]]){
      const dt=document.createElement('dt'),dd=document.createElement('dd');dt.textContent=label;dd.textContent=text(value);root.append(dt,dd);
    }
    detail.hidden=false;list.hidden=true;q('[data-detail-back]').focus();
  }
  function render(){
    const filter=filters.elements.status.value,search=filters.elements.keyword.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
    const matched=items.filter(item=>(filter==='ALL'||filter===item.status)&&search.every(term=>[item.id,item.name,item.description].join(' ').toLowerCase().includes(term)));
    tbody.replaceChildren();
    for(const item of matched){
      const row=tbody.insertRow(),price=prices.get(item.id);row.insertCell().append(imageNode(item));
      for(const value of [item.id,item.name,item.status==='ACTIVE'?'销售中':item.status==='HIDDEN'?'已隐藏':'待确认',money(price?.unit_minor),price?.stock])row.insertCell().textContent=text(value);
      const actions=row.insertCell();actions.append(button('查看详情',()=>itemDetails(item)),button(page==='price-stock'?'调整价格与库存':'编辑',()=>openEditor(item)));
    }
    notice.textContent=matched.length?`已显示 ${matched.length} 件商品`:cursor?'本页没有匹配商品，可查看下一页。':'没有符合条件的商品。';
    next.hidden=!cursor;
  }
  async function load(session,workspace,current,append=false){
    notice.textContent='正在读取商品…';
    const [catalogResult,pricingResult]=await Promise.allSettled([
      request(session,workspace,'operations','merchant_settings',append?{after_id:cursor}:{}),
      append?Promise.resolve(null):request(session,workspace,'commerce','price_list'),
    ]);
    if(!current())return;
    if(catalogResult.status==='rejected')throw catalogResult.reason;
    const catalog=catalogResult.value;
    if(!Array.isArray(catalog?.items)||(catalog.has_more&&!catalog.next_cursor))throw Error('商品数据不完整。');
    if(!append){
      items=[];
      const pricing=pricingResult.status==='fulfilled'?pricingResult.value:null;
      prices=new Map(Array.isArray(pricing?.records)?pricing.records.map(price=>[price.item_id,price]):[]);
    }
    items.push(...catalog.items);cursor=catalog.has_more?catalog.next_cursor:'';render();
    if(!append&&(pricingResult.status==='rejected'||!Array.isArray(pricingResult.value?.records))){
      const reason=pricingResult.status==='rejected'?pricingResult.reason?.message:'价格接口返回不完整';
      notice.textContent=(items.length?'商品资料已读取。':'本页暂无商品。')+'价格与库存未读到：'+(reason||'请重新查询。');
    }
  }
  function query(append=false){
    if(!append){items=[];prices.clear();cursor='';tbody.replaceChildren();next.hidden=true;}
    return act((session,workspace,current)=>load(session,workspace,current,append));
  }
  function preview(){const node=q('[data-preview]');node.hidden=!image;if(image)node.src=image.data;else node.removeAttribute('src');}
  function openEditor(item){
    return act(async(session,workspace,current)=>{
      const price=item?await request(session,workspace,'commerce','price_read',{item_id:item.id}):null;
      if(!current())return;
      record=item;priceRevision=price?.revision||0;imagePending=false;image=item&&activeImage(item.image_data)?{data:item.image_data,name:item.image_name}:null;
      edit.reset();field('id').value=item?.id||'';field('id').readOnly=!!item;
      field('name').value=item?.name||'';field('description').value=item?.description||'';
      field('sort').value=item?.sort??0;field('status').value=item?.status||'ACTIVE';
      field('price').value=price?(price.unit_minor/100).toFixed(2):'';field('stock').value=price?.stock??0;field('enabled').checked=price?.enabled??true;
      itemFields.hidden=page==='price-stock';for(const input of itemFields.querySelectorAll('input,select,textarea'))input.disabled=itemFields.hidden;
      q('[data-editor-title]').textContent=page==='price-stock'?'调整价格与库存':item?'编辑商品':'新建商品';
      preview();list.hidden=true;detail.hidden=true;edit.hidden=false;notice.textContent='';(itemFields.hidden?field('price'):field('name')).focus();
    });
  }
  field('image').onchange=async()=>{
    const file=field('image').files[0],selected=identity,ticket=version;if(!file)return;
    const current=()=>ticket===version&&selected===identity&&selected===getIdentity()&&field('image').files[0]===file;
    imagePending=true;image=null;preview();
    try {
      if(!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>512000)throw Error('商品图片须为 JPG、PNG 或 WebP，且不超过 500KB。');
      const bitmap=await createImageBitmap(file);
      try{if(bitmap.width!==800||bitmap.height!==800)throw Error('商品图片须为 800 × 800 像素。');}finally{bitmap.close();}
      const data=await new Promise((resolve,reject)=>{const reader=new FileReader();reader.onload=()=>resolve(reader.result);reader.onerror=reject;reader.readAsDataURL(file);});
      if(current()){image={data,name:file.name};preview();}
    }catch(error){if(current())notice.textContent=error.message;}
    finally{if(current())imagePending=false;}
  };
  edit.onsubmit=event=>{
    event.preventDefault();
    if(imagePending){notice.textContent='商品图片仍在读取。';return;}
    return act(async(session,workspace,current)=>{
      const itemId=page==='price-stock'?record?.id:field('id').value;
      const unitMinor=Math.round(Number(field('price').value)*100),stock=Number(field('stock').value);
      if(!itemId||!Number.isSafeInteger(unitMinor)||unitMinor<1||!Number.isSafeInteger(stock)||stock<0)throw Error('请填写有效的商品价格和库存。');
      const itemPage=page!=='price-stock';
      if(itemPage){
        if(!image)throw Error('请上传商品图片。');
        await request(session,workspace,'operations','item',{item:{id:itemId,name:field('name').value.trim(),description:field('description').value,
          status:field('status').value,sort:Number(field('sort').value),image_name:image.name,image_data:image.data}});
      }
      if(!current())return;
      try{await request(session,workspace,'commerce','price_set',{item_id:itemId,expected_revision:priceRevision,unit_minor:unitMinor,stock,enabled:field('enabled').checked});}
      catch(error){
        if(itemPage&&current()){edit.hidden=true;list.hidden=false;throw Error('商品资料已保存，价格库存未确认。请重新查询，并在价格与库存页核对。');}
        throw error;
      }
      if(!current())return;
      edit.hidden=true;list.hidden=false;await load(session,workspace,current);if(current())notice.textContent='已保存并重新读取商品、价格与库存。';
    });
  };
  function returnToList(){++version;busy=false;imagePending=false;panel.removeAttribute('aria-busy');list.hidden=false;edit.hidden=true;detail.hidden=true;}
  filters.onsubmit=event=>{event.preventDefault();query();};
  filters.elements.workspace.onchange=()=>{returnToList();query();};filters.elements.status.onchange=render;
  q('[data-add]').onclick=()=>openEditor(null);next.onclick=()=>query(true);
  q('[data-cancel]').onclick=q('[data-detail-back]').onclick=returnToList;
  return {
    open(view){identity=getIdentity();if(!identity)return;page=view;panel.hidden=false;returnToList();
      q('[data-add]').hidden=view==='price-stock';showcase.hidden=view==='price-stock';
      if(!showcase.hidden)window.communityMountPortalShowcase?.(showcase);
      const workspaces=identity.merchantWorkspaces;
      filters.elements.workspace.replaceChildren(new Option('选择商家工作区',''),...workspaces.map(workspace=>new Option(displayAdminNumber('B',workspace),workspace)));
      if(workspaces.length===1)filters.elements.workspace.value=workspaces[0];return query();},
    hide(){returnToList();identity=null;panel.hidden=true;items=[];prices.clear();cursor='';tbody.replaceChildren();detail.querySelector('dl').replaceChildren();
      filters.reset();filters.elements.workspace.replaceChildren();edit.reset();record=null;image=null;preview();notice.textContent='';},
  };
}

 let portalMallOrders,portalMerchantPoints,portalMallCatalog;
 function openMallReadPage(target){
  if(!homeContext)return;
  select(null,false);
  home.hidden=true;
  homeButton.removeAttribute('aria-current');
  back.hidden=false;
  pageTitle.textContent={'mall-orders':'订单查询','merchant-points':'商家积分','catalog-management':'商品管理','price-stock':'价格与库存'}[target];
  pageTitle.hidden=false;
  const route='merchant-workbench='+target;
  setWorkspaceRoute(route);
  markWorkspaceNavigation(route);
  if(target==='mall-orders'){portalMallOrders ||= createPortalMallOrders(main,()=>homeContext);portalMallOrders.open();}
  else if(target==='merchant-points'){portalMerchantPoints ||= createPortalMerchantPoints(main,()=>homeContext);portalMerchantPoints.open();}
  else{portalMallCatalog ||= createPortalMallCatalog(main,()=>homeContext);portalMallCatalog.open(target);}
  pageTitle.tabIndex=-1;
  pageTitle.focus();
 }
function createPortalBankReconciliation(host, getIdentity) {
  const panel=document.createElement('section');
  panel.className='portal-bank-reconciliation portal-mall-view';
  panel.hidden=true;
  panel.innerHTML=`<form class="portal-mall-filters">
    <label>账单范围<select name="scope" required></select></label>
    <label>账单类型<select name="kind"><option value="TRADE">交易</option><option value="SPLIT">分账</option></select></label>
    <label>账单日期<input type="date" name="date" required></label>
    <label>多关键字<input type="search" name="keyword" placeholder="交易单号、订单号、门店或商家"></label>
    <div class="catalog-actions">
      <button type="submit" data-operation="bill_fetch">查询账单</button>
      <button type="submit" data-operation="bill_rows">查看明细</button>
      <button type="submit" data-operation="bill_reconcile">核对账单</button>
      <button type="submit" data-operation="bill_audit">核对历史</button>
    </div>
  </form>
  <p role="status" aria-live="polite"></p>
  <div class="portal-mall-table"><table><thead><tr>
    <th>账单日期</th><th>账单类型</th><th>交易时间</th><th>商户订单号</th><th>微信订单号</th>
    <th>关联单号</th><th>金额</th><th>状态</th><th>核对结果</th><th>操作</th>
  </tr></thead><tbody></tbody></table></div>
  <button type="button" data-next hidden>下一页</button>
  <section data-details hidden aria-label="账单详情"><h3>账单详情</h3><dl></dl><button type="button" data-close>关闭详情</button></section>`;
  host.append(panel);
  const form=panel.querySelector('form'), status=panel.querySelector('[role=status]');
  const tbody=panel.querySelector('tbody'), next=panel.querySelector('[data-next]');
  const details=panel.querySelector('[data-details]'), detailFields=details.querySelector('dl');
  let identity=null, choices=[], revision=0, pending=false, continuation=null;
  const text=value=>value==null||value===''?'—':typeof value==='object'?JSON.stringify(value):String(value);
  const pick=(record,...keys)=>keys.map(key=>record[key]).find(value=>value!=null&&value!=='');
  function closeDetail(){
    details.hidden=true;
    detailFields.replaceChildren();
  }
  function clear(){
    revision++;
    continuation=null;
    next.hidden=true;
    tbody.replaceChildren();
    closeDetail();
    status.textContent='';
  }
  function controls(){
    for(const button of form.querySelectorAll('button'))button.disabled=pending||!choices.length;
    next.disabled=pending;
  }
  function showRows(records,operation,append){
    if(!append)tbody.replaceChildren();
    const words=form.elements.keyword.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
    for(const record of Array.isArray(records)?records:[]){
      if(!record||typeof record!=='object'||Array.isArray(record))continue;
      const search=Object.values(record).map(text).join(' ').toLowerCase();
      if(!words.every(word=>search.includes(word)))continue;
      const row=tbody.insertRow();
      for(const value of [form.elements.date.value,form.elements.kind.value==='TRADE'?'交易':'分账',
        pick(record,'交易时间','分账时间','created_at'),pick(record,'商户订单号','商户分账单号','商户分账/回退单号','reference'),
        pick(record,'微信订单号','transaction_id'),pick(record,'微信分账/回退单号','分账明细单号','商户退款单号','微信退款单号','request_id'),
        pick(record,'订单金额','总金额','退款金额','金额','分账金额'),pick(record,'交易状态','退款状态','处理状态','分账结果','status'),
        operation==='bill_audit'?pick(record,'state','result','finance_status'):null])row.insertCell().textContent=text(value);
      const button=document.createElement('button');button.type='button';button.textContent='查看详情';
      button.onclick=()=>{
        detailFields.replaceChildren();
        for(const [key,value]of Object.entries(record)){
          const term=document.createElement('dt'),description=document.createElement('dd');
          term.textContent=key;description.textContent=text(value);detailFields.append(term,description);
        }
        details.hidden=false;
        details.querySelector('button').focus();
      };
      row.insertCell().append(button);
    }
  }
  async function request(operation,cursor){
    if(pending||!identity||!form.reportValidity())return;
    const selected=choices[Number(form.elements.scope.value)];
    if(!selected)return;
    const context=identity, marker=revision;
    const current=()=>marker===revision&&context===identity&&context===getIdentity()&&!panel.hidden;
    const params={kind:form.elements.kind.value,bill_date:form.elements.date.value};
    if(operation==='bill_rows')params.offset=cursor??0;
    if(operation==='bill_audit')params.after_id=cursor??'';
    pending=true;controls();closeDetail();status.textContent='正在读取微信账单…';
    if(cursor==null){tbody.replaceChildren();continuation=null;next.hidden=true;}
    try{
      const endpoint=selected.scope==='MERCHANT'?'merchant-bills':'provider-actions';
      const response=await fetch('/community-preview/community/'+endpoint,{
        method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',
        headers:{'Content-Type':'application/json','X-CSRF-Token':context.csrf},
        body:JSON.stringify({workspace:selected.workspace,operation,params}),
      });
      if(!current())return;
      if(!response.ok)throw new Error(response.status===403?'当前账单授权已失效。':'账单请求未确认，请先查询原记录。');
      const {result}=await response.json();
      if(!current())return;
      if(!result||typeof result!=='object'||Array.isArray(result))throw new Error('账单回执无法读取。');
      if(operation==='bill_rows'||operation==='bill_audit'){
        showRows(result.records,operation,cursor!=null);
        const following=operation==='bill_rows'?result.next_offset:result.next_cursor;
        const usable=operation==='bill_rows'?Number.isSafeInteger(following)&&following>params.offset:
          typeof following==='string'&&following!==''&&following!==params.after_id;
        continuation=result.has_more===true&&usable?{operation,cursor:following}:null;
        next.hidden=!continuation;
        status.textContent=tbody.rows.length?'已读取 '+tbody.rows.length+' 条符合条件的记录。':'暂无符合条件的记录。';
      }else{
        status.textContent=[result.label,result.finance_status].filter(value=>typeof value==='string'&&value).join(' · ')||
          (operation==='bill_fetch'?'查询完成，可查看明细。':'已收到核对回执，可查看核对历史。');
      }
    }catch(error){
      if(current()){clear();status.textContent=error.message||'账单请求未确认。';}
    }finally{pending=false;controls();}
  }
  form.addEventListener('input',clear);
  form.onsubmit=event=>{
    event.preventDefault();
    if(event.submitter?.dataset.operation)void request(event.submitter.dataset.operation);
  };
  next.onclick=()=>{if(continuation)void request(continuation.operation,continuation.cursor);};
  details.querySelector('button').onclick=closeDetail;
  return {
    open(){
      clear();form.reset();identity=getIdentity();
      choices=identity?.financeWorkspaces||[];
      form.elements.scope.replaceChildren(new Option('选择已授权账单范围',''),
        ...choices.map(({scope,workspace},index)=>new Option((scope==='STORE'?'门店':'整商户')+' · '+workspace,index)));
      if(choices.length===1)form.elements.scope.value='0';
      panel.hidden=false;
      if(!choices.length)status.textContent='当前账号没有微信账单授权。';
      controls();
    },
    hide(){
      clear();form.reset();panel.hidden=true;identity=null;choices=[];
      form.elements.scope.replaceChildren();
    },
  };
}

 let portalBankReconciliation;
 function openBankReconciliation(){
  if(!homeContext)return;
  if(!homeContext.financeWorkspaces.length){showFinanceUnavailable('对账管理');return;}
  select(null,false);
  home.hidden=true;
  homeButton.removeAttribute('aria-current');
  back.hidden=false;
  pageTitle.textContent='对账管理';
  pageTitle.hidden=false;
  setWorkspaceRoute('merchant-workbench=reconciliation');
  markWorkspaceNavigation('merchant-workbench=reconciliation');
  portalBankReconciliation ||= createPortalBankReconciliation(main,()=>homeContext);
  portalBankReconciliation.open();
  pageTitle.tabIndex=-1;
  pageTitle.focus();
 }
 function openMerchantWorkbench(target){
  if(!homeContext)return;
  if(target==='workbenchMain'){select(null);return;}
  if(target==='reconciliation'){openBankReconciliation();return;}
  if(openFinanceReport(target))return;
  if(['mall-orders','merchant-points','catalog-management','price-stock'].includes(target)){openMallReadPage(target);return;}
  if(target==='mall-payee-settings'){void openMallPayee();return;}
  if(target==='split-settings'||target==='points-tier-settings'){openPortalBusinessSettings(target);return;}
  if(target==='advertising'||target==='advertising-new'){openPortalAds(target);return;}
  if(target==='store-profile')showFinanceUnavailable('门店资料');
 }
 function showFinanceUnavailable(title){
  select(null,false);
  home.hidden=false;
  const message=document.createElement('p');
  message.dataset.portalFinanceStatus='';
  message.setAttribute('role','status');
  message.textContent='当前管理范围无法打开'+title+'。';
  home.prepend(message);
  setWorkspaceRoute('');
 }
 function openFinanceReport(target){
  const routes={
   'orders-section':[orderSettlementNav,'community_orders'],
   'split-records':[snapshotNav,'community_earnings'],
   orderDetails:[refundNav,'community_refunds']
  };
  if(!Object.hasOwn(routes,target))return false;
  const [button,operation]=routes[target];
  if(button.hidden||buttons[reportIndex].hidden||(!rootAuthority()&&!directoryCapability(operation)))showFinanceUnavailable(button.textContent);
  else button.click();
  return true;
 }
 function applyWorkspaceRoute(){
  if(!homeContext)return;
  if(location.hash==='#merchant-review'||location.hash.startsWith('#merchant-review?')){openMerchantReview(location.hash.slice('#merchant-review'.length).replace(/^\?/,''));return;}
  if(location.hash==='#orders-settlement'){openFinanceReport('orders-section');return;}
  if(location.hash==='#community-revenue'){buttons[reportIndex].click();return;}
  if(location.hash==='#split-details'){openFinanceReport('split-records');return;}
  if(location.hash==='#refund-management'){openFinanceReport('orderDetails');return;}
  const prefix='#merchant-workbench=';if(!location.hash.startsWith(prefix))return;
  let target;
  try{target=decodeURIComponent(location.hash.slice(prefix.length))||'workbenchMain';}
  catch(_){return;}
  openMerchantWorkbench(target);
 }
 window.addEventListener('hashchange',applyWorkspaceRoute);queueMicrotask(applyWorkspaceRoute);
for(const [index,read] of [[merchantIndex,()=>document.getElementById('platformMerchants')?.click()],[memberIndex,()=>queryMembers()]]){
    let pending=null;
    buttons[index]?.addEventListener('click',()=>{
        const marker=homeContext;
        if(!marker||buttons[index].hidden||pending===marker)return;
        pending=marker;
        queueMicrotask(()=>{if(pending!==marker)return;pending=null;if(activeIndex===index&&homeContext===marker&&!buttons[index].hidden)read();});
    });
}

 const orderSettlementNav=document.createElement('button');orderSettlementNav.type='button';orderSettlementNav.textContent='订单与结算';orderSettlementNav.addEventListener('click',()=>{reportRoute='orders';select(reportIndex);updatePeriodInputs(true);void loadReportCommunities();snapshotMode='list';snapshotKind='split';if(reportRecord?.operation!=='community_orders')clearReport('');else snapshotList();buttons[reportIndex].removeAttribute('aria-current');orderSettlementNav.setAttribute('aria-current','page');snapshotNav.removeAttribute('aria-current');refundNav.removeAttribute('aria-current');const group=orderSettlementNav.closest?.('details');if(group)group.open=true;setWorkspaceRoute('orders-settlement');syncSnapshotTitle();});tradeNavigation.items.append(orderSettlementNav);
 const snapshotNav=document.createElement('button');snapshotNav.type='button';snapshotNav.textContent='分账明细';snapshotNav.addEventListener('click',()=>{const changed=activeIndex===reportIndex&&reportRoute!=='split';reportRoute='split';select(reportIndex);updatePeriodInputs(true);if(changed&&typeof window.communitySectionChanged==='function')window.communitySectionChanged();snapshotKind='split';if(reportRecord?.operation!=='community_earnings')clearReport('');snapshotList();if(typeof buttons!=='undefined')buttons[reportIndex]?.removeAttribute?.('aria-current');else if(pageTitle)pageTitle.textContent='分账快照';if(typeof orderSettlementNav!=='undefined')orderSettlementNav.removeAttribute('aria-current');if(typeof snapshotNav.setAttribute==='function')snapshotNav.setAttribute('aria-current','page');refundNav.removeAttribute?.('aria-current');const group=snapshotNav.closest?.('details');if(group)group.open=true;if(typeof setWorkspaceRoute==='function')setWorkspaceRoute('split-details');void loadReportCommunities();});tradeNavigation.items.append(snapshotNav);
 const refundNav=document.createElement('button');refundNav.type='button';refundNav.textContent='退款管理';refundNav.addEventListener('click',()=>{const changed=activeIndex===reportIndex&&reportRoute!=='refund';reportRoute='refund';select(reportIndex);updatePeriodInputs();if(changed&&typeof window.communitySectionChanged==='function')window.communitySectionChanged();snapshotKind='refund';if(reportRecord?.operation!=='community_refunds')clearReport('');snapshotList();if(typeof buttons!=='undefined')buttons[reportIndex]?.removeAttribute?.('aria-current');if(typeof orderSettlementNav!=='undefined')orderSettlementNav.removeAttribute('aria-current');if(typeof refundNav.setAttribute==='function')refundNav.setAttribute('aria-current','page');snapshotNav.removeAttribute?.('aria-current');const group=refundNav.closest?.('details');if(group)group.open=true;if(typeof setWorkspaceRoute==='function')setWorkspaceRoute('refund-management');void loadReportCommunities();});tradeNavigation.items.append(refundNav);
 const bankReconciliationNav=document.createElement('button');
 bankReconciliationNav.type='button';
 bankReconciliationNav.className='admin-nav-link';
 bankReconciliationNav.textContent='对账管理';
 bankReconciliationNav.addEventListener('click',openBankReconciliation);
 tradeNavigation.items.append(bankReconciliationNav);
 workspaceRouteNavigation.set('merchant-workbench=reconciliation',bankReconciliationNav);
 const adNav=document.createElement('button'),adNewNav=document.createElement('button');adNav.type=adNewNav.type='button';adNav.className=adNewNav.className='admin-nav-link';adNav.textContent='广告列表';adNewNav.textContent='新建广告';adNav.addEventListener('click',()=>openMerchantWorkbench('advertising','广告列表'));adNewNav.addEventListener('click',()=>openMerchantWorkbench('advertising-new','新建广告'));marketingNavigation.items.append(adNav,adNewNav);
 const mallLinks=[['商品管理','catalog-management'],['价格与库存','price-stock'],['订单查询','mall-orders'],['商家积分','merchant-points']].map(([label,target])=>{const link=document.createElement('button');link.type='button';link.className='admin-nav-link';link.textContent=label;link.addEventListener('click',()=>openMerchantWorkbench(target,label));mallNavigation.items.append(link);return link;});
 const splitSettingsNav=document.createElement('button');splitSettingsNav.type='button';splitSettingsNav.className='admin-nav-link';splitSettingsNav.textContent='分账配置';splitSettingsNav.addEventListener('click',()=>openMerchantWorkbench('split-settings','分账配置'));systemNavigation.items.append(splitSettingsNav);
 const mallPayeeNav=document.createElement('button');
 mallPayeeNav.type='button';mallPayeeNav.className='admin-nav-link';mallPayeeNav.textContent='爱心商城收款设置';
 mallPayeeNav.hidden=true;mallPayeeNav.addEventListener('click',openMallPayee);platformNavigation.items.append(mallPayeeNav);
 workspaceRouteNavigation.set('merchant-workbench=mall-payee-settings',mallPayeeNav);
 const pointsTierNav=document.createElement('button');pointsTierNav.type='button';pointsTierNav.className='admin-nav-link';pointsTierNav.textContent='积分抵扣档次';pointsTierNav.addEventListener('click',()=>openMerchantWorkbench('points-tier-settings','积分抵扣档次'));systemNavigation.items.append(pointsTierNav);
 const merchantReviewNav=document.createElement('button');merchantReviewNav.type='button';merchantReviewNav.className='admin-nav-link';merchantReviewNav.textContent='商家审核';merchantReviewNav.addEventListener('click',openMerchantReview);merchantNavigation.items.prepend(buttons[merchantIndex],merchantReviewNav,buttons[memberIndex]);
 // Owner-approved information architecture: remove invented community-entry pages
 // from navigation and expose only community revenue, participating merchants,
 // project users and current administrator settings.
 communityNavigation.group.querySelector('summary').textContent='社区收益';
 marketingNavigation.group.querySelector('summary').textContent='广告管理';
 buttons[reportIndex].textContent='分账金额列表';communityNavigation.items.append(buttons[reportIndex]);
 buttons[reportIndex].addEventListener('click',()=>{reportRoute='revenue';updatePeriodInputs(true);snapshotKind='split';const needsLoad=reportRecord?.operation!=='community_earnings';if(needsLoad)clearReport('');snapshotList();orderSettlementNav.removeAttribute('aria-current');snapshotNav.removeAttribute('aria-current');refundNav.removeAttribute('aria-current');setWorkspaceRoute('community-revenue');void loadReportCommunities();});
 const customerNavigationIndex=panels.indexOf(document.getElementById('customerProfile').closest('section'));
 buttons[customerNavigationIndex].textContent='个人资料';buttons[customerNavigationIndex].addEventListener('click',()=>document.getElementById('readProfile').click());systemNavigation.items.prepend(buttons[customerNavigationIndex]);
 buttons[panels.indexOf(platformPanel)].addEventListener('click',()=>openPlatformHomeView('platform_overview'));
 const userListNav=document.createElement('button');userListNav.type='button';userListNav.className='admin-nav-link';userListNav.textContent='用户列表';userListNav.addEventListener('click',()=>openPlatformHomeView('platform_customers'));userNavigation.items.append(userListNav);
 workspaceRouteNavigation.set('merchant-review',merchantReviewNav);workspaceRouteNavigation.set('platform-customers',userListNav);workspaceRouteNavigation.set('merchant-workbench=advertising',adNav);workspaceRouteNavigation.set('merchant-workbench=advertising-new',adNewNav);workspaceRouteNavigation.set('merchant-workbench=split-settings',splitSettingsNav);workspaceRouteNavigation.set('merchant-workbench=points-tier-settings',pointsTierNav);
 for(const [index,target]of ['catalog-management','price-stock','mall-orders','merchant-points'].entries())workspaceRouteNavigation.set('merchant-workbench='+target,mallLinks[index]);
 const refreshNavigationGroups=()=>{for(const {group,items}of navigationGroups.values())group.hidden=!Array.from(items.children).some(item=>!item.hidden);};
 // ROLE_HOME_BEGIN: trusted session projection only; navigation never grants authority.
 const homeHero=document.createElement('header'),homeEyebrow=document.createElement('p'),homeHeroTitle=document.createElement('h2'),homeHeroActions=document.createElement('div');
 homeHero.className='admin-home-hero';homeEyebrow.className='admin-home-eyebrow';homeHeroActions.className='admin-home-hero-actions';homeHero.append(homeEyebrow,homeHeroTitle,intro,homeHeroActions);home.insertBefore(homeHero,cards);
 let homeContext=null,homeRevision=0,homeMetricNodes=new Map(),homeTrendNodes=[];
 function merchantReviewAllowed(){return !!homeContext?.reviewer||platformOwnerHome()||rootAuthority();}
 const financeDirectoryHome=()=>homeContext?.workspace==='platform_community_finance';
 const platformHome=()=>!!homeContext&&['PLATFORM_OWNER','PLATFORM_REVIEWER'].includes(homeContext.role);
 const platformOwnerHome=()=>!!homeContext&&homeContext.role==='PLATFORM_OWNER';
 const platformReviewerHome=()=>!!homeContext&&homeContext.role==='PLATFORM_REVIEWER';
 const communityHome=()=>!!homeContext&&['CUSTOMER','COMMUNITY_ADMIN','MERCHANT_ADMIN'].includes(homeContext.role);
 const communityManagerHome=()=>!!homeContext&&['COMMUNITY_ADMIN','MERCHANT_ADMIN'].includes(homeContext.role);
 const customerHome=()=>!!homeContext&&homeContext.role==='CUSTOMER';
 const authorityHome=()=>!!homeContext&&!!homeContext.admin;
 const rootAuthority=()=>authorityHome()&&homeContext.admin.kind==='ROOT';
 const directoryCapability=operation=>!homeContext?.admin||homeContext.admin.capabilities.includes('/community/directory#'+operation);
 function syncRoleNavigation(){
  platformCommunityActions.hidden=!homeContext?.platformDirectoryWorkspace||!platformOwnerHome();
  const allowed=new Set();
  if(customerHome()){allowed.add(customerIndex);allowed.add(openIndex);}
  if(communityManagerHome())for(const index of [customerIndex,profileIndex,openIndex,reportIndex,promotionIndex,memberIndex])allowed.add(index);
  if(platformHome()&&directoryCapability('list'))allowed.add(reviewIndex);
  if(platformOwnerHome())for(const index of [panels.indexOf(platformPanel),merchantIndex,receiverIndex])allowed.add(index);
  if(authorityHome())allowed.add(authorityIndex);
  if(homeContext)allowed.add(securityIndex);
  if(rootAuthority())for(const index of [profileIndex,openIndex,reportIndex,panels.indexOf(platformPanel),merchantIndex,promotionIndex,memberIndex])allowed.add(index);
  const operations=new Map([[profileIndex,['mine','status','register','update','submit']],[openIndex,['status','join','leave','members']],[reportIndex,['community_orders','community_earnings','community_refunds']],[promotionIndex,['promotions','promotion_create','promotion_state']],[memberIndex,['members']],[reviewIndex,['list','status','review']],[panels.indexOf(platformPanel),['platform_overview','platform_orders','platform_customers','platform_audit']],[merchantIndex,['platform_merchants','platform_merchant_state']],[receiverIndex,['community_receiver_list','community_receiver_read','community_receiver_bind']]]);
  for(const [index,required]of operations)if(!rootAuthority()&&allowed.has(index)&&!required.some(directoryCapability))allowed.delete(index);
  buttons.forEach((button,index)=>{button.hidden=!allowed.has(index);});
  snapshotNav.hidden=refundNav.hidden=!(rootAuthority()||(communityManagerHome()&&['community_earnings','community_refunds'].some(directoryCapability)));
  adNav.hidden=adNewNav.hidden=!rootAuthority();
  bankReconciliationNav.hidden=!homeContext?.financeWorkspaces.length;
  mallLinks.forEach(link=>{link.hidden=!(rootAuthority()||communityManagerHome()||platformOwnerHome());});
  splitSettingsNav.hidden=pointsTierNav.hidden=mallPayeeNav.hidden=!rootAuthority();
  merchantReviewNav.hidden=!merchantReviewAllowed();
  for(const index of [openIndex,promotionIndex])buttons[index].hidden=true;
  buttons[customerIndex].hidden=!(customerHome()||communityManagerHome()||authorityHome());
  userListNav.hidden=!(platformOwnerHome()||rootAuthority());
  if(financeDirectoryHome()){
   buttons.forEach((button,index)=>{button.hidden=index!==reportIndex&&index!==receiverIndex;});
   for(const button of [orderSettlementNav,refundNav,adNav,adNewNav,bankReconciliationNav,splitSettingsNav,pointsTierNav,merchantReviewNav,userListNav,...mallLinks])button.hidden=true;
   snapshotNav.hidden=false;
  }
  refreshNavigationGroups();
 }
 function syncHomeTitle(){if(activeIndex!==null)return;heading.textContent='总览';heading.hidden=!!pageTitle;homeHeroTitle.textContent='';homeHeroTitle.hidden=true;if(pageTitle){pageTitle.textContent='总览';pageTitle.hidden=true;}if(platformBrandText)platformBrandText.textContent=platformBrandOriginal;if(platformBrandSubtitle)platformBrandSubtitle.textContent=platformHome()?'平台管理者后台':communityHome()?'社区管理者后台':platformBrandSubtitleOriginal;}
 function openPlatformHomeView(operation){select(panels.indexOf(platformPanel));operationType.value=operationNames[operation]?operation:'ALL';const field=document.getElementById('platformView');field.value=operation;field.onchange();syncOrderPageTitle();syncOperationsTitle();orderQuery.open=operation!=='platform_customers';if(operation==='platform_customers'){buttons[panels.indexOf(platformPanel)]?.removeAttribute?.('aria-current');if(typeof markWorkspaceNavigation==='function')markWorkspaceNavigation('platform-customers');}document.getElementById('readPlatformView').click();}
 function renderHome(){
  const revision=++homeRevision;homeMetricNodes=new Map();homeTrendNodes=[];cards.replaceChildren();cards.className='admin-home-groups';homeHeroActions.replaceChildren();homeEyebrow.hidden=true;
  intro.textContent='';
  const click=id=>()=>document.getElementById(id).click();
  const panel=index=>()=>select(index);
  const finance=[()=>openMerchantWorkbench('split-records','分账明细'),'查看当前商家分账记录。'];
  function group(title,items){const block=document.createElement('div'),label=document.createElement('h3'),grid=document.createElement('div');block.className='admin-home-group';label.textContent=title;const count=document.createElement('span');count.className='admin-group-count';count.textContent=items.length+' 项';label.append(count);grid.className='admin-cards';block.append(label,grid);cards.append(block);for(const [name,description,action]of items){const card=document.createElement(typeof action==='string'?'a':'button');card.className='admin-card';if(typeof action==='string')card.href=action;else card.type='button';const strong=document.createElement('strong'),desc=document.createElement('span');strong.textContent=name;desc.textContent=description;card.append(strong,desc);if(communityHome()&&title==='社区运营快捷入口'){const actionLabel=document.createElement('span');actionLabel.className='admin-card-action';actionLabel.textContent=({社区商家:'查看社区关联商家',社区订单:'查看社区订单',分账明细:'查看分账明细',退款观察:'查看退款记录'})[name];card.append(actionLabel);}card.addEventListener('click',event=>{if(revision!==homeRevision){event.preventDefault();return;}if(typeof action==='function')action();});grid.append(card);}}
  function metrics(title,items){const block=document.createElement('div'),heading=document.createElement('h3'),grid=document.createElement('div'),refresh=document.createElement('button'),icons={orders:'▤',stores:'⌂',gross:'¥',unverified:'!',returns:'↩',net:'¥',pending_merchants:'✓',daily_transaction_amount:'¥',daily_transaction_count:'↗',daily_split:'⇄',daily_split_count:'≡',daily_refund:'↩',daily_refund_count:'↩',ad_overview:'◉'};block.className='admin-home-group admin-metric-group'+(title==='今日经营数据'?' admin-daily-metrics':'');heading.textContent=title;refresh.type='button';refresh.className='admin-metric-refresh';refresh.textContent='刷新数据';refresh.onclick=()=>{window.communityLoadHomeMetrics?.();window.communityLoadAdminHomeMetrics?.();};heading.append(refresh);grid.className='admin-metrics';for(const [key,label,action]of items){const card=document.createElement(typeof action==='string'?'a':typeof action==='function'?'button':'article'),name=document.createElement('span'),value=document.createElement('strong'),note=document.createElement('small'),icon=document.createElement('i');card.className='admin-metric-card metric-'+key;if(typeof action==='string')card.href=action;else if(typeof action==='function')card.type='button';name.textContent=label;value.textContent='—';note.textContent=action?'点击进入处理':'等待刷新';icon.className='admin-metric-icon';icon.textContent=icons[key]||'·';icon.setAttribute('aria-hidden','true');card.append(name,value,note,icon);card.addEventListener('click',event=>{if(revision!==homeRevision){event.preventDefault();return;}if(typeof action==='function')action();});grid.append(card);homeMetricNodes.set(key,{value,note});}block.append(heading,grid);cards.append(block);}
  function trends(){const block=document.createElement('div'),heading=document.createElement('h3'),grid=document.createElement('div');block.className='admin-home-group admin-analysis-group';heading.textContent='近 7 日趋势分析';grid.className='admin-trend-grid';const add=(title,definitions,unit)=>{const chart=document.createElement('article'),head=document.createElement('header'),name=document.createElement('strong'),legend=document.createElement('div'),plot=document.createElement('div'),empty=document.createElement('p');chart.className='admin-trend-card';name.textContent=title;legend.className='admin-trend-legend';for(const [,label,color]of definitions){const item=document.createElement('span'),dot=document.createElement('i');dot.style.background=color;item.append(dot,label);legend.append(item);}head.append(name,legend);plot.className='admin-trend-plot';empty.className='admin-trend-empty';empty.textContent='近 7 日暂无记录';chart.append(head,plot,empty);grid.append(chart);homeTrendNodes.push({plot,empty,definitions,unit});};add('交易与分账',[[ 'transaction_amount_minor','交易额','#1683e8'],['completed_split_minor','分账额','#2fb344'],['confirmed_refund_minor','退款额','#f59f00']],'money');add('广告表现',[[ 'ad_impression_count','浏览量','#7950f2'],['ad_click_count','点击量','#20c997']],'count');block.append(heading,grid);cards.append(block);}
  if(financeDirectoryHome()){
   group('社区分账管理',[
    ['分账明细','按社区和时间范围查询。',()=>snapshotNav.click()],
    ['接收方资料与微信登记','查看社区接收关系。',panel(receiverIndex)]
   ]);
   homeHero.style.display='none';
   syncRoleNavigation();
   syncHomeTitle();
   return;
  }
  if(platformHome())metrics('经营概览',[['orders','订单数量'],['stores','已准入商家'],['gross','已核实交易额'],['unverified','待核实支付状态']]);
  else if(communityManagerHome())metrics('经营概览',[['orders','归属订单'],['gross','已核实分账'],['returns','退款与回退'],['net','当前页净额']]);
  if(authorityHome()&&homeContext.admin.kind==='ROOT')metrics('今日经营数据',[['pending_merchants','待审核商家数',merchantReviewAllowed()?openMerchantReview:null],['daily_transaction_amount','今日交易金额'],['daily_transaction_count','今日交易笔数'],['daily_split','今日分账金额'],['daily_split_count','今日分账笔数'],['daily_refund','今日退款金额'],['daily_refund_count','今日退款笔数'],['ad_overview','今日广告数据',()=>openMerchantWorkbench('advertising','广告管理')]]);
  if(authorityHome()&&homeContext.admin.kind==='ROOT')trends();
  if(communityManagerHome()){
   group('社区运营快捷入口',[
   ['社区商家','查询当前社区参与分账的商家。',()=>{select(memberIndex);document.getElementById('queryMerchantMembers').click();}],
   ['社区订单','查看当前社区订单。',()=>{select(reportIndex);document.getElementById('communityOrders').click();}],
   ['分账明细','查看当前社区分账及退款记录。',()=>{snapshotNav.click();document.getElementById('communityEarnings').click();}],
    ['退款记录','逐订单查看退款记录。',()=>{refundNav.click();window.communityReadRefunds();}]
   ]);
   group('经营配置',[
    ['分账配置','查看和维护分账规则。',()=>openMerchantWorkbench('split-settings','分账配置')],
    ['积分抵扣档次','维护商家入驻时可自愿选择的档次。',()=>openMerchantWorkbench('points-tier-settings','积分抵扣档次')],
    ['广告列表','管理付款确认页和支付成功页的广告。',()=>openMerchantWorkbench('advertising','广告列表')]
   ]);
  }else if(customerHome()){
   group('当前账户功能',[
    ['个人资料','查看与编辑当前管理员资料和登录密码。',panel(customerIndex)],
    ['打开社区','管理社区加入和退出。',panel(openIndex)]
   ]);
  }else if(platformReviewerHome()){
   group('审核工作',[
    ['商家入驻审核','查看并处理商家入驻申请。',openMerchantReview]
   ]);
  }else if(platformOwnerHome()){
   const orders=document.createElement('button'),admission=document.createElement('button');orders.type='button';orders.textContent='进入订单管理';orders.addEventListener('click',()=>{if(revision===homeRevision)openPlatformHomeView('platform_orders');});homeHeroActions.append(orders);if(platformReviewerHome()){admission.type='button';admission.textContent='入驻审核';admission.addEventListener('click',()=>{if(revision===homeRevision)openMerchantReview();});homeHeroActions.append(admission);}
   group('订单与交易',[
    ['订单管理','查询订单和支付状态。',()=>openPlatformHomeView('platform_orders')],
    ['支付管理','查看订单支付记录。',()=>openPlatformHomeView('platform_orders')],
    ['退款管理',finance[1],()=>openMerchantWorkbench('orderDetails','退款管理')],['分账明细',finance[1],finance[0]],...(homeContext.financeWorkspaces.length?[['对账管理','查看已授权的微信交易和分账账单。',openBankReconciliation]]:[])
   ]);
   group('入驻与商家',[
    ...(platformReviewerHome()?[['商家入驻审核','查看并处理商家入驻申请。',openMerchantReview]]:[]),
    ['平台商家管理','管理已准入商家的经营状态。',panel(merchantIndex)]
   ]);
   group('用户与社区',[
   ['用户管理','查询当前项目客户。',()=>openPlatformHomeView('platform_customers')],
    ['平台运营查询','查看经营总览、客户和操作记录。',()=>openPlatformHomeView('platform_overview')],
    ['广告审核与投放','审核自有广告并管理付款前、付款完成广告位。',()=>openMerchantWorkbench('advertising','广告管理')]
   ]);
   group('账号与日志',[
    ['角色设置','查看角色设置与操作记录。',()=>openPlatformHomeView('platform_audit')],
    ['通知与日志','查看当前项目操作记录。',()=>openPlatformHomeView('platform_audit')]
   ]);
  }
  homeHero.style.display=homeHeroActions.childElementCount?'':'none';
  syncRoleNavigation();
  syncHomeTitle();
  if((platformHome()||communityManagerHome())&&typeof window.communityLoadHomeMetrics==='function')queueMicrotask(()=>{if(revision===homeRevision)window.communityLoadHomeMetrics();});
  if(authorityHome()&&homeContext.admin.kind==='ROOT'&&typeof window.communityLoadAdminHomeMetrics==='function')queueMicrotask(()=>{if(revision===homeRevision)window.communityLoadAdminHomeMetrics();});
 }
 function renderHomeTrends(series){if(!Array.isArray(series)||series.length!==7)return;for(const chart of homeTrendNodes){const values=series.flatMap(day=>chart.definitions.map(([key])=>Number.isSafeInteger(day?.[key])&&day[key]>=0?day[key]:0)),maximum=Math.max(1,...values);chart.plot.replaceChildren();series.forEach(day=>{const column=document.createElement('div'),bars=document.createElement('div'),label=document.createElement('span');column.className='admin-trend-column';bars.className='admin-trend-bars';chart.definitions.forEach(([key,name,color])=>{const raw=Number.isSafeInteger(day?.[key])&&day[key]>=0?day[key]:0,bar=document.createElement('i');bar.style.background=color;bar.style.height=(raw?Math.max(6,Math.round(raw/maximum*100)):2)+'%';bar.title=name+'：'+(chart.unit==='money'?'¥'+(raw/100).toFixed(2):raw);bars.append(bar);});const date=new Date((day.day_start+8*3600)*1000);label.textContent=(date.getUTCMonth()+1)+'/'+date.getUTCDate();column.append(bars,label);chart.plot.append(column);});chart.empty.hidden=values.some(value=>value>0);}}
 window.communityHomeMetrics=record=>{if(!record||typeof record!=='object')return;const money=(value,currency)=>Number.isSafeInteger(value)?'¥'+(value/100).toFixed(2)+(currency?' '+currency:''):'—';const set=(key,value,note='最新数据')=>{const node=homeMetricNodes.get(key);if(!node)return;node.value.textContent=String(value);node.note.textContent=note;};if(record.kind==='platform'){const counts=record.order_counts||{};set('orders',Object.values(counts).reduce((sum,value)=>sum+(Number.isSafeInteger(value)?value:0),0));set('stores',Number.isSafeInteger(record.admitted_store_count)?record.admitted_store_count:'—');set('gross',money(record.signed_gross_payment_minor,record.currency),record.finance_status==='UNCONFIRMED'?'财务核销未确认':'最新数据');set('unverified',Number.isSafeInteger(record.unverified_paid_state_count)?record.unverified_paid_state_count:'—');}else if(record.kind==='community'){set('orders',Number.isSafeInteger(record.order_count)?record.order_count:'—',record.orders_scope||'当前页');set('gross',money(record.page_gross_minor,record.currency),record.finance_status==='UNCONFIRMED'?'财务核销未确认':'当前页');set('returns',money(record.page_returns_minor,record.currency),'当前页');set('net',money(record.page_net_minor,record.currency),record.totals_scope==='CURRENT_PAGE_ONLY'?'仅当前页':'暂无汇总');}else if(record.kind==='daily'){const note=record.finance_status==='UNCONFIRMED'?'今日记录 · 财务未确认':'今日记录',impressions=Number.isSafeInteger(record.ad_impression_count)?record.ad_impression_count:null,clicks=Number.isSafeInteger(record.ad_click_count)?record.ad_click_count:null,rate=impressions===null||clicks===null?'—':impressions?((clicks/impressions)*100).toFixed(2)+'%':'0.00%',activeAds=Number.isSafeInteger(record.active_ad_count)?record.active_ad_count:null;set('pending_merchants',Number.isSafeInteger(record.pending_merchant_count)?record.pending_merchant_count:'—','点击进入审核');set('daily_transaction_amount',money(record.transaction_amount_minor,record.currency),'已验签支付');set('daily_transaction_count',Number.isSafeInteger(record.transaction_count)?record.transaction_count:'—','已验签支付');set('daily_split',money(record.completed_split_minor,record.currency),note);set('daily_split_count',Number.isSafeInteger(record.completed_split_count)?record.completed_split_count:'—','今日已完成');set('daily_refund',money(record.confirmed_refund_minor,record.currency),note);set('daily_refund_count',Number.isSafeInteger(record.confirmed_refund_count)?record.confirmed_refund_count:'—','今日已确认');set('ad_overview',impressions===null?'—':impressions+' 次浏览',(clicks===null?'—':clicks+' 次点击')+' · 点击率 '+rate+' · '+(activeAds===null?'投放数未读取':'投放中 '+activeAds+' 条'));renderHomeTrends(record.daily_series);}};
 window.communityHomeContext=value=>{const previous=homeContext;const role=value&&typeof value.workspace==='string'&&value.workspace&&['CUSTOMER','COMMUNITY_ADMIN','MERCHANT_ADMIN','PLATFORM_REVIEWER','PLATFORM_OWNER'].includes(value.role)?value.role:null;const admin=value?.admin&&['ROOT','DELEGATE'].includes(value.admin.kind)&&Array.isArray(value.admin.capabilities)?{kind:value.admin.kind,capabilities:value.admin.capabilities.filter(x=>typeof x==='string')}:null;homeContext=value&&typeof value.csrf==='string'&&value.csrf&&(role||admin)?{role,workspace:role?value.workspace:null,admin,platformDirectoryWorkspace:value.platformDirectoryWorkspace==='platform_community_directory'?value.platformDirectoryWorkspace:null,splitReportWorkspace:value.splitReportWorkspace==='platform_community_finance'?value.splitReportWorkspace:null,reviewer:value.reviewer===true,csrf:value.csrf,
 financeWorkspaces:Array.isArray(value.financeWorkspaces)?value.financeWorkspaces.filter(
  item=>['STORE','MERCHANT'].includes(item?.scope)&&typeof item.workspace==='string'&&/^[A-Za-z0-9_-]{1,64}$/.test(item.workspace)):[],
 merchantWorkspaces:Array.isArray(value.merchantWorkspaces)?value.merchantWorkspaces.filter(id=>typeof id==='string'&&/^[A-Za-z0-9_-]{1,64}$/.test(id)):[]}:null;const identityChanged=!!homeContext&&(!previous||previous.role!==homeContext.role||previous.workspace!==homeContext.workspace||previous.admin?.kind!==homeContext.admin?.kind);renderHome();if(!homeContext){select(null,false);return;}
 if(identityChanged&&financeDirectoryHome()){
  const context=homeContext;
  queueMicrotask(()=>{if(homeContext===context)snapshotNav.click();});
  return;
 }
 const recoverWorkspace=(rootAuthority()&&/^#merchant-workbench=(?:advertising(?:-new)?|split-settings|points-tier-settings|mall-payee-settings)$/.test(location.hash))||
 (merchantReviewAllowed()&&/^#merchant-review(?:\?|$)/.test(location.hash))||/^#merchant-workbench=(?:mall-orders|merchant-points|catalog-management|price-stock|reconciliation|orders-section|split-records|orderDetails)$/.test(location.hash);
 if(identityChanged&&(previous||!recoverWorkspace)){setWorkspaceRoute('');select(null,false);return;}const target=navigationHashTargets.get(globalThis.location?.hash);if(Number.isInteger(target)&&buttons[target]&&!buttons[target].hidden)select(target);else applyWorkspaceRoute();};
 renderHome();
 // ROLE_HOME_END

 // ORIGINAL_UI_RESTORATION_BEGIN: presentation only; original handlers remain authoritative.
 const retainedQuery=(panel,node,label)=>{const d=document.createElement('details'),summary=document.createElement('summary');d.className='restored-query';d.open=true;summary.textContent=label;d.append(summary,node);panel.append(d);return d;};
 buttons[reviewIndex].addEventListener('click',()=>{
  if(!platformHome()||!directoryCapability('list'))return;
  document.getElementById('directoryStatus').value='ALL';
  document.getElementById('listDirectory').click();
 });
 const openQueryDisclosure=retainedQuery(openPanel,openQuery,'社区查询');
 const promotionQueryDisclosure=retainedQuery(promotionPanel,promotionQuery,'推广查询');
 const memberQueryDisclosure=retainedQuery(memberPanel,memberQuery,'社区商家查询');memberQueryDisclosure.hidden=true;
 const customerQuery=retainedQuery(customerPanel,document.getElementById('readProfile'),'个人资料查询');
 const receiverWorkspaceOriginal=document.getElementById('receiverWorkspace').closest('label');
 const receiverEditReturn=document.createElement('button');receiverEditReturn.type='button';receiverEditReturn.textContent='返回接收关系列表';receiverEditReturn.className='restored-primary-return';receiverEditReturn.onclick=()=>{receiverActions.open=false;receiverBack.click();};receiverActions.append(receiverEditReturn);
 operationQuery.classList.add('operation-query-action');platformPanel.append(orderQuery);customerPanel.insertBefore(customerForm,customerBack);receiverPanel.insertBefore(receiverActions,receiverQueryControls);
 // Move original actions outside the data cards, never clone listeners or permission state.
 const profileSecondary=document.createElement('details'),profileSecondaryTitle=document.createElement('summary');profileSecondary.className='restored-secondary';profileSecondaryTitle.textContent='编辑与刷新';profileSecondary.append(profileSecondaryTitle,edit,reread);profilePanel.append(toList,profileSecondary);
 openPanel.insertBefore(backOpen,openActions);openPanel.insertBefore(refreshOpen,openActions);promotionPanel.insertBefore(promotionBack,promotionActions);memberPanel.insertBefore(memberBack,memberQueryDisclosure);memberPanel.insertBefore(memberRefresh,memberQueryDisclosure);
 for(const button of [toList,backOpen,promotionBack,memberBack])button.classList.add('restored-primary-return');
 refreshNavigationGroups();
 const originalOptionLabels={decision:{APPROVED:'通过',CORRECTION:'要求补充资料',REJECTED:'驳回',PAUSED:'暂停'},directoryStatus:{ALL:'全部',DRAFT:'草稿',PENDING:'待审核',CORRECTION:'待补充资料',REJECTED:'已驳回',APPROVED:'已通过',PAUSED:'已暂停'},platformMerchantState:{ACTIVE:'正常',PAUSED:'暂停新交易',DISABLED:'停用新交易'},promotionState:{ACTIVE:'启用',PAUSED:'暂停'},platformOrderStatus:{ALL:'全部',PENDING:'待处理',SUCCESS:'本地成功状态',FAILED:'失败',CANCELLED:'已取消',REFUNDED:'本地退款状态'}};
 for(const [id,labels]of Object.entries(originalOptionLabels)){for(const option of document.getElementById(id)?.options||[]){if(Object.prototype.hasOwnProperty.call(labels,option.value))option.label=labels[option.value];}}
 for(const button of [reviewRead,merchantRead])button.classList.add('restored-secondary-action');
 const safeText=(node,text)=>{if(node&&node.textContent!==text)node.textContent=text;};
 const safeHidden=(node,value)=>{if(node&&node.hidden!==value)node.hidden=value;};
 let contextualReturn=null;
 function syncRestoredPresentation(){
  contextualReturn=null;main.classList.toggle('restored-specific-status',[profileIndex,openIndex,promotionIndex,memberIndex,reviewIndex,merchantIndex,receiverIndex,panels.indexOf(platformPanel)].includes(activeIndex));if(activeIndex===null)return;
  let title=pageTitle?.textContent;
  const profileEditing=!profileForm.hidden,profileDetailed=!detail.hidden;
  if(activeIndex===profileIndex){title='社区资料'+(profileEditing?' · 编辑':profileDetailed?' · 详情':'');if(profileDetailed)contextualReturn=toList;}
  else if(activeIndex===openIndex){title='打开社区'+(openActions.open?' · 关系操作':!openDetails.hidden?' · 详情':'');if(openActions.open)contextualReturn={click:()=>{openActions.open=false;backOpen.click();}};else if(!openDetails.hidden)contextualReturn=backOpen;}
  else if(activeIndex===promotionIndex){const before=promotionActions.open?promotionQueryDisclosure:promotionActions;const siblings=Array.from(promotionPanel.children);if(siblings.indexOf(promotionBack)!==siblings.indexOf(before)-1)promotionPanel.insertBefore(promotionBack,before);title='社区推广'+(promotionActions.open?' · 编辑':!promotionDetail.hidden?' · 详情':'');if(promotionActions.open)contextualReturn={click:()=>{promotionActions.open=false;promotionBack.click();}};else if(!promotionDetail.hidden)contextualReturn=promotionBack;}
  else if(activeIndex===memberIndex){title='社区商家'+(!memberDetail.hidden?' · 详情':'');if(!memberDetail.hidden)contextualReturn=memberBack;}
  else if(activeIndex===customerIndex&&customerMode!=='list')contextualReturn=customerBack;
  else if(activeIndex===reviewIndex&&reviewMode!=='list')contextualReturn=reviewBack;
  else if(activeIndex===merchantIndex&&merchantMode!=='list')contextualReturn=merchantBack;
  else if(activeIndex===receiverIndex){const editing=receiverActions.open;const destination=editing?receiverActions:receiverQuery;if(receiverWorkspaceOriginal.parentNode!==destination)destination.insertBefore(receiverWorkspaceOriginal,editing?document.getElementById('receiverId').closest('label'):document.getElementById('listReceiverRelations'));title=receiverPanel.querySelector('h2').textContent+(editing?' · 编辑':!receiverDetail.hidden?' · 详情':'');if(editing)contextualReturn={click:()=>{receiverActions.open=false;receiverBack.click();}};else if(!receiverDetail.hidden)contextualReturn=receiverBack;}
  else if(activeIndex===panels.indexOf(platformPanel)){if(document.getElementById('platformView').value==='platform_orders'){if(!orderDetail.hidden)contextualReturn=orderBack;}else if(operationMode!=='list')contextualReturn=operationBack;}
  else if(activeIndex===reportIndex){const route=typeof reportRoute==='string'?reportRoute:'split';title=route==='revenue'?'分账金额列表':route==='orders'?'订单与结算':route==='refund'?'退款管理':'分账明细';if(snapshotMode==='detail'){title+=' · 详情';contextualReturn=snapshotDetail.querySelector('.snapshot-detail-action');}}
  safeText(pageTitle,title);safeHidden(back,!contextualReturn);safeText(back,contextualReturn?'‹ 返回原列表':'');
  safeHidden(toList,!profileDetailed);safeHidden(profileSecondary,!profileDetailed||profileEditing);
  safeHidden(backOpen,openDetails.hidden);safeHidden(refreshOpen,openDetails.hidden);
  safeHidden(promotionBack,promotionDetail.hidden&&!promotionActions.open);safeHidden(memberBack,memberDetail.hidden);safeHidden(memberRefresh,memberDetail.hidden);
  openPanel.classList.toggle('restored-editing',openActions.open);promotionPanel.classList.toggle('restored-editing',promotionActions.open);receiverPanel.classList.toggle('restored-editing',receiverActions.open);
  profilePanel.classList.toggle('restored-profile-editing',profileEditing);platformPanel.classList.toggle('restored-operation-editing',operationMode==='edit'&&document.getElementById('platformView').value!=='platform_orders');
  for(const panel of [profilePanel,openPanel,promotionPanel,memberPanel,customerPanel])panel.classList.add('restored-canvas');
 }
 // This observes only rendered state, not identity/authorization. It never sends requests.
 const presentationObserver=new MutationObserver(syncRestoredPresentation);presentationObserver.observe(main,{subtree:true,childList:true,characterData:true,attributes:true,attributeFilter:['hidden','open']});
 back.addEventListener('click',()=>{syncRestoredPresentation();if(contextualReturn)contextualReturn.click();else select(null);});select(null,false);syncRestoredPresentation();
 // ORIGINAL_UI_RESTORATION_END

})();
