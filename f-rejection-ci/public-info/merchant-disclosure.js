'use strict';
const {draft,fromWire,fields,id,version} = require('../../disclosure-contract');
const labels = {EMPTY:'尚未提交',PENDING:'待平台审核',APPROVED:'已通过审核',REJECTED:'审核未通过',WITHDRAWN:'已撤回'};
const empty = () => ({disclosureBusy:false,disclosureForm:null,disclosureConsent:false,
  disclosureStores:[],disclosureName:'',disclosureMessage:'',disclosureReason:'',disclosureState:'',disclosureCanWithdraw:false});
const ready = page => !page._disclosureHidden && page.current() && page.data.view==='settings' &&
  page.data.settings && page.session && page.session.isAuthenticated() && page.scene && page.data.workspace;

function active(page,scope) {
  return !!scope && page._disclosure===scope && ready(page) && page.session===scope.session &&
    page.scene===scope.scene && page.data.workspace===scope.workspace && page.epoch===scope.epoch &&
    scope.session.getGeneration()===scope.generation && getApp().globalData.scene===scope.ambient;
}

function usable(page,scope) {
  if (active(page,scope)) return true;
  if (scope && page._disclosure===scope && !page.dead) page.clearDisclosure();
  return false;
}

const request = (scope,params) => scope.session.merchant(scope.scene,'storefront_info',params);
const verify = ok => { if (!ok) throw Error('UNVERIFIED_DISCLOSURE'); };
const confirmWithdraw = name => new Promise(resolve=>wx.showModal({
  title:'撤回公开资料',content:'撤回后，顾客将无法查看「'+name+'」的这份资料，待审内容和公开草稿也会清除。',
  confirmText:'确认撤回',cancelText:'取消',success:result=>resolve(result.confirm===true),fail:()=>resolve(false)
}));

function display(page,scope,response,operation) {
  verify(response && version(response.version) && Object.prototype.hasOwnProperty.call(labels,response.state));
  if (operation==='submit') verify(response.version===scope.version+1 && response.state==='PENDING');
  if (operation==='withdraw') verify(response.version===scope.version+1 && response.state==='WITHDRAWN');
  const canWithdraw = !['EMPTY','WITHDRAWN'].includes(response.state);
  const form = canWithdraw?fromWire(response.public_info):{};
  const reason = response.state==='REJECTED' && typeof response.reason==='string'?response.reason.slice(0,480):'';
  scope.version=response.version;
  page.setData({disclosureForm:form,disclosureConsent:false,disclosureBusy:false,
    disclosureName:scope.store.name,disclosureState:labels[response.state],disclosureReason:reason,
    disclosureCanWithdraw:canWithdraw,disclosureMessage:operation==='submit'?'申请已提交，审核通过后才会展示。':
      operation==='withdraw'?'已撤回，公开资料已清除。':''});
}

function failed(page,scope,write) {
  if (!usable(page,scope)) return;
  page.clearDisclosure();
  page.setData({disclosureMessage:write?'操作结果尚未确认，请重新读取后再操作。':'暂时无法核实门店或查看权限，请重新读取。'});
}

async function readStore(page,scope,store) {
  scope.store=store;
  scope.version=null;
  page.setData({disclosureForm:null,disclosureBusy:true,disclosureConsent:false,disclosureMessage:'正在读取公开资料…',
    disclosureName:'',disclosureReason:'',disclosureState:'',disclosureCanWithdraw:false});
  try {
    const reply=await request(scope,{action:'read',id:store.id});
    if (usable(page,scope)) display(page,scope,reply,'read');
  } catch (_) { failed(page,scope,false); }
}

const methods = {
  clearDisclosure() {
    this._disclosure=null;
    if (!this.dead) this.setData(empty());
  },
  hideDisclosure() {
    const scope=this._disclosure;
    this._savedDisclosure=null;
    if (active(this,scope) && this.data.disclosureForm && !this.data.disclosureBusy) {
      this._savedDisclosure={scope,form:{...this.data.disclosureForm}};
    }
    this._disclosureHidden=true;
    this.clearDisclosure();
  },
  resumeDisclosure() {
    const saved=this._savedDisclosure;
    const hidden=this._disclosureHidden;
    this._savedDisclosure=null;
    this._disclosureHidden=false;
    if (!hidden) {
      if (this._disclosure && !active(this,this._disclosure)) this.clearDisclosure();
      return;
    }
    if (ready(this)) return this.reloadDisclosure(saved);
  },
  async reloadDisclosure(saved) {
    if (this.data.disclosureBusy) return;
    this.clearDisclosure();
    if (!ready(this)) return;
    const scope={session:this.session,generation:this.session.getGeneration(),epoch:this.epoch,ambient:getApp().globalData.scene,
      scene:this.scene,workspace:this.data.workspace,stores:[]};
    this._disclosure=scope;
    this.setData({disclosureBusy:true,disclosureMessage:'正在核实门店权限…'});
    try {
      let after='';
      do {
        const list=await request(scope,after?{action:'list',after_id:after}:{action:'list'});
        if (!usable(this,scope)) return;
        verify(list && Array.isArray(list.records) && list.records.length<=50 && typeof list.has_more==='boolean');
        let cursor=after;
        for (const store of list.records) {
          verify(store && id(store.id) && store.id>cursor);
          cursor=store.id;
          if (store.scene!==scope.scene || store.workspace!==scope.workspace) continue;
          verify(typeof store.name==='string' && store.name.trim() && store.name.length<=240);
          scope.stores.push({id:store.id,name:store.name});
        }
        verify(list.has_more?cursor>after && list.next_cursor===cursor:list.next_cursor===null);
        after=list.next_cursor;
      } while(after);
      if (!scope.stores.length) {
        this.setData({disclosureBusy:false,disclosureMessage:'当前账号没有可维护的公开门店，请由已开台的店主操作。'});
        return;
      }
      const previous=saved && saved.scope;
      const restore=previous && previous.session===scope.session && previous.epoch===scope.epoch &&
        previous.generation===scope.generation && previous.workspace===scope.workspace &&
        previous.scene===scope.scene && previous.ambient===scope.ambient && previous.store &&
        scope.stores.find(s=>s.id===previous.store.id);
      if (scope.stores.length>1) {
        this.setData({disclosureStores:scope.stores.map(s=>({...s})),disclosureBusy:false,disclosureMessage:'请选择要维护的门店。'});
        if (!restore) return;
      }
      await readStore(this,scope,restore || scope.stores[0]);
      if (restore && usable(this,scope) && scope.version===previous.version) {
        this.setData({disclosureForm:saved.form,disclosureConsent:false});
      }
    } catch (_) { failed(this,scope,false); }
  },
  chooseDisclosureStore(event) {
    const scope=this._disclosure;
    if (!usable(this,scope) || this.data.disclosureBusy) return;
    const store=scope.stores[Number(event.currentTarget.dataset.index)];
    if (store) return readStore(this,scope,store);
  },
  editDisclosure(event) {
    if (!usable(this,this._disclosure) || !this.data.disclosureForm || this.data.disclosureBusy) return;
    const key=event.currentTarget.dataset.key;
    if (!fields.includes(key) || typeof event.detail.value!=='string') return;
    this.setData({disclosureForm:{...this.data.disclosureForm,[key]:event.detail.value},disclosureConsent:false,disclosureMessage:''});
  },
  consentDisclosure(event) {
    if (!usable(this,this._disclosure) || !this.data.disclosureForm || this.data.disclosureBusy) return;
    const values=event.detail.value;
    this.setData({disclosureConsent:Array.isArray(values) && values.length===1 && values[0]==='public'});
  },
  submitDisclosure() { return this.writeDisclosure('submit'); },
  withdrawDisclosure() { return this.writeDisclosure('withdraw'); },
  async writeDisclosure(action) {
    const scope=this._disclosure;
    if (!usable(this,scope) || this.data.disclosureBusy || !scope.store || !version(scope.version) ||
        !this.data.disclosureForm || !['submit','withdraw'].includes(action)) return;
    const params={action,id:scope.store.id,expected_version:scope.version};
    if (action==='submit') {
      if (!this.data.disclosureConsent) {this.setData({disclosureMessage:'请先确认同意公开所填资料。'});return;}
      try { params.public_info=draft(this.data.disclosureForm); }
      catch(error) {this.setData({disclosureMessage:error.message});return;}
      params.consent=true;
    } else if (!this.data.disclosureCanWithdraw) return;
    this.setData({disclosureBusy:true,disclosureMessage:''});
    try {
      if (action==='withdraw') {
        const confirmed=await confirmWithdraw(scope.store.name);
        if (!usable(this,scope)) return;
        if (!confirmed) {this.setData({disclosureBusy:false});return;}
      }
      const reply=await request(scope,params);
      if (usable(this,scope)) display(this,scope,reply,action);
    } catch (_) { failed(this,scope,true); }
  }
};

module.exports={data:empty(),methods};
