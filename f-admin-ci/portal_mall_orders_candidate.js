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
    return [['订单号',order.reference],['用户 / 收货人',order.customer_name],['商品摘要',order.product_summary],['订单金额',money(order.amount_minor)],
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
    const selected=orders.filter(order=>(!query||String(order.reference).toLowerCase().includes(query))&&(filter==='ALL'||order.state===filter));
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
      form.elements.workspace.replaceChildren(new Option('选择商家工作区',''),...workspaces.map(workspace=>new Option(workspace,workspace)));
      if(canReadFOrders(identity)){
        form.elements.workspace.add(new Option('F 版商城（平台只读）',fPlatformWorkspace));
        form.elements.workspace.value=fPlatformWorkspace;
      }else if(workspaces.length===1)form.elements.workspace.value=workspaces[0];
      return query();},
    hide(){++ticket;identity=null;orders=[];cursor='';panel.hidden=true;form.reset();form.elements.workspace.replaceChildren();
      rows.replaceChildren();detail.querySelector('dl').replaceChildren();next.disabled=false;notice.textContent='';},
  };
}

