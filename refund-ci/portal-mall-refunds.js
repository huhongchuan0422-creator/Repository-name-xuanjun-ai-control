function createPortalMallRefunds(main, getIdentity) {
  const panel = document.createElement('section');
  panel.className = 'portal-mall-view mall-after-sales';
  panel.hidden = true;
  panel.innerHTML = '<h2>爱心商城售后</h2><p role="status" aria-live="polite"></p><ul></ul><button type="button" hidden>下一页</button>';
  main.append(panel);
  const status = panel.querySelector('[role=status]');
  const list = panel.querySelector('ul');
  const next = panel.querySelector('button');
  const labels = {SUBMITTED:'待审核', AWAITING_RETURN:'待退回商品', APPROVED:'待退款', EXECUTION_RESERVED:'退款处理中', COMPLETED:'已退款', REJECTED:'未通过', CLOSED:'退款已关闭'};
  let identity, cursor = '', generation = 0, busy = false;
  async function request(operation, params) {
    if (!identity || identity !== getIdentity()) throw Error('请重新打开退款管理。');
    const requester = identity;
    const response = await fetch('/community-preview/community/admin', {
      method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',
      headers:{'Content-Type':'application/json','X-CSRF-Token':identity.csrf},
      body:JSON.stringify({operation,params}),
      signal:AbortSignal.timeout(25000)
    });
    if (!response.ok) throw Error(response.status===403?'当前工作区没有爱心商城退款权限。':'暂未确认退款结果，请重新查询。');
    const {result}=await response.json();
    if(requester !== identity || requester !== getIdentity()) throw Error('请重新打开退款管理。');
    return result;
  }
  function render(record, refundEnabled) {
    const row=document.createElement('li'), summary=document.createElement('p');
    const tail=String(record.reference).replace(/[^0-9]/g,'').slice(-6).padStart(6,'0');
    const kind=document.createElement('strong');
    kind.textContent=record.return_required?'退货退款':'仅退款';
    const badge=document.createElement('span');
    badge.textContent=labels[record.status]||'待核实';
    summary.className='mall-return-title';
    summary.append(kind,badge);
    const details=document.createElement('p');
    details.textContent='订单尾号 '+tail+' · '+(record.amount_minor/100).toFixed(2)+' 元';
    const reason=document.createElement('p');
    reason.textContent='申请原因　'+record.reason;
    row.append(summary,details,reason);
    if(record.status==='REJECTED' && record.opinion){
      const opinion=document.createElement('p');
      opinion.textContent='拒绝原因　'+record.opinion;
      row.append(opinion);
    }
    if(record.return_instructions){
      const instructions=document.createElement('p');
      instructions.textContent='退回指引：'+record.return_instructions;
      row.append(instructions);
    }
    const reviewingReturn=record.status==='SUBMITTED'&&record.return_required===true;
    const actions={
      SUBMITTED:reviewingReturn?['mall_return_approve','同意退货']:['mall_refund_approve','同意退款'],
      AWAITING_RETURN:['mall_return_receive','确认收到退货并退款'],
      APPROVED:['mall_refund_approve','发起退款'],
      EXECUTION_RESERVED:['mall_refund_query','刷新退款进度']
    };
    const action=actions[record.status];
    let instructionsInput;
    if(reviewingReturn){
      const label=document.createElement('label');
      label.textContent='退回指引';
      instructionsInput=document.createElement('textarea');
      instructionsInput.required=true;
      instructionsInput.maxLength=300;
      instructionsInput.placeholder='填写退回地点和办理方式';
      label.append(instructionsInput);
      row.append(label);
    }
    if(action){
      let [operation,title]=action;
      const button=document.createElement('button');
      button.type='button';
      button.textContent=title;
      if(!refundEnabled && operation!=='mall_return_approve'){
        button.disabled=true;
        const hint=document.createElement('p');
        hint.textContent='商城微信退款尚未启用，请联系平台支付管理员。';
        row.append(hint);
      }
      button.onclick=async()=>{
        if(busy||button.disabled)return;
        const params={application_id:record.application_id};
        if(operation!=='mall_refund_query')params.expected_revision=record.revision;
        if(instructionsInput){
          params.return_instructions=instructionsInput.value.trim();
          if(!params.return_instructions){
            status.textContent='请填写退回指引。';
            instructionsInput.focus();
            return;
          }
        }
        busy=true;button.disabled=true;const ticket=generation;
        try{
          const result=await request(operation,params);
          if(ticket!==generation)return;
          if(operation==='mall_refund_query' && result?.status==='RESUME_REQUIRED' &&
              result.application_id===record.application_id){
            operation='mall_refund_approve';
            button.textContent='继续原退款';
            status.textContent='上次操作在发起退款前中断，请继续原退款。';
            return;
          }
          if(ticket===generation)await load();
        }catch(error){if(ticket===generation)status.textContent=error.message;}
        finally{busy=false;if(ticket===generation)button.disabled=false;}
      };
      row.append(button);
    }
    if(record.status==='SUBMITTED'){
      const reject=document.createElement('button');
      reject.type='button';
      reject.className='mall-return-secondary';
      reject.textContent='拒绝申请';
      reject.onclick=async()=>{
        if(busy)return;
        const reason=window.prompt('请填写拒绝原因，买家将在订单中看到。');
        if(reason===null)return;
        const opinion=reason.trim();
        if(!opinion || opinion.length>300){
          status.textContent='请填写 1 至 300 字的拒绝原因。';
          return;
        }
        const ticket=generation;
        busy=true;
        try{
          await request('mall_refund_reject',{
            application_id:record.application_id,expected_revision:record.revision,opinion
          });
          if(ticket===generation)await load();
        }catch(error){
          if(ticket===generation)status.textContent=error.message;
        }finally{
          busy=false;
        }
      };
      row.append(reject);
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
      for(const record of data.records)render(record,data.refund_enabled===true);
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
