function createPortalMallRefunds(main, getIdentity) {
  const panel = document.createElement('section');
  panel.className = 'portal-mall-view';
  panel.hidden = true;
  panel.innerHTML = '<h2>爱心商城退款申请</h2><p role="status"></p><ul></ul><button type="button" hidden>下一页</button>';
  main.append(panel);
  const status = panel.querySelector('[role=status]');
  const list = panel.querySelector('ul');
  const next = panel.querySelector('button');
  const labels = {SUBMITTED:'待审核', APPROVED:'待退款', EXECUTION_RESERVED:'退款处理中', COMPLETED:'已退款', REJECTED:'未通过', CLOSED:'退款已关闭'};
  let identity, cursor = '', generation = 0, busy = false;
  async function request(operation, params) {
    if (!identity || identity !== getIdentity()) throw Error('请重新打开退款管理。');
    const response = await fetch('/community-preview/community/admin', {
      method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',
      headers:{'Content-Type':'application/json','X-CSRF-Token':identity.csrf},
      body:JSON.stringify({operation,params}),
      signal:AbortSignal.timeout(25000)
    });
    if (!response.ok) throw Error(response.status===403?'当前工作区没有爱心商城退款权限。':'暂未确认退款结果，请重新查询。');
    const {result}=await response.json();
    return result;
  }
  function render(record) {
    const row=document.createElement('li'), summary=document.createElement('p');
    const tail=String(record.reference).replace(/[^0-9]/g,'').slice(-6).padStart(6,'0');
    summary.textContent='订单尾号 '+tail+' · 退款 '+(record.amount_minor/100).toFixed(2)+' 元 · '+(labels[record.status]||'待核实');
    const reason=document.createElement('p');
    reason.textContent=record.reason;
    row.append(summary,reason);
    const canApprove=record.status==='SUBMITTED'||record.status==='APPROVED';
    if(canApprove||record.status==='EXECUTION_RESERVED'){
      const button=document.createElement('button');
      button.type='button';
      button.textContent=canApprove?'同意退款':'刷新退款进度';
      button.onclick=async()=>{
        if(busy)return;
        busy=true;button.disabled=true;const ticket=generation;
        try{
          const params={application_id:record.application_id};
          if(canApprove)params.expected_revision=record.revision;
          await request(canApprove?'mall_refund_approve':'mall_refund_query',params);
          if(ticket===generation)await load();
        }catch(error){if(ticket===generation)status.textContent=error.message;}
        finally{busy=false;if(ticket===generation)button.disabled=false;}
      };
      row.append(button);
    }
    list.append(row);
  }
  async function load(append=false) {
    const ticket=++generation;
    if(!append){list.replaceChildren();cursor='';next.hidden=true;}
    status.textContent='正在读取退款申请…';
    try{
      const data=await request('mall_refunds',{after_id:cursor});
      if(ticket!==generation)return;
      if(!Array.isArray(data?.records)||data.has_more&&!data.next_cursor)throw Error('未能读取退款申请。');
      for(const record of data.records)render(record);
      cursor=data.has_more?data.next_cursor:'';
      next.hidden=!cursor;
      status.textContent=list.childElementCount?'':'暂无退款申请。';
    }catch(error){if(ticket===generation)status.textContent=error.message;}
  }
  next.onclick=()=>load(true);
  return {
    open(){identity=getIdentity();if(!identity)return;panel.hidden=false;
      return load();},
    hide(){++generation;identity=null;panel.hidden=true;list.replaceChildren();status.textContent='';}
  };
}
