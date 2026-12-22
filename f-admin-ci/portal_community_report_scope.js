'use strict';
(()=>{
 const registrationKey=workspace=>'community-register-unconfirmed:'+workspace;
 const beginRegistration=()=>{
  if(!auth)throw Error('需要客户中心登录');
  try{
   const key=registrationKey(auth.workspace);
   if(localStorage.getItem(key))throw Error('REGISTRATION_UNCONFIRMED');
   localStorage.setItem(key,'UNKNOWN');
   if(localStorage.getItem(key)!=='UNKNOWN')throw Error('STORAGE_UNAVAILABLE');
   return key;
  }catch(error){throw Error(error.message==='REGISTRATION_UNCONFIRMED'?'登记结果未确认，请先查询我的社区并对账；禁止再次登记':'无法保存登记防重记录，未发送登记请求');}
 };
 const openView=(type,record)=>{if(typeof window.communityOpenView==='function')window.communityOpenView({type,record});};
 const memberView=(type,record)=>{if(typeof window.communityMerchantMembersView==='function')window.communityMerchantMembersView({type,record});};
 const promotionView=(type,record)=>{if(typeof window.communityPromotionView==='function')window.communityPromotionView({type,record});};
 const reportView=(type,record)=>{if(typeof window.communityReportView==='function')window.communityReportView({type,record});};
 const isReport=operation=>['community_orders','community_earnings','community_refunds'].includes(operation);
 const merchantView=(type,record)=>{if(typeof window.communityPlatformMerchantView==='function')window.communityPlatformMerchantView({type,record});};
 let reviewSelection=null;
 const reviewView=(type,record)=>{if(typeof window.communityPlatformReviewView==='function')window.communityPlatformReviewView({type,record});};
 const customerView=(type,record)=>{if(typeof window.communityCustomerView==='function')window.communityCustomerView({type,record});};
 function clearCustomer(type='reset'){profileVersion=null;for(const id of ['nickname','customerContact','referralInput'])$(id).value='';$('customerResult').textContent='';customerView(type);}
 const profileView=(type,record)=>{if(typeof window.communityProfileView==='function')window.communityProfileView({type,record});};
 const $=id=>document.getElementById(id);let auth=null,epoch=0,current=null,page=null,busy=false,profileVersion=null,platformPage=null,merchantPage=null,directoryGeneration=0,promotionRevision=0,memberRevision=0;
 window.configureCommunityPortal=context=>{if(window.communityReceiverDirectoryReset)window.communityReceiverDirectoryReset();clearCustomer();merchantPageBoundary='';merchantView('reset');reviewSelection=null;reviewView('reset');if(typeof window.communityPlatformOrdersView==='function')window.communityPlatformOrdersView({type:'reset'});if(typeof window.communityReceiverReset==='function')window.communityReceiverReset('identity-reset');memberView('identity-reset');$('memberCommunityReference').value='';promotionView('identity-reset');reportView('identity-reset');openView('reset');profileView('reset');epoch++;directoryGeneration++;$('directoryStatus').value='ALL';auth=null;current=null;page=null;busy=false;profileVersion=null;for(const id of ['name','description','contact','contactName','contactPhone','reference','opinion','nickname','customerContact','referralInput','receiverWorkspace','receiverId','receiverVersion','platformMerchantWorkspace','platformMerchantVersion','platformMerchantReason','promotionScene','promotionTitle','promotionExpiry','promotionCode','promotionVersion'])$(id).value='';platformPage=null;merchantPage=null;$('merchantRecords').replaceChildren();$('merchantResult').textContent='';$('moreMerchants').hidden=true;$('moreMerchants').disabled=false;$('platformMerchants').disabled=false;$('platformMerchantState').value='ACTIVE';$('morePlatformView').hidden=true;$('platformViewResult').textContent='';$('records').replaceChildren();$('result').textContent='';$('customerResult').textContent='';$('more').hidden=true;if(context&&typeof context.csrf==='string'&&context.csrf&&typeof context.workspace==='string'&&context.workspace)auth={csrf:context.csrf,workspace:context.workspace,role:context.role,adminKind:context.admin?.kind,platformDirectoryWorkspace:context.platformDirectoryWorkspace==='platform_community_directory'?context.platformDirectoryWorkspace:null,splitReportWorkspace:context.splitReportWorkspace==='platform_community_finance'?context.splitReportWorkspace:null};$('message').textContent=auth?'已连接原客户中心身份。':'';};
 async function call(op,params,t,workspaceOverride=null){if(!auth)throw Error('需要客户中心登录');const identity=auth;const response=await fetch('/community-preview/community/directory',{method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',headers:{'Content-Type':'application/json','X-CSRF-Token':identity.csrf},body:JSON.stringify({workspace:workspaceOverride||(['community_receiver_list','community_receiver_read','community_receiver_bind'].includes(op)?identity.splitReportWorkspace:null)||identity.workspace,operation:op,params})});const body=await response.json();if(t!==epoch)throw Error('身份已变化');if(!response.ok){const error=Error(body.error||'操作未确认，请先查询状态');error.serverRejected=true;throw error;}return body.result;}
 window.communityReportCommunities=async()=>{
  const identity=auth, t=epoch;
  if(!identity)throw Error('请先登录。');
  const platform=!!identity.splitReportWorkspace||['PLATFORM_OWNER','PLATFORM_REVIEWER'].includes(identity.role);
  if(!platform&&identity.role!=='COMMUNITY_ADMIN')throw Error('当前账号无法查询社区分账。');
  const communities=new Map(), visited=new Set();
  let after='';
  do{
   const params=platform?{after_id:after,status:'ALL'}:{after_id:after};
   const result=await call(platform?'list':'mine',params,t,identity.platformDirectoryWorkspace||identity.splitReportWorkspace);
   if(auth!==identity)throw Error('工作区已变化。');
   if(!Array.isArray(result.records)||typeof result.has_more!=='boolean')throw Error('社区目录返回无效。');
   for(const item of result.records){
    if(!['APPROVED','PAUSED'].includes(item.state))continue;
    if(!/^co_[0-9a-f]{32}$/.test(item.id)||typeof item.name!=='string'||!item.name.trim())throw Error('社区目录返回无效。');
    communities.set(item.id,{id:item.id,name:item.name,state:item.state});
   }
   if(!result.has_more)break;
   after=result.next_cursor;
   if(!/^[0-9a-f]{64}$/.test(after)||visited.has(after))throw Error('社区目录分页无效。');
   visited.add(after);
  }while(true);
  return [...communities.values()].sort((a,b)=>a.name.localeCompare(b.name,'zh-CN')||a.id.localeCompare(b.id));
 };
 // Original authenticated request bridge for the receiver directory panel.
 window.communityReceiverDirectoryContext=()=>({role:auth&&auth.role,community_id:$('receiverCommunityReference').value.trim(),provider_workspace:$('receiverWorkspace').value.trim()});
 window.communityReceiverDirectoryRequest=async(op,params)=>{if(busy)throw Error('原后台操作仍在进行');const t=epoch,g=directoryGeneration;busy=true;try{const result=await call(op,params,t);if(g!==directoryGeneration)throw Error('工作区已变化');return result;}finally{if(t===epoch)busy=false;}};
 async function action(fn,successMessage='操作完成'){if(busy)return;const t=epoch,generation=directoryGeneration;busy=true;try{await fn(t);if(t===epoch&&generation===directoryGeneration){$('message').textContent=successMessage;if($('message').dataset)$('message').dataset.outcome='confirmed';}}catch(e){if(t===epoch&&generation===directoryGeneration){if($('message').dataset)$('message').dataset.outcome='unconfirmed';$('message').textContent=({ACCESS_DENIED:'当前账号不能执行此操作。',COMMUNITY_PRIVATE:'这条社区资料暂不可查看。'}[e.message]||e.message);}}finally{if(t===epoch)busy=false;}}
 window.communityLoadHomeMetrics=()=>{
  if(!auth||busy)return;
  return action(async t=>{
   if(['PLATFORM_OWNER','PLATFORM_REVIEWER'].includes(auth.role)){
    const overview=await readFPlatform('platform_overview',{},t);if(t===epoch&&typeof window.communityHomeMetrics==='function')window.communityHomeMetrics({kind:'platform',...overview});return;
   }
   if(!['COMMUNITY_ADMIN','MERCHANT_ADMIN'].includes(auth.role))return;
   const mine=await call('mine',{},t);if(t!==epoch||!Array.isArray(mine.records)||mine.records.length!==1)return;
   const communityId=mine.records[0].id,orders=await call('community_orders',{community_id:communityId,after_id:''},t),earnings=await call('community_earnings',{community_id:communityId,after_id:''},t);if(t===epoch&&typeof window.communityHomeMetrics==='function')window.communityHomeMetrics({kind:'community',order_count:Array.isArray(orders.records)?orders.records.length:null,orders_scope:orders.has_more?'当前页，仍有更多':'当前授权社区',...earnings});
  },'首页数据已刷新');
 };
 function resultSummary(message){$('result').textContent=message||'';}
 const memberKindText=value=>({CUSTOMER:'消费者',MERCHANT:'商家'}[value]||'类型待确认');
 const merchantLifecycleText=value=>({ACTIVE:'正常',PAUSED:'暂停新交易',DISABLED:'停用新交易'}[value]||'状态待确认');
 const merchantStoreText=value=>({NOT_CREATED:'尚未创建',ACTIVE:'营业中',PAUSED:'已暂停',DISABLED:'已停用'}[value]||'状态待确认');
 function render(r){resultSummary(r.id?'社区资料已读取：'+(r.name||r.id)+'。':'社区资料已更新。');if(r.id){current=r;$('reference').value=r.id;$('name').value=r.name||'';$('description').value=r.description||'';$('contact').value=r.contact||'';$('contactName').value=r.contact_name||'';$('contactPhone').value=r.contact_phone||'';}}
 const id=()=>$('reference').value.trim();const version=()=>{if(!current||current.id!==id())throw Error('请先查询社区资料');return current.version;};
  async function list(t,operation,params,merchantOnly=false,periodTotals=null){memberRevision++;const memberVersion=memberRevision;if(merchantOnly)memberView('loading');else memberView('reset');const report=isReport(operation),promotion=operation==='promotions';if(!promotion){promotionRevision++;promotionView('reset');clearPromotionSelection();}if(promotion){promotionRevision++;clearPromotionSelection();promotionView('loading');$('records').replaceChildren();$('result').textContent='';page=null;$('more').hidden=true;}if(report){reportView('loading');$('records').replaceChildren();$('result').textContent='';page=null;$('more').hidden=true;}if(operation==='members'){$('records').replaceChildren();$('result').textContent='';page=null;$('more').hidden=true;if(!merchantOnly)openView('members');}if(operation==='mine')profileView('list');if(operation==='list'){reviewSelection=null;reviewView('loading');}const generation=directoryGeneration,revision=promotionRevision,selectedReference=$('reference').value;let r;try{r=await call(operation,params,t,isReport(operation)?auth?.splitReportWorkspace:(operation==='list'||operation==='members')?auth?.platformDirectoryWorkspace:null);}catch(error){if(t===epoch&&generation===directoryGeneration&&selectedReference===$('reference').value){if(operation==='list'){reviewSelection=null;current=null;for(const field of ['name','description','contact','contactName','contactPhone','opinion'])$(field).value='';$('records').replaceChildren();$('result').textContent='';page=null;$('more').hidden=true;reviewView('error');}if(report)reportView('error');if(promotion)promotionView('error');if(merchantOnly)memberView('error');}throw error;}if(t!==epoch||generation!==directoryGeneration||((operation==='members'||report||promotion)&&selectedReference!==$('reference').value))return;$('records').replaceChildren();for(const item of ((report&&typeof window.communityReportView==='function'||promotion&&typeof window.communityPromotionView==='function'||merchantOnly&&typeof window.communityMerchantMembersView==='function')?[]:merchantOnly?r.records.filter(item=>item.kind==='MERCHANT'&&item.community_id===params.community_id):r.records)){const line=document.createElement('article'),displayState=operation==='members'?memberKindText(item.kind):(item.state||item.order_state||item.provider_state||item.kind||'');line.textContent=(item.name||item.user_id||item.reference||item.id)+' '+displayState+(item.amount_minor!==undefined?' · '+item.amount_minor+'分':'')+(item.net_minor!==undefined?' · 分账净额 '+item.net_minor+'分':'');if(operation==='mine'){line.textContent='';line.className='community-record-card';const title=document.createElement('h3');title.textContent='记录列表 · 当前范围';line.append(title);const fields=document.createElement('dl');for(const [label,key] of [['社区名称','name'],['社区介绍','description'],['联系人姓名','contact_name'],['联系电话','contact_phone'],['历史联系方式','contact'],['状态','state']]){const term=document.createElement('dt'),value=document.createElement('dd');term.textContent=label;value.textContent=item[key]===undefined?'当前权限未返回该字段':key==='state'?({DRAFT:'草稿',PENDING:'待审核',CORRECTION:'待补充资料',REJECTED:'已驳回',APPROVED:'已通过',PAUSED:'已暂停'}[item[key]]||'状态待确认'):String(item[key]);fields.append(term);fields.append(value);}line.append(fields);}
 if(item.kind&&item.message){line.textContent=item.message;const read=document.createElement('button');read.textContent=item.read?'已读':'标记已读';read.disabled=item.read;read.onclick=()=>action(async n=>{await call('notice_read',{notice_id:item.id},n);if(n===epoch){read.textContent='已读';read.disabled=true;}});line.append(read);}else if(item.id&&item.id.startsWith('cp_')){line.textContent=item.title+' · '+item.id+' · '+item.status+' · 新成员 '+item.new_members+' · 版本 '+item.version;const b=document.createElement('button');b.textContent='选择推广记录';b.onclick=()=>{if(busy||t!==epoch||generation!==directoryGeneration||revision!==promotionRevision||selectedReference!==$('reference').value)return;$('promotionCode').value=item.id;$('promotionVersion').value=item.version;};line.append(b);}else if(item.id){const button=document.createElement('button');button.textContent=operation==='mine'?'查看详情':'打开';button.onclick=()=>{if(t!==epoch||generation!==directoryGeneration)return;if(operation==='list')reviewSelection=item.id;return action(n=>readCommunity(n,item.id));};if(operation==='mine'){button.className='community-record-open';$('records').append(line,button);continue;}line.append(button);}$('records').append(line);}if(['community_orders','community_earnings'].includes(operation)&&params.period){
   const totalKeys=['period_gross_minor','period_returns_minor','period_net_minor','period_pending_minor','period_undated_received_minor','period_undated_returned_minor','period_transaction_count','period_undated_transaction_count'];
   if(!params.after_id)periodTotals=Object.fromEntries(totalKeys.filter(key=>Number.isSafeInteger(r[key])).map(key=>[key,r[key]]));
   r={...r,...periodTotals};
  }
  resultSummary('已读取 '+r.records.length+' 条记录'+(r.has_more?'，仍有更多记录。':'。'));page=r.has_more?{operation,merchantOnly,periodTotals,params:{...params,after_id:r.next_cursor}}:null;$('more').hidden=!page;if(merchantOnly)memberView('listed',{community_id:params.community_id,result:{...r,records:r.records.filter(item=>item.kind==='MERCHANT'&&item.community_id===params.community_id)},select:()=>!busy&&t===epoch&&generation===directoryGeneration&&memberVersion===memberRevision&&selectedReference===$('reference').value});if(operation==='list')reviewView('listed',{result:r,select:item=>{if(busy||t!==epoch||generation!==directoryGeneration)return;reviewSelection=item.id;return action(n=>readCommunity(n,item.id));}});if(operation==='mine')profileView('listed',{count:r.records.length});if(operation==='members'&&!merchantOnly)openView('members-listed',{count:r.records.length,has_more:r.has_more});if(report)reportView('listed',{operation,community_id:params.community_id,result:r});if(promotion)promotionView('listed',{result:r,select:item=>{if(busy||revision!==promotionRevision||t!==epoch||generation!==directoryGeneration||selectedReference!==$('reference').value)return false;$('promotionCode').value=item.id;$('promotionVersion').value=item.version;$('promotionState').value=item.status;return true;}});}
 async function communityResult(t,operation,params){const reviewing=operation==='review'||operation==='status'&&reviewSelection===params.community_id;if(reviewing){reviewView('loading-detail');$('result').textContent='';}if(operation==='status')openView('loading');const generation=directoryGeneration,selectedReference=$('reference').value;const registration=operation==='register'?beginRegistration():null;try{const r=await call(operation,params,t,reviewing&&operation==='status'?auth?.platformDirectoryWorkspace:null);if(t===epoch&&generation===directoryGeneration&&selectedReference===$('reference').value){if(registration&&r&&r.id&&Number.isInteger(r.version))localStorage.removeItem(registration);render(r);if(reviewing&&r.id===params.community_id)reviewView('detail',{record:r,read:()=>{if(busy||t!==epoch||generation!==directoryGeneration||current?.id!==r.id)return;return action(n=>readCommunity(n,r.id));}});if(operation==='status')openView('status',r);if(['join','leave'].includes(operation))openView('relation',r);if(['status','update','register','submit'].includes(operation))profileView('detail',r);}}catch(error){if(t===epoch&&generation===directoryGeneration&&['status','join','leave'].includes(operation))openView('error');if(t===epoch&&generation===directoryGeneration&&['update','register','submit'].includes(operation)){resultSummary('');throw error;}if(t===epoch&&generation===directoryGeneration&&['status','update','register','submit','review'].includes(operation)){if(reviewing){reviewSelection=null;$('opinion').value='';reviewView('error');}current=null;page=null;$('records').replaceChildren();$('more').hidden=true;$('result').textContent='';for(const field of ['name','description','contact','contactName','contactPhone'])$(field).value='';profileView('error');}throw error;}}
 $('profile').onsubmit=e=>{e.preventDefault();return action(t=>{if(!current&&id())throw Error('请先刷新当前社区资料');const p={name:$('name').value,description:$('description').value,contact_name:$('contactName').value,contact_phone:$('contactPhone').value};return communityResult(t,current?'update':'register',current?{...p,community_id:id(),expected_version:version()}:p);});};
 $('submit').onclick=()=>action(async t=>{const result=await communityResult(t,'submit',{community_id:id(),expected_version:version()});if(t===epoch)resultSummary(current?.state||'PENDING');return result;});
 async function readCommunity(t,reference){return communityResult(t,'status',{community_id:reference});}
 $('read').onclick=()=>action(t=>readCommunity(t,id()));
 window.communitySectionChanged=()=>{if(window.communityReceiverDirectoryReset)window.communityReceiverDirectoryReset();clearCustomer();merchantListRevision++;merchantSelection++;for(const field of ['platformMerchantWorkspace','platformMerchantVersion','platformMerchantReason'])$(field).value='';merchantView('reset');reviewSelection=null;reviewView('reset');platformSelection++;clearPlatformView();if(typeof window.communityReceiverReset==='function')window.communityReceiverReset('reset');memberView('reset');memberRevision++;promotionView('reset');clearPromotionSelection();reportView('reset');directoryGeneration++;page=null;$('records').replaceChildren();$('result').textContent='';$('more').hidden=true;};
 $('reference').oninput=()=>{reviewSelection=null;reviewView('reset');if(typeof window.communityReceiverReset==='function')window.communityReceiverReset('reset');memberView('reset');memberRevision++;promotionView('reset');clearPromotionSelection();reportView('reset');directoryGeneration++;current=null;page=null;$('records').replaceChildren();$('result').textContent='';$('more').hidden=true;for(const field of ['name','description','contact','contactName','contactPhone'])$(field).value='';profileView('reset');openView('reset');};
 $('mine').onclick=()=>action(async t=>{try{return await list(t,'mine',{});}catch(error){if(t===epoch){$('records').replaceChildren();$('more').hidden=true;profileView('error');}throw error;}});$('pending').onclick=()=>queryDirectory('PENDING');
 function resetDirectory(){reviewSelection=null;reviewView('reset');if(typeof window.communityReceiverReset==='function')window.communityReceiverReset('reset');memberView('reset');memberRevision++;promotionView('reset');clearPromotionSelection();openView('reset');directoryGeneration++;current=null;page=null;$('records').replaceChildren();$('result').textContent='';$('more').hidden=true;for(const field of ['reference','name','description','contact','contactName','contactPhone','opinion'])$(field).value='';$('message').textContent='筛选已更改，请查询平台社区';}
 function queryDirectory(status){if(busy)return;if(!['ALL','DRAFT','PENDING','CORRECTION','REJECTED','APPROVED','PAUSED'].includes(status))return;$('directoryStatus').value=status;resetDirectory();return action(t=>list(t,'list',{after_id:'',status}));}
 $('directoryStatus').onchange=resetDirectory;
 $('listDirectory').onclick=()=>queryDirectory($('directoryStatus').value);
 window.communityPlatformDirectoryWrite=async(operation,params)=>{
  if(!auth?.platformDirectoryWorkspace||auth.role!=='PLATFORM_OWNER')throw Error('请切换到有权限的平台社区目录。');
  if(!['platform_save','platform_pause'].includes(operation)||busy)throw Error('请等待当前操作完成。');
  const t=epoch;
  busy=true;
  try{
   const record=await call(operation,params,t,auth.platformDirectoryWorkspace);
   if(!/^co_[0-9a-f]{32}$/.test(record?.id)||record.version!==params.expected_version+1||
      (params.community_id&&record.id!==params.community_id)||
      record.state!==(operation==='platform_save'?'APPROVED':'PAUSED'))throw Error('保存结果未确认，请刷新社区列表核对。');
   return record;
  }finally{if(t===epoch)busy=false;}
 };
 for(const op of ['join','leave'])$(op).onclick=()=>action(t=>communityResult(t,op,{community_id:id(),kind:$('kind').value}));
 $('memberCommunityReference').oninput=()=>{$('reference').value=$('memberCommunityReference').value;$('reference').oninput();};
 $('queryMerchantMembers').onclick=()=>action(t=>list(t,'members',{community_id:id(),after_id:''},true));
 window.communityQueryCurrentMerchantMembers=()=>action(async t=>{const mine=await call('mine',{},t);if(t!==epoch)return;if(!Array.isArray(mine.records)||mine.records.length!==1)throw Error('当前账号未找到唯一社区管理范围。');const communityId=mine.records[0].id;$('memberCommunityReference').value=communityId;$('reference').value=communityId;return list(t,'members',{community_id:communityId,after_id:''},true);},'商家列表已查询');
 $('members').onclick=()=>action(t=>list(t,'members',{community_id:id(),after_id:''}));
 window.communityReadReview=reference=>{if(busy)return;reviewSelection=reference;return action(t=>readCommunity(t,reference));};
 $('review').onclick=()=>action(t=>communityResult(t,'review',{community_id:id(),expected_version:version(),decision:$('decision').value,opinion:$('opinion').value}));
 $('more').onclick=()=>action(t=>page&&list(t,page.operation,page.params,page.merchantOnly,page.periodTotals),page&&isReport(page.operation)?'记录查询完成':'操作完成');
 async function customerRequest(t,operation,params){const generation=directoryGeneration;clearCustomer('loading');try{const r=await call(operation,params,t);if(t!==epoch||generation!==directoryGeneration)return;if(operation==='profile_read'||operation==='profile_update'){profileVersion=r.version;$('nickname').value=r.nickname;$('customerContact').value=r.contact;customerView(operation==='profile_read'?'listed':'saved',r);$('customerResult').textContent=operation==='profile_read'?'个人资料已读取。':'个人资料已保存。';}else{customerView(operation==='referral_code'?'code':'bound',r);$('customerResult').textContent=operation==='referral_code'?'推荐码已读取。':'推荐关系已更新。';}}catch(error){if(t===epoch&&generation===directoryGeneration)clearCustomer(error.serverRejected?'error':'unknown');throw error;}}
 window.communityReadRefunds=()=>action(t=>list(t,'community_refunds',{community_id:window.communityReportSelection(),after_id:''}),'记录查询完成');
 $('readProfile').onclick=()=>action(t=>customerRequest(t,'profile_read',{}),'资料读取完成');
 $('customerProfile').onsubmit=e=>{e.preventDefault();return action(t=>{if(profileVersion===null)throw Error('先读取当前资料');return customerRequest(t,'profile_update',{nickname:$('nickname').value,contact:$('customerContact').value,expected_version:profileVersion});},'资料保存回执已收到');};
 $('referralCode').onclick=()=>action(t=>customerRequest(t,'referral_code',{}),'推荐码已读取');
 $('bindReferrer').onclick=()=>action(t=>customerRequest(t,'referral_bind',{code:$('referralInput').value}),'推荐关系绑定回执已收到');
 $('notices').onclick=()=>{customerView('notices');return action(t=>list(t,'notices',{after_id:''}),'通知读取完成');};
 $('communityOrders').onclick=()=>action(t=>list(t,'community_orders',{community_id:window.communityReportSelection(),after_id:'',period:window.communityEarningsPeriod()}),'记录查询完成');
 $('communityEarnings').onclick=()=>action(t=>list(t,'community_earnings',{community_id:window.communityReportSelection(),after_id:'',period:window.communityEarningsPeriod()}),'记录查询完成');
 $('bindReceiver').onclick=()=>action(async t=>{const generation=directoryGeneration,selectedReference=$('reference').value;reportView('loading');$('result').textContent='';try{const r=await call('community_receiver_bind',{community_id:id(),provider_workspace:$('receiverWorkspace').value,receiver_id:$('receiverId').value,expected_version:Number($('receiverVersion').value)},t);if(t===epoch&&generation===directoryGeneration&&selectedReference===$('reference').value){$('receiverVersion').value=r.version;resultSummary('分账接收方已保存。');reportView('binding',r);}}catch(error){if(t===epoch&&generation===directoryGeneration&&selectedReference===$('reference').value)reportView('error');throw error;}});
 let merchantListRevision=0;
 async function merchants(t,afterWorkspace='',readWorkspace=null){
  const readSelection=merchantSelection;merchantView('loading');
  const listRevision=++merchantListRevision;
  if(!afterWorkspace){merchantPage=null;$('merchantRecords').replaceChildren();$('merchantResult').textContent='';$('moreMerchants').hidden=true;}
  $('platformMerchants').disabled=true;$('moreMerchants').disabled=true;
  try{
   const r=await readFPlatform('platform_merchants',{after_workspace:afterWorkspace},t);if(t!==epoch||listRevision!==merchantListRevision||readWorkspace&&(readSelection!==merchantSelection||readWorkspace!==$('platformMerchantWorkspace').value))return;
   const rows=[];
   for(const item of r.records){
    const line=document.createElement('article'),select=document.createElement('button');
    line.textContent=(item.name||item.workspace)+' · '+item.workspace+' · 平台状态 '+merchantLifecycleText(item.lifecycle.status)+' · 门店状态 '+merchantStoreText(item.store_status)+' · 版本 '+item.lifecycle.version;
    select.textContent='选择商家';select.onclick=()=>{if(busy||t!==epoch||listRevision!==merchantListRevision)return;$('platformMerchantWorkspace').value=item.workspace;$('platformMerchantVersion').value=item.lifecycle.version;$('platformMerchantState').value=item.lifecycle.status;$('platformMerchantReason').value=item.lifecycle.reason||'';merchantView('detail',{item,afterWorkspace});};
    line.append(select);rows.push(line);
   }
   for(const item of r.unavailable_mappings||[]){const line=document.createElement('article');line.textContent=item.workspace+' · 商家资料不可用，未读取其门店及订单';rows.push(line);}
   $('merchantRecords').replaceChildren(...rows);
   $('merchantResult').textContent=(r.coverage_complete===false?'部分商家资料暂不可用；':'')+(r.records.length?'共 '+r.records.length+' 家已准入商家。':'暂无已准入商家');
   merchantPage=r.has_more&&typeof r.next_cursor==='string'&&r.next_cursor>afterWorkspace?r.next_cursor:null;
   $('moreMerchants').hidden=!merchantPage;merchantPageBoundary=afterWorkspace;
   merchantView('listed',{result:r,select:item=>{if(busy||t!==epoch||listRevision!==merchantListRevision)return;selectMerchant(item,afterWorkspace);}});
   if(readWorkspace){const item=r.records.find(item=>item.workspace===readWorkspace);if(item)selectMerchant(item,afterWorkspace);else{$('platformMerchantVersion').value='';merchantView('error',{message:'未找到所选商家，请返回列表重新选择。'});}}
  }catch(error){if(t===epoch&&listRevision===merchantListRevision&&(!readWorkspace||readSelection===merchantSelection&&readWorkspace===$('platformMerchantWorkspace').value)){merchantView(error.message==='TEMPORARY_UNAVAILABLE'&&!readWorkspace?'temporary':'error');if(error.message!=='TEMPORARY_UNAVAILABLE')$('merchantRecords').replaceChildren();$('merchantResult').textContent='';$('platformMerchantWorkspace').value='';$('platformMerchantVersion').value='';$('platformMerchantReason').value='';
   if(error.message!=='TEMPORARY_UNAVAILABLE'){merchantPage=null;$('moreMerchants').hidden=true;}
  }throw error;}finally{if(t===epoch){$('platformMerchants').disabled=false;$('moreMerchants').disabled=false;}}
 }
 $('platformMerchants').onclick=()=>action(t=>merchants(t));
 $('moreMerchants').onclick=()=>action(t=>merchantPage&&merchants(t,merchantPage));
 let merchantSelection=0,merchantPageBoundary='';
 function selectMerchant(item,afterWorkspace){$('platformMerchantWorkspace').value=item.workspace;$('platformMerchantVersion').value=item.lifecycle.version;$('platformMerchantState').value=item.lifecycle.status;$('platformMerchantReason').value=item.lifecycle.reason||'';merchantPageBoundary=afterWorkspace;merchantView('detail',{item,afterWorkspace});}
 window.communityReadMerchant=()=>action(t=>{const workspace=$('platformMerchantWorkspace').value;if(!workspace)throw Error('请先选择商家');$('platformMerchantVersion').value='';return merchants(t,merchantPageBoundary,workspace);});
 const merchantSelectionKey=()=>JSON.stringify(['platformMerchantWorkspace','platformMerchantState','platformMerchantVersion','platformMerchantReason'].map(key=>$(key).value));
 for(const field of ['platformMerchantWorkspace','platformMerchantState','platformMerchantVersion','platformMerchantReason']){
  const changed=()=>{merchantSelection++;$('result').textContent='';if(field==='platformMerchantWorkspace')merchantView('reset');if(field==='platformMerchantWorkspace')$('platformMerchantVersion').value='';};
  $(field).oninput=changed;$(field).onchange=changed;
 }
 $('saveMerchantState').onclick=()=>action(async t=>{
  if(String($('platformMerchantVersion').value).trim()==='')throw Error('请先回读商家详情');
  const selection=merchantSelection,key=merchantSelectionKey(),current=()=>t===epoch&&selection===merchantSelection&&key===merchantSelectionKey();
  $('result').textContent='';merchantView('saving');
  try{const r=await call('platform_merchant_state',{merchant_workspace:$('platformMerchantWorkspace').value,status:$('platformMerchantState').value,expected_version:Number($('platformMerchantVersion').value),reason:$('platformMerchantReason').value},t);
   if(!current())return;$('platformMerchantVersion').value=r.version;resultSummary('商家经营状态已保存。');merchantView('saved',{workspace:$('platformMerchantWorkspace').value,lifecycle:r});
  }catch(error){if(current()){$('result').textContent='';$('platformMerchantVersion').value='';merchantView('error');}throw error;}
 });
 function clearPromotionSelection(){for(const key of ['promotionCode','promotionVersion'])$(key).value='';}
 function promotionIntent(params){
  if(!auth)throw Error('需要客户中心登录');
  const key='community-promotion-unconfirmed:'+JSON.stringify([auth.workspace,params.community_id,params.scene,params.title.trim(),params.expires_at]);
  try{if(localStorage.getItem(key))throw Error('PENDING');localStorage.setItem(key,'UNKNOWN');if(localStorage.getItem(key)!=='UNKNOWN')throw Error('STORAGE');}
  catch(error){throw Error(error.message==='PENDING'?'推广创建结果未确认，请刷新推广列表':'推广创建失败，请重试');}
  return key;
 }
 async function promotionMutation(t,operation,params){
  const generation=directoryGeneration,selectedReference=$('reference').value;
  const intent=operation==='promotion_create'?promotionIntent(params):null;
  promotionRevision++;promotionView('loading');clearPromotionSelection();page=null;$('records').replaceChildren();$('more').hidden=true;$('result').textContent='';
  try{const r=await call(operation,params,t);
   if(intent&&r&&typeof r.id==='string'&&r.id.startsWith('cp_')&&Number.isInteger(r.version))localStorage.removeItem(intent);
   if(t!==epoch||generation!==directoryGeneration||selectedReference!==$('reference').value)return;
   $('promotionCode').value=r.id;$('promotionVersion').value=r.version;$('promotionState').value=r.status;
   if(typeof window.communityPromotionView==='function')promotionView('saved',r);else resultSummary('推广记录已保存。');
  }catch(error){if(intent&&error.serverRejected&&['INVALID_PROMOTION_FIELDS','APPROVED_COMMUNITY_REQUIRED','ORIGINAL_MINI_SCENE_REQUIRED','INVALID_PROMOTION_TITLE_OR_EXPIRY','COMMUNITY_PROMOTION_OWNER_REQUIRED'].includes(error.message))localStorage.removeItem(intent);if(t===epoch&&generation===directoryGeneration&&selectedReference===$('reference').value)promotionView('error');throw error;}
 }
 $('createPromotion').onclick=()=>action(t=>promotionMutation(t,'promotion_create',{community_id:id(),scene:$('promotionScene').value,title:$('promotionTitle').value,expires_at:Math.floor(new Date($('promotionExpiry').value).getTime()/1000)}));
 $('listPromotions').onclick=()=>action(t=>list(t,'promotions',{community_id:id(),after_id:''}));
 $('savePromotionState').onclick=()=>action(t=>promotionMutation(t,'promotion_state',{community_id:id(),code:$('promotionCode').value,expected_version:Number($('promotionVersion').value),status:$('promotionState').value}));
 let platformSelection=0;
 const platformSelectionKey=()=>JSON.stringify([$('platformView').value,$('platformOrderStatus').value]);
 function clearPlatformView(){if(typeof window.communityPlatformOrdersView==='function')window.communityPlatformOrdersView({type:'reset'});if(typeof window.communityPlatformOperationsView==='function')window.communityPlatformOperationsView({type:'reset'});platformPage=null;$('morePlatformView').hidden=true;$('platformViewResult').textContent='';}
 for(const field of ['platformView','platformOrderStatus']){const changed=()=>{platformSelection++;clearPlatformView();};$(field).oninput=changed;$(field).onchange=changed;}
 // Insert inside existing communities IIFE after the original bind handler.
 let receiverGeneration=0,receiverPage=null,receiverAfter='';
 const receiverView=(type,record)=>{if(typeof window.communityReceiverView==='function')window.communityReceiverView({type,record});};
 const receiverContext=()=>[epoch,$('reference').value,$('receiverWorkspace').value,$('receiverId').value].join('\u0000');
 function resetReceiver(type='reset'){receiverGeneration++;receiverPage=null;receiverAfter='';$('moreReceiverRelations').hidden=true;$('receiverVersion').value='';receiverView(type);}
 window.communityReceiverReset=type=>{resetReceiver(type);if(type==='identity-reset')$('receiverCommunityReference').value='';};
 for(const key of ['receiverWorkspace','receiverId']){$(key).oninput=()=>resetReceiver();$(key).onchange=()=>resetReceiver();}
 $('receiverCommunityReference').oninput=()=>{$('reference').value=$('receiverCommunityReference').value;$('reference').oninput();resetReceiver();};
 async function receiverRead(t){
  const context=receiverContext(),gen=++receiverGeneration;receiverPage=null;$('moreReceiverRelations').hidden=true;$('receiverVersion').value='';receiverView('loading');
  const valid=()=>t===epoch&&gen===receiverGeneration&&context===receiverContext();
  try{const r=await call('community_receiver_read',{community_id:id(),provider_workspace:$('receiverWorkspace').value,receiver_id:$('receiverId').value},t);
   if(!valid())return;$('receiverVersion').value=r.version;receiverView('detail',r);
  }catch(error){if(valid())resetReceiver('error');throw error;}
 }
 async function receiverList(t,after=''){
  const context=receiverContext(),gen=++receiverGeneration;receiverPage=null;$('moreReceiverRelations').hidden=true;$('receiverVersion').value='';receiverView('loading');
  const valid=()=>t===epoch&&gen===receiverGeneration&&context===receiverContext();
  try{const r=await call('community_receiver_list',{community_id:id(),provider_workspace:$('receiverWorkspace').value,after_id:after},t);if(!valid())return;
   receiverAfter=after;receiverPage=r.has_more?r.next_cursor:null;$('moreReceiverRelations').hidden=!receiverPage;
   receiverView('listed',{result:r,select:item=>{if(!valid()||busy)return;return action(n=>{$('receiverId').value=item.receiver_id;return receiverRead(n);});}});
  }catch(error){if(valid())resetReceiver('error');throw error;}
 }
 window.communityReceiverReturn=()=>action(t=>receiverList(t,receiverAfter));
 $('listReceiverRelations').onclick=()=>action(t=>receiverList(t));
 $('moreReceiverRelations').onclick=()=>action(t=>receiverPage&&receiverList(t,receiverPage));
 $('readReceiverRelation').onclick=()=>action(t=>receiverRead(t));
 // Reuse original mutation exactly; a read-only query never invokes this handler.
 $('bindReceiver').onclick=()=>action(async t=>{
  if(String($('receiverVersion').value).trim()==='')throw Error('请先查询接收关系后再保存');
  const params={community_id:id(),provider_workspace:$('receiverWorkspace').value,receiver_id:$('receiverId').value,expected_version:Number($('receiverVersion').value)};
  const context=receiverContext(),selectedVersion=$('receiverVersion').value,gen=++receiverGeneration;receiverPage=null;$('moreReceiverRelations').hidden=true;receiverView('loading');reportView('loading');$('result').textContent='';
  const valid=()=>t===epoch&&gen===receiverGeneration&&context===receiverContext();
  try{const r=await call('community_receiver_bind',params,t);if(!valid()||selectedVersion!==$('receiverVersion').value)return;$('receiverVersion').value=r.version;resultSummary('分账接收方已保存。');reportView('binding',r);receiverView('saved',r);}
  catch(error){if(valid()){resetReceiver('error');$('result').textContent='';reportView('error');}throw error;}
 });

 async function readFPlatform(operation,params,t){
  const identity=auth;
  const operations={platform_orders:'mall_orders',platform_customers:'mall_customers',platform_merchants:'mall_merchants',platform_overview:'mall_overview'};
  if(!identity||identity.adminKind!=='ROOT'||identity.role!=='PLATFORM_OWNER'||!operations[operation])return call(operation,params,t);
  const response=await fetch('/community-preview/community/admin',{
   method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',
   headers:{'Content-Type':'application/json','X-CSRF-Token':identity.csrf},
   body:JSON.stringify({operation:operations[operation],params}),
  });
  if(t!==epoch||auth!==identity)throw Error('当前登录会话已变化');
  if(!response.ok)throw Error(response.status===403?'当前账号无法读取 F 版数据。':'暂时无法读取 F 版数据，请重试。');
  const {result}=await response.json();
  if(t!==epoch||auth!==identity)throw Error('当前登录会话已变化');
  if(operation==='platform_overview'){
   if(!result||!result.order_counts||!Number.isSafeInteger(result.admitted_store_count))throw Error('F 版经营汇总回包无效。');
   return result;
  }
  const cursorType=operation==='platform_orders'?'number':'string';
  if(!Array.isArray(result?.records)||(result.has_more&&typeof result.next_cursor!==cursorType))throw Error('F 版列表回包无效。');
  return result;
 }
 async function platformView(t,operation,params){
  const selection=platformSelection,key=platformSelectionKey(),current=()=>t===epoch&&selection===platformSelection&&key===platformSelectionKey();clearPlatformView();
  try{const r=await readFPlatform(operation,params,t);if(!current())return;
   const platformMessage=r.coverage_complete===false?'部分商家资料暂不可用；当前仅显示可查看门店。':'平台经营数据已读取。',compatibility=document.createElement('span');compatibility.hidden=true;compatibility.textContent=JSON.stringify(r,null,2);$('platformViewResult').replaceChildren(platformMessage,compatibility);
   if(operation==='platform_overview'&&typeof window.communityHomeMetrics==='function')window.communityHomeMetrics({kind:'platform',...r});
   if(typeof window.communityPlatformOrdersView==='function')window.communityPlatformOrdersView({type:operation==='platform_orders'?'listed':'reset',record:r,current});
   if(typeof window.communityPlatformOperationsView==='function')window.communityPlatformOperationsView({type:operation==='platform_orders'?'reset':'listed',operation,record:r,current});
   platformPage=r.has_more?{operation,params:{...params,after_id:r.next_cursor}}:null;$('morePlatformView').hidden=!platformPage;
  }catch(error){if(current())clearPlatformView();throw error;}
 }
 window.communityUpdatePlatformCustomer=async params=>{
  if(!auth)throw Error('需要客户中心登录');
  if(busy)throw Error('正在处理上一项操作，请稍后重试。');
  const t=epoch,selection=platformSelection,key=platformSelectionKey();busy=true;
  try{const result=await call('platform_customers',params,t);if(t!==epoch||selection!==platformSelection||key!==platformSelectionKey())throw Error('页面范围已变化，请重新查询后编辑。');return result;}
  finally{if(t===epoch)busy=false;}
 };
 $('readPlatformView').onclick=()=>action(t=>{const op=$('platformView').value;const params=op==='platform_overview'?{}:op==='platform_orders'?{after_id:0,status:$('platformOrderStatus').value}:{after_id:op==='platform_audit'?0:''};return platformView(t,op,params);});
 $('morePlatformView').onclick=()=>action(t=>platformPage&&platformView(t,platformPage.operation,platformPage.params));
 window.configureCommunityPortal(null);
 try{
  if(location.hostname==='community-preview.wenwenwenyiyiyi.work'&&location.hash.startsWith('#preview=')){
   const context=JSON.parse(decodeURIComponent(location.hash.slice(9)));
   history.replaceState(null,'',location.pathname);
   window.configureCommunityPortal(context);
  }
 }catch(_){window.configureCommunityPortal(null);}
})();
