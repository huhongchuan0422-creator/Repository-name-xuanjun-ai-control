'use strict';
(()=>{
 const address=new URL(location.href);
 if(address.searchParams.has('password')){
  address.searchParams.delete('password');address.searchParams.delete('email');
  history.replaceState(history.state,'',address.pathname+address.search+address.hash);
 }
 const root=document.getElementById('community-session'), form=root.querySelector('form');
 form.method='post';
 form.addEventListener('submit',event=>event.preventDefault());
 const message=root.querySelector('[role=status]'), select=root.querySelector('select');
 // Display only the existing successful session/check user_id, never a stored
 // token or an administrator-list record. This is presentation, not a grant.
 const sessionAccount=document.createElement('p');sessionAccount.className='session-current-account';sessionAccount.hidden=true;sessionAccount.style.overflowWrap='anywhere';root.append(sessionAccount);
 function renderSessionAccount(userId){const confirmed=typeof userId==='string'&&userId.length>0;sessionAccount.textContent=confirmed?'当前登录账户编号：'+userId:'';sessionAccount.hidden=!confirmed;}
 const key='community-original-csrf';let csrf=sessionStorage.getItem(key)||'',sessionConfirmed=false,generation=0,active=null,workspaces=[],merchantWorkspaces=[],financeWorkspaces=[],platformShowcase=null;
 const reviewerPage=location.pathname.endsWith('/community-preview/merchant/review'),kind=location.pathname.endsWith('/community-preview/community/portal')?'COMMUNITY':'MERCHANT';
 let recoveryMode='login';
 const recoveryForm=document.createElement('form'),forgotButton=document.createElement('button');
 recoveryForm.hidden=true;
 function showRecovery(mode){
  recoveryMode=mode;form.hidden=mode!=='login';recoveryForm.hidden=mode==='login';
  recoveryForm.replaceChildren();
  if(mode==='login')return;
  const makeField=(name,label,type,autocomplete,maxLength)=>{
   const wrapper=document.createElement('label'),input=document.createElement('input');
   wrapper.textContent=label;input.name=name;input.type=type;input.autocomplete=autocomplete;
   input.maxLength=maxLength;input.required=true;
   if(type==='password')input.minLength=12;
   wrapper.append(input);recoveryForm.append(wrapper);return input;
  };
  const first=mode==='recover'?makeField('email','原账号邮箱','email','email',254):makeField('code','邮件验证码','text','one-time-code',128);
  if(mode==='reset'){
   makeField('new_password','新密码','password','new-password',128);
   makeField('confirm_password','确认新密码','password','new-password',128);
  }
  const submit=document.createElement('button'),back=document.createElement('button');
  submit.type='submit';submit.textContent=mode==='recover'?'发送找回邮件':'重置密码';
  back.type='button';back.textContent='返回登录';back.onclick=()=>showRecovery('login');
  recoveryForm.append(submit,back);first.focus();
 }
 if(kind==='COMMUNITY'){
  forgotButton.type='button';forgotButton.textContent='忘记密码';
  forgotButton.onclick=()=>showRecovery('recover');
  form.append(forgotButton);form.after(recoveryForm);
 }
 // Same-origin tabs share the HttpOnly cookie. Hold the browser lock until the
 // entire mutation response settles, so late Set-Cookie cannot overtake a
 // subsequent login/logout. No bearer, CSRF or identity travels on this channel.
 let coordinated=false,channel=null,tabId='';
 try{
  if(typeof navigator.locks?.request==='function'&&typeof BroadcastChannel==='function'){
   const tabWindow=window.top||window;
   tabId=tabWindow.__communityOriginalSessionTabId||(tabWindow.__communityOriginalSessionTabId=crypto.randomUUID());
   channel=new BroadcastChannel('community-original-session');coordinated=true;
  }
 }catch(_){/* Unavailable coordination must clear saved state before any IO. */}
 // Explicit selections only; these names were separately authorized by session/check.
 const financeSelectors={};
 if(kind==='MERCHANT')for(const [name,title]of [['provider','门店财务'],['merchant_bill','商家账单']]){
  const label=document.createElement('label'),selector=document.createElement('select');label.className='finance-session-selector';label.textContent=title;selector.setAttribute('aria-label',title);label.append(selector);root.append(label);financeSelectors[name]={label,selector};
  selector.addEventListener('change',()=>{if(active===null)configure(selectedContext());});
 }
 function resetFinanceSelectors(){
  const selected=workspaces.find(w=>w.workspace===select.value);
  for(const [name,{label,selector}]of Object.entries(financeSelectors)){
   selector.replaceChildren();const blank=document.createElement('option');blank.value='';blank.textContent='未选择（不启用）';selector.append(blank);
   const options=selected?.finance_options?.[name];
   if(Array.isArray(options))for(const item of options){if(!item||typeof item.workspace!=='string'||! /^[A-Za-z0-9_-]{1,64}$/.test(item.workspace))continue;const option=document.createElement('option');option.value=item.workspace;option.textContent=item.workspace;selector.append(option);}
   selector.value='';label.hidden=selector.children.length===1;
  }
 }
 // This panel extends the original session UI; it is not another login system.
 const adminTarget=document.getElementById('community-admin-permissions-content');const adminPanel=adminTarget&&typeof adminTarget.replaceChildren==='function'?adminTarget:document.createElement('section');adminPanel.hidden=true;if(!adminPanel.parentNode)root.append(adminPanel);
 let adminIdentity=null,adminCatalog=null,adminRecords=[],adminNextCursor=null,adminDaily=null,adminSettingsOpen=false,adminSettingsState='idle';
 const syncShell=value=>{
  const body=document.body,role=value?.role||(adminIdentity?.kind==='ROOT'?'COMMUNITY_ADMIN':null),logged=sessionConfirmed;
  const admitted=logged&&(typeof value?.workspace==='string'&&value.workspace||(reviewerPage&&value?.reviewer===true));
  if(root.dataset)root.dataset.authenticated=logged?'true':'false';
  body?.classList?.toggle('admin-logged-in',logged);body?.classList?.toggle('admin-logged-out',!logged);
  body?.classList?.toggle('admin-no-workspace',logged&&!admitted);
  body?.classList?.toggle('admin-role-platform',logged&&['PLATFORM_OWNER','PLATFORM_REVIEWER'].includes(role));
  body?.classList?.toggle('admin-role-community',logged&&!['PLATFORM_OWNER','PLATFORM_REVIEWER'].includes(role));
  const label=['PLATFORM_OWNER','PLATFORM_REVIEWER'].includes(role)?'平台管理者后台':logged?'社区管理者后台':'待确认角色';
  for(const node of document.querySelectorAll?.('.admin-role-badge,.admin-brand-role')||[])node.textContent=label;
 };
 function adminReset(){adminIdentity=null;adminCatalog=null;adminRecords=[];adminNextCursor=null;adminDaily=null;adminSettingsOpen=false;adminSettingsState='idle';adminPanel.replaceChildren();adminPanel.hidden=true;}
 async function adminCall(operation,params,t){
  if(!current(t)||!csrf)throw Error('身份已变化');
  const response=await fetch('/community-preview/community/admin',{method:'POST',credentials:'same-origin',redirect:'error',cache:'no-store',headers:{'Content-Type':'application/json','X-CSRF-Token':csrf},body:JSON.stringify({operation,params})});
  const data=await response.json();if(!current(t))throw Error('身份已变化');
  if(!response.ok)throw Error('管理操作未确认，请查询当前状态；不会自动重放。');
  return data.result;
 }
 async function adminAction(work){
  if(active!==null||!coordinated||!adminIdentity||adminIdentity.kind!=='ROOT')return;
  const t=generation;active=t;controls();
  try{await navigator.locks.request('community-original-session',async()=>{if(current(t))await work(t);});}
  catch(_){if(current(t))message.textContent='管理员操作未确认，请刷新账户列表核实；未自动重试。';}
  finally{if(active===t)active=null;controls();}
 }
 async function adminRefresh(t){const page=await adminCall('list',{after_uid:''},t);adminRecords=page.records;adminNextCursor=page.has_more?page.next_cursor:null;adminDaily=page.daily_overview;publishAdminHomeMetrics();}
 const permissionDefinitions=[
  ['orders','订单查看与对账',value=>/(order|checkout|receipt|reconciliation|bill_)/.test(value)],
  ['refunds','退款与售后',value=>/refund/.test(value)],
  ['splits','微信分账设置与记录',value=>/(split|receiver|community_earnings)/.test(value)],
  ['advertising','广告管理与审核',value=>/(\.ad_|\.ads$|\.ads_page$|ad_report|ad_review|ad_state)/.test(value)],
  ['merchants','商家、门店与商品',value=>/(merchant|store|profile|item|price|staff|qr|storefront)/.test(value)],
  ['communities','社区运营与推广',value=>/(community_|promotion|referral|join|leave|members|notices|notice_read)/.test(value)],
  ['reviews','审核与用户查询',value=>/(review|platform_|onboarding)/.test(value)],
  ['projects','项目与履约资料',value=>/(project|fulfillment|saas-api|checklist|download)/.test(value)],
  ['other','其他基础业务',()=>true]
 ];
 function publishAdminHomeMetrics(){
  if(!adminDaily||typeof window.communityHomeMetrics!=='function')return;
  window.communityHomeMetrics({kind:'daily',...adminDaily});
 }
 window.communityLoadAdminHomeMetrics=()=>adminAction(async t=>{
  if(!adminSettingsOpen){
   const page=await adminCall('list',{after_uid:''},t);
   adminDaily=page.daily_overview;
   publishAdminHomeMetrics();
   return;
  }
  adminSettingsState='loading';
  adminRender();
  try{
   const catalog=await adminCall('catalog',{},t);
   await adminRefresh(t);
   if(!current(t))return;
   adminCatalog=catalog;
   adminSettingsState='ready';
   adminRender();
  }catch(error){
   adminSettingsState='error';
   adminRender();
   throw error;
  }
 });
 function permissionPicker(items,selected=[]){
  const box=document.createElement('fieldset'),legend=document.createElement('legend');legend.textContent='业务权限';box.append(legend);box.className='admin-permission-groups';
  const groups=new Map(permissionDefinitions.map(([id,label])=>[id,{id,label,values:[]}]));
  for(const value of items){const definition=permissionDefinitions.find(([, ,match])=>match(value));groups.get(definition[0]).values.push(value);}
  const inputs=[];
  for(const group of groups.values()){
   if(!group.values.length)continue;
   const row=document.createElement('label'),input=document.createElement('input'),copy=document.createElement('span'),count=document.createElement('small');row.className='admin-permission-option permission-'+group.id;input.type='checkbox';input.dataset.permissionGroup=group.id;copy.textContent=group.label;count.textContent='包含 '+group.values.length+' 项相关操作';copy.append(count);row.append(input,copy);box.append(row);
   const included=group.values.filter(value=>selected.includes(value));input.checked=included.length===group.values.length;input.indeterminate=included.length>0&&!input.checked;let touched=false;input.addEventListener('change',()=>{touched=true;input.indeterminate=false;});inputs.push({input,group,preserved:included,touched:()=>touched});
  }
  return {box,inputs,values:()=>inputs.flatMap(({input,group,preserved,touched})=>input.indeterminate&&!touched()?preserved:input.checked?group.values:[])};
 }
 function scopePicker(items,selected=[]){
  const box=document.createElement('fieldset'),legend=document.createElement('legend');legend.textContent='管理范围';box.append(legend);box.className='admin-scope-groups';const inputs=[];
  items.forEach((value,index)=>{const row=document.createElement('label'),input=document.createElement('input'),copy=document.createElement('span');row.className='admin-scope-option';input.type='checkbox';input.value=value;input.checked=selected.includes(value);copy.textContent='已授权业务范围 '+(index+1);row.append(input,copy);box.append(row);inputs.push(input);});
  if(!items.length){const empty=document.createElement('p');empty.textContent='当前尚未配置可分配的业务范围。';box.append(empty);}
  return {box,values:()=>inputs.filter(input=>input.checked).map(input=>input.value)};
 }
 function adminRender(){
  adminPanel.replaceChildren();adminPanel.hidden=!adminIdentity;
  if(!adminIdentity)return;
  const title=document.createElement('h3');title.textContent=adminIdentity.kind==='ROOT'?'本社区超级管理员':'本社区受限管理员';adminPanel.append(title);
  const scope=document.createElement('p');scope.textContent='只作用于当前社区项目，不包含服务器或其他项目权限。';adminPanel.append(scope);
  if(adminIdentity.kind!=='ROOT')return;
  const refresh=document.createElement('button'),settingsStatus=document.createElement('p');refresh.type='button';refresh.textContent='设置管理员';refresh.setAttribute('aria-expanded',adminSettingsOpen?'true':'false');settingsStatus.className='admin-settings-status';settingsStatus.setAttribute('role','status');adminPanel.append(refresh,settingsStatus);
  refresh.onclick=()=>{adminSettingsOpen=true;if(adminCatalog&&adminSettingsState==='ready'){adminRender();return;}if(active!==null){adminSettingsState=adminSettingsState==='loading'?'loading':'busy';adminRender();return;}window.communityLoadAdminHomeMetrics();};
  if(!adminSettingsOpen){settingsStatus.textContent='点击“设置管理员”后，可添加管理员并设置具体业务权限。';return;}
  if(!adminCatalog){settingsStatus.textContent=adminSettingsState==='error'?'管理员设置读取失败，请点击“设置管理员”重试。':adminSettingsState==='busy'?'当前操作完成后，请再次点击“设置管理员”。':'正在读取管理员与权限设置…';return;}
  settingsStatus.textContent='可按业务功能设置权限；不会授予服务器或其他项目权限。';
  const f=document.createElement('form'),email=document.createElement('input'),password=document.createElement('input');f.className='admin-settings-form';
  email.type='email';email.required=true;email.placeholder='新管理员登录邮箱';email.autocomplete='off';email.setAttribute('aria-label','新管理员登录邮箱');
  password.type='text';password.required=true;password.minLength=12;password.maxLength=128;password.autocomplete='new-password';password.spellcheck=false;password.setAttribute('autocapitalize','none');password.placeholder='初始密码（可见，请核对后保存）';password.setAttribute('aria-label','新管理员初始密码');
  f.append(email,password);
  const businessCapabilities=adminCatalog.capabilities.filter(x=>!x.startsWith('/community/admin#')),capabilities=permissionPicker(businessCapabilities),scopes=scopePicker(adminCatalog.workspace_scopes);
  const templateLabel=document.createElement('label'),templateTitle=document.createElement('span'),template=document.createElement('select');templateLabel.className='admin-role-template';templateTitle.textContent='常用角色模板';for(const [value,label]of [['','请选择'],['viewer','只读查看'],['operator','社区运营'],['finance','财务分账'],['platform','平台管理']]){const option=document.createElement('option');option.value=value;option.textContent=label;template.append(option);}templateLabel.append(templateTitle,template);template.onchange=()=>{const enabled={viewer:['orders','communities'],operator:['orders','advertising','merchants','communities'],finance:['orders','refunds','splits'],platform:permissionDefinitions.map(x=>x[0])}[template.value]||[];for(const {input}of capabilities.inputs){input.indeterminate=false;input.checked=enabled.includes(input.dataset.permissionGroup);input.dispatchEvent(new Event('change'));}};
  f.append(templateLabel,capabilities.box,scopes.box);const create=document.createElement('button');create.type='submit';create.textContent='保存设置';f.append(create);adminPanel.append(f);
  f.onsubmit=event=>{event.preventDefault();if(active!==null||!f.reportValidity())return;const params={email:email.value,password:password.value,capabilities:capabilities.values(),workspace_scopes:scopes.values(),request_id:'admin_'+crypto.randomUUID().replaceAll('-','')};password.value='';void adminAction(async t=>{try{await adminCall('create',params,t);}finally{params.password='';}await adminRefresh(t);adminRender();});};
  for(const record of adminRecords){const row=document.createElement('div'),text=document.createElement('p');row.className='admin-manager-card';text.textContent=record.login_label?record.login_label+' · '+(record.active?'已启用':'已撤销'):(record.uid||'管理员账户')+' · '+record.kind;row.append(text);if(record.kind==='DELEGATE'&&record.active){const cp=permissionPicker(businessCapabilities,record.capabilities),sp=scopePicker(adminCatalog.workspace_scopes,record.workspace_scopes);row.append(cp.box,sp.box);const save=document.createElement('button');save.type='button';save.textContent='保存权限';save.onclick=()=>adminAction(async t=>{await adminCall('grant',{uid:record.uid,capabilities:cp.values(),workspace_scopes:sp.values(),expected_revision:record.revision,request_id:'admin_'+crypto.randomUUID().replaceAll('-','')},t);await adminRefresh(t);adminRender();});const revoke=document.createElement('button');revoke.type='button';revoke.textContent='撤销此管理员';revoke.onclick=()=>{if(!confirm('确认撤销该社区管理员权限？'))return;void adminAction(async t=>{await adminCall('revoke',{uid:record.uid,expected_revision:record.revision,request_id:'admin_'+crypto.randomUUID().replaceAll('-','')},t);await adminRefresh(t);adminRender();});};row.append(save,revoke);}adminPanel.append(row);}
  if(adminNextCursor){const more=document.createElement('button');more.type='button';more.textContent='加载下一页管理员';more.onclick=()=>adminAction(async t=>{const page=await adminCall('list',{after_uid:adminNextCursor},t);adminRecords.push(...page.records);adminNextCursor=page.has_more?page.next_cursor:null;publishAdminHomeMetrics();adminRender();});adminPanel.append(more);}
 }

 const current=t=>t===generation;
 const controls=()=>{
  for(const button of root.querySelectorAll('button'))button.disabled=active!==null||!coordinated;
  select.disabled=active!==null||!csrf||!workspaces.length;
  for(const {selector}of Object.values(financeSelectors))selector.disabled=active!==null||!csrf||!workspaces.length;
 };
 const configure=value=>{
  syncShell(value);
  if(value&&recoveryMode!=='login')showRecovery('login');
  if(window.communityHomeContext)window.communityHomeContext(value?{...value,...(adminIdentity?{admin:{kind:adminIdentity.kind,capabilities:adminIdentity.capabilities}}:{})}:null);
  if(window.configureCommunityWorkbench)window.configureCommunityWorkbench(value);
  if(window.configureCommunityPortal)window.configureCommunityPortal(value);
  if(window.configureCommunityOnboarding)window.configureCommunityOnboarding(value);
  if(showcaseEditor)showcaseEditor.configure(platformShowcase);
  controls();
 };
 const clear=text=>{sessionConfirmed=false;renderSessionAccount(null);adminReset();reviewerAccess=false;csrf='';platformShowcase=null;sessionStorage.removeItem(key);workspaces=[];merchantWorkspaces=[];financeWorkspaces=[];select.replaceChildren();resetFinanceSelectors();configure(null);message.textContent=text;};
 if(channel)channel.onmessage=event=>{
  if(event.data?.type!=='changed'||event.data.tabId===tabId)return;
  generation++;clear('其他窗口已变更原会话，请重新登录。');
 };
 async function call(action,body,t,value=csrf){
  if(!current(t))throw Error('身份已变化');
  const response=await fetch('/community-preview/community/session/'+action,{method:'POST',credentials:'same-origin',redirect:'error',cache:'no-store',headers:{'Content-Type':'application/json',...(value?{'X-CSRF-Token':value}:{})},body:JSON.stringify(body)});
  if(!current(t))throw Error('身份已变化');
  if(!response.ok){
   const denied=response.status===401||response.status===403;
   const error=Error(denied?'登录已失效或没有权限，请重新登录。':'请求未确认，请检查状态后再操作。');
   error.sessionDenied=denied;
   throw error;
  }
  const result=await response.json();if(!current(t))throw Error('身份已变化');
  return result.result;
 }
 window.communityChangePassword=async(currentPassword,newPassword)=>{
  if(active!==null||!csrf)throw Error('请先登录');const t=generation;active=t;controls();
  try{await navigator.locks.request('community-original-session',async()=>{await call('password',{current_password:currentPassword,new_password:newPassword},t);channel.postMessage({type:'changed',tabId});});clear('密码已修改，请使用新密码重新登录。');return true;}
  finally{if(active===t)active=null;controls();}
 };
 // Role is navigation metadata from this session check, never a grant.
 const communityRoles=new Set(['CUSTOMER','COMMUNITY_ADMIN','MERCHANT_ADMIN','PLATFORM_REVIEWER','PLATFORM_OWNER']);
 function selectedContext(){
  if(!csrf)return null;
  const selected=workspaces.find(w=>w.workspace===select.value);
  const financial={};
  if(selected&&kind==='MERCHANT')for(const [name,key]of [['provider','providerWorkspace'],['merchant_bill','merchantBillWorkspace']]){
   const value=financeSelectors[name].selector.value,options=selected.finance_options?.[name];
   if(value&&Array.isArray(options)&&options.some(item=>item&&item.workspace===value))financial[key]=value;
  }
  return {csrf,...(selected?{workspace:selected.workspace}:{}),...(adminIdentity?{admin:{kind:adminIdentity.kind}}:{}),...(kind==='COMMUNITY'?{role:selected&&communityRoles.has(selected.role)?selected.role:null,platformDirectoryWorkspace:selected?.role==='PLATFORM_OWNER'&&workspaces.some(w=>w.workspace==='platform_community_directory'&&w.role==='PLATFORM_OWNER')?'platform_community_directory':null,splitReportWorkspace:workspaces.some(w=>w.workspace==='platform_community_finance'&&w.role==='PLATFORM_OWNER')?'platform_community_finance':null,reviewer:reviewerAccess,merchantWorkspaces:[...new Set(merchantWorkspaces)],financeWorkspaces}:reviewerPage&&reviewerAccess?{role:'PLATFORM_REVIEWER',reviewer:true}:{}),...financial};
 }
 function choose(){
  if(active!==null)return;
  resetFinanceSelectors();configure(selectedContext());
 }
 async function check(t){
  const result=await call('check',{},t,csrf);if(!current(t))return;
  renderSessionAccount(result.user_id);
  adminIdentity=result.community_admin||null;platformShowcase=adminIdentity?.kind==='ROOT'&&result.platform_showcase?.display_only===true?result.platform_showcase:null;reviewerAccess=result.reviewer===true;adminRender();
  workspaces=result.workspaces.filter(w=>w.kind===kind);
  merchantWorkspaces=kind==='COMMUNITY'?result.workspaces.filter(w=>w.kind==='MERCHANT'&&
    typeof w.workspace==='string'&&/^[A-Za-z0-9_-]{1,64}$/.test(w.workspace)).map(w=>w.workspace):[];
  financeWorkspaces=[];
  if(kind==='COMMUNITY'){
   const keys=new Set();
   for(const workspace of result.workspaces){
    if(workspace.kind!=='MERCHANT')continue;
    for(const [name,scope] of [['provider','STORE'],['merchant_bill','MERCHANT']]){
     const options=workspace.finance_options?.[name];
     if(!Array.isArray(options))continue;
     for(const option of options){
      const id=option?.workspace,key=scope+':'+id;
      if(typeof id!=='string'||!/^[A-Za-z0-9_-]{1,64}$/.test(id)||keys.has(key))continue;
      keys.add(key);
      financeWorkspaces.push({scope,workspace:id});
     }
    }
   }
  }
  select.replaceChildren();
  const platformPrimary=workspaces.find(w=>w.role==='PLATFORM_OWNER'&&!['platform_community_directory','platform_community_finance'].includes(w.workspace));
  const visibleWorkspaces=platformPrimary?workspaces.filter(w=>!['platform_community_directory','platform_community_finance'].includes(w.workspace)):workspaces;
  if(!visibleWorkspaces.length){const option=document.createElement('option');option.value='';option.textContent='暂无管理权限';select.append(option);}
  else for(const w of visibleWorkspaces){const option=document.createElement('option');option.value=w.workspace;option.textContent=w.workspace==='platform_community_finance'?'社区分账管理':w.workspace==='platform_community_directory'?'平台社区目录':({PLATFORM_OWNER:'平台管理',PLATFORM_REVIEWER:'商家审核',COMMUNITY_ADMIN:'社区管理',MERCHANT_ADMIN:'商家管理',CUSTOMER:'个人中心'})[w.role]||'管理后台';select.append(option);}
  if(platformPrimary&&kind==='COMMUNITY')select.value=platformPrimary.workspace;
  resetFinanceSelectors();
  const review=location.pathname.endsWith('/community-preview/merchant/review');
  sessionConfirmed=true;
  message.textContent=review?(result.reviewer?'已进入商家审核。':'当前账号暂无商家审核权限。'):(workspaces.length?'已登录。':'已登录；当前账户没有此角色的工作区。');
  configure(selectedContext());
 }
 async function mutation(action,body){
  // This guard also rejects synthetic submit/click events on disabled buttons.
  if(active!==null||!coordinated)return;
  const t=++generation,previous=csrf;active=t;clear(action==='login'?'正在登录…':'正在退出…');
  try{
   await navigator.locks.request('community-original-session',async()=>{
    if(!current(t))return;
    let issued=false;
    try{
     issued=true;const result=await call(action,body,t,action==='logout'?previous:'');
     if(!current(t))return;
     if(action==='logout'){clear('已退出登录。');return;}
     if(typeof result.csrf!=='string'||!result.csrf)throw Error('原会话未确认');
     csrf=result.csrf;sessionStorage.setItem(key,csrf);form.reset();await check(t);
    }finally{if(issued)channel.postMessage({type:'changed',tabId});}
   });
  }catch(_){if(current(t))clear(action==='login'?'登录未确认，请核对原账户；未自动重试。':'退出结果未确认；请勿继续业务操作。');}
  finally{
   if(active===t)active=null;
   if(current(t))form.querySelector('[name=password]').value='';
   if(current(t)&&adminIdentity?.kind==='ROOT'&&!adminCatalog)queueMicrotask(()=>window.communityLoadAdminHomeMetrics());
   controls();
  }
 }
 let reviewerAccess=false;
 // BEGIN_PLATFORM_SHOWCASE_EDITOR
 function createPlatformShowcaseEditor(container,request){
  if(!container||typeof container.append!=='function')return null;
  const node=(tag,text)=>{const n=document.createElement(tag);if(text)n.textContent=text;return n;};
  const panel=node('details'),heading=node('summary','平台展示商品（仅展示）'),note=node('p','仅展示 · 不绑定门店 · 不接支付；与门店商品分开保存。'),state=node('p','尚未读取平台展示'),toolbar=node('div'),readButton=node('button','读取已上架展示'),importLabel=node('label','导入四图定稿 JSON '),file=node('input'),editor=node('form'),pictures=node('div'),save=node('button','保存并上架（仅展示）');
  panel.id='platform-showcase-editor';panel.hidden=true;panel.className='management-summary platform-showcase-disclosure';editor.style.display='grid';editor.style.gridTemplateColumns='repeat(auto-fit,minmax(220px,1fr))';editor.style.gap='14px';state.setAttribute('role','status');state.setAttribute('aria-live','polite');readButton.type='button';file.type='file';file.accept='.json,application/json';file.setAttribute('aria-label','导入平台展示定稿');importLabel.append(file);toolbar.append(readButton,importLabel);panel.append(heading,note,state,toolbar,editor);container.append(panel);
  let reference=null,epoch=0,busy=false,draft=null;
  const inputs={};
  for(const [key,label,type]of [['id','商品编号','text'],['name','商品名称','text'],['description','每份规格与说明','text'],['price','单价（元/份）','text'],['quantity','数量（份）','number']]){const l=node('label',label+' '),input=node(key==='description'?'textarea':'input');if(key==='description')input.rows=3;else input.type=type;input.required=true;input.setAttribute('aria-label',label);if(key==='quantity'){input.min='0';input.step='1';}l.append(input);editor.append(l);inputs[key]=input;}
  const publishLabel=node('label',' 本次保存：上架为纯展示'),published=node('input');published.type='checkbox';published.disabled=true;publishLabel.prepend(published);editor.append(publishLabel,pictures,save);save.type='submit';pictures.style.gridColumn='1 / -1';pictures.style.display='grid';pictures.style.gridTemplateColumns='repeat(4,minmax(0,1fr))';pictures.style.gap='12px';
  const fields=['id','name','description','image_data','unit_minor','quantity','published','gallery'];
  const normalized=value=>{
   const p=value?.params||value;
   if(!p||typeof p!=='object'||!Array.isArray(p.gallery)||p.gallery.length!==4||p.gallery.some(x=>typeof x!=='string'||x.length>165000||!new RegExp('^data:image/jpeg;base64,[A-Za-z0-9+/]+=*$').test(x))||p.gallery.reduce((n,x)=>n+x.length,0)>600000||p.image_data!==p.gallery[0]||!Number.isInteger(p.quantity)||p.quantity<0||p.quantity>100000000||!Number.isInteger(p.unit_minor)||p.unit_minor<1||p.unit_minor>100000000||typeof p.published!=='boolean'||typeof p.id!=='string'||!/^[A-Za-z0-9_-]{1,64}$/.test(p.id)||typeof p.name!=='string'||!p.name||p.name.length>120||typeof p.description!=='string'||!p.description||p.description.length>2000)throw Error('请选择含四张定稿图、单价、数量与规格的原展示定稿。');
   return Object.fromEntries(fields.map(k=>[k,k==='gallery'?[...p[k]]:p[k]]));
  };
  function controls(){readButton.disabled=!reference||busy;file.disabled=!reference||busy;save.disabled=!reference||busy||!draft;}
  function show(value){
   if(busy)throw Error('保存正在进行，请勿更换定稿');
   draft=normalized(value);draft.published=true;for(const k of ['id','name','description','quantity'])inputs[k].value=String(draft[k]);inputs.price.value=(draft.unit_minor/100).toFixed(2);published.checked=draft.published;
   pictures.replaceChildren();draft.gallery.forEach((src,index)=>{const figure=node('figure'),img=node('img'),caption=node('figcaption','定稿图 '+(index+1));figure.style.margin='0';img.src=src;img.alt='平台展示定稿图 '+(index+1);img.style.width='100%';img.style.aspectRatio='4 / 3';img.style.objectFit='cover';figure.append(img,caption);pictures.append(figure);});controls();return {id:draft.id,quantity:draft.quantity,unit_minor:draft.unit_minor,published:draft.published,gallery_count:4};
  }
  function configure(value){const next=value&&value.display_only===true&&typeof value.workspace==='string'&&/^[A-Za-z0-9_-]{1,64}$/.test(value.workspace)?{workspace:value.workspace}:null;
   if(next?.workspace!==reference?.workspace){epoch++;panel.open=false;draft=null;pictures.replaceChildren();editor.reset();state.textContent='尚未读取平台展示';}reference=next;panel.hidden=!reference;controls();}
  async function read(){if(!reference)throw Error('当前会话没有平台展示入口');const t=epoch,workspace=reference.workspace;const value=await request(workspace,'community.merchant_settings',{});if(t!==epoch)throw Error('会话已变化，请重新读取');const r=value.record;state.textContent=r?('已保存版本 '+r.version+' · '+(r.published?'已上架':'未上架')+' · '+r.quantity+' 份 · 单价 '+(r.unit_minor/100).toFixed(2)+' 元'):'平台展示尚无商品（不是门店商品列表）';return value;}
  async function publishDraft(value){if(busy)throw Error('保存正在进行，请勿重复提交');if(!reference)throw Error('当前会话没有平台展示入口');if(value!==undefined)show(value);if(!draft)throw Error('请先导入四图定稿');
   const price=String(inputs.price.value).trim();if(!/^[0-9]+(?:[.][0-9]{1,2})?$/.test(price))throw Error('请输入精确到分的单价');
   const p=normalized({...draft,id:inputs.id.value,name:inputs.name.value,description:inputs.description.value,unit_minor:Math.round(Number(price)*100),quantity:Number(inputs.quantity.value),published:true});
   const t=epoch,workspace=reference.workspace;busy=true;controls();
   try{const current=await read();if(t!==epoch)throw Error('会话已变化，请重新读取');const old=current.record;if(old&&old.id!==p.id)throw Error('原平台商品编号不同，请先核对已有记录');
    const version=old?old.version:0;if(!Number.isInteger(version)||version<0)throw Error('已有版本未确认，未写入');
    const unchanged=old&&fields.every(k=>JSON.stringify(old[k])===JSON.stringify(p[k]));
    if(!unchanged)await request(workspace,'community.item',{...p,expected_version:version});
    if(t!==epoch)throw Error('会话已变化，请读取确认保存结果');const result=await read();state.textContent+=' · 已从原接口回读';return result;
   }catch(error){state.textContent='保存未确认；请读取已有展示核对，不会自动重试。';throw error;}finally{busy=false;controls();}
  }
  readButton.onclick=()=>{void read().then(value=>{if(value.record?.gallery)show(value.record);}).catch(()=>{state.textContent='读取未确认，请稍后重试。';});};
  file.onchange=async()=>{try{const chosen=file.files?.[0];if(!chosen)return;show(JSON.parse(await chosen.text()));state.textContent='四图定稿已载入，尚未写入；请核对规格、单价与数量。';}catch(_){state.textContent='定稿未载入，请核对原JSON与四张定稿图。';}};
  editor.onsubmit=event=>{event.preventDefault();void publishDraft().catch(()=>{});};
  controls();return {configure,read,loadDraft:show,publishDraft};
 }
 // END_PLATFORM_SHOWCASE_EDITOR
 const showcaseRequest=async(workspace,operation,params)=>{
  if(!csrf||adminIdentity?.kind!=='ROOT'||platformShowcase?.workspace!==workspace||!['community.merchant_settings','community.item'].includes(operation))throw Error('平台展示会话已变化');
  const t=generation;const response=await fetch('/community-preview/community/operations',{method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',headers:{'Content-Type':'application/json','X-CSRF-Token':csrf},body:JSON.stringify({workspace,operation,params})});
  const data=await response.json();if(!current(t))throw Error('会话已变化，请读取核对');if(!response.ok)throw Error('平台展示操作未确认，请先读取核对');return data.result;
 };
 let showcaseEditor=kind==='MERCHANT'?createPlatformShowcaseEditor(document.getElementById('catalog-management'),showcaseRequest):null;
 if(kind==='COMMUNITY')window.communityMountPortalShowcase=container=>{
  if(!showcaseEditor&&container?.closest('.portal-mall-catalog'))showcaseEditor=createPlatformShowcaseEditor(container,showcaseRequest);
  if(showcaseEditor)showcaseEditor.configure(platformShowcase);
 };
 if(showcaseEditor)window.communityPlatformShowcase=Object.freeze({read:()=>showcaseEditor.read(),loadDraft:value=>showcaseEditor.loadDraft(value),publishDraft:value=>showcaseEditor.publishDraft(value)});


 form.addEventListener('submit',event=>{
  event.preventDefault();if(active!==null||!coordinated)return;
  const data=new FormData(form);void mutation('login',{email:data.get('email'),password:data.get('password')});
 });
 recoveryForm.addEventListener('submit',async event=>{
  event.preventDefault();
  if(active!==null||!coordinated||recoveryMode==='login'||sessionConfirmed)return;
  const mode=recoveryMode,data=new FormData(recoveryForm);
  if(mode==='reset'&&data.get('new_password')!==data.get('confirm_password')){
   message.textContent='两次输入的新密码不一致。';return;
  }
  const t=++generation;active=t;controls();
  try{
   if(mode==='recover'){
    await call('recover',{email:data.get('email')},t,'');
    if(current(t)){showRecovery('reset');message.textContent='如果该邮箱可以找回密码，请查收邮件并输入验证码。';}
   }else{
    await navigator.locks.request('community-original-session',async()=>{
     const result=await call('reset',{code:data.get('code'),new_password:data.get('new_password')},t,'');
     if(result.reset!==true)throw Error('未确认');
     channel.postMessage({type:'changed',tabId});
    });
    if(current(t)){showRecovery('login');clear('密码已重置，请使用新密码登录。');}
   }
  }catch(_){if(current(t))message.textContent=mode==='recover'?'暂时无法发送找回邮件，请稍后重试。':'重置未完成，请核对验证码和有效期。';}
  finally{if(active===t)active=null;controls();}
 });
 root.querySelector('[data-logout]').addEventListener('click',()=>{void mutation('logout',{});});
 select.addEventListener('change',choose);
 configure(null);
 if(!coordinated){clear('当前浏览器不支持安全会话协调，请使用新版浏览器登录。');return;}
 if(!csrf)for(const link of document.querySelectorAll('nav[aria-label="角色入口"] a'))link.addEventListener('pointerdown',()=>{void fetch('/community-preview/community/admin',{method:'POST',credentials:'same-origin',redirect:'error',cache:'no-store',keepalive:true,headers:{'Content-Type':'application/json'},body:JSON.stringify({operation:'catalog',params:{}})}).catch(()=>{});},{once:true});
 if(csrf){
  const restore=document.createElement('button');
  restore.type='button';
  restore.textContent='重试恢复登录';
  restore.hidden=true;
  message.after(restore);
  async function restoreSession(){
   const t=++generation;
   restore.hidden=true;
   message.textContent='正在恢复原会话…';
   try{
    await check(t);
    if(current(t))restore.remove();
   }catch(error){
    if(!current(t))return;
    if(error.sessionDenied){
     restore.remove();
     clear('原会话已失效，请重新登录。');
    }else{
     message.textContent='暂时无法确认原会话，请重试。';
     restore.hidden=false;
    }
   }
  }
  restore.onclick=()=>{if(active===null&&csrf)void restoreSession();};
  void restoreSession();
 }
})();
