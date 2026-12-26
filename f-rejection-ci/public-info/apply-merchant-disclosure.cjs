'use strict';
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const once=(source,pattern,fn)=>{
  if ([...source.matchAll(pattern)].length!==1) throw Error('请核对商家工作台锚点 '+pattern);
  return source.replace(pattern,fn);
};
const markup=[
  '<view class="store-disclosure card form-card">',
  '  <text class="section-title">顾客可见资料</text>',
  '  <text class="hint">请单独填写对外展示的内容。入驻资料和内部联系方式不会自动公开。</text>',
  '  <button class="refresh-disclosure" bindtap="reloadDisclosure" disabled="{{disclosureBusy}}">重新读取</button>',
  '  <button wx:for="{{disclosureStores}}" wx:key="id" data-index="{{index}}" disabled="{{disclosureBusy}}" bindtap="chooseDisclosureStore">{{item.name}}</button>',
  '  <text wx:if="{{disclosureName}}" class="field-label">{{disclosureName}} · {{disclosureState}}</text>',
  '  <text wx:if="{{disclosureReason}}" class="hint">请修改后重新提交。{{disclosureReason}}</text>',
  '  <view wx:if="{{disclosureForm}}">',
  ...[['description','门店介绍',500],['business_hours','营业时间',100],['phone','公开电话',24],['address','门店地址',120],
      ['latitude','纬度（GCJ-02）',24],['longitude','经度（GCJ-02）',24]].map(([key,label,max])=>
    '    <label>'+label+'<input aria-label="'+label+'" value="{{disclosureForm.'+key+'||\'\'}}" data-key="'+key+'" bindinput="editDisclosure" maxlength="'+max+'" disabled="{{disclosureBusy}}" placeholder="选填"/></label>'),
  '    <text class="hint">只填地址也可展示。填写地址及对应的经纬度后，顾客可打开地图导航。</text>',
  '    <checkbox-group bindchange="consentDisclosure"><label><checkbox color="#1264dc" checked="{{disclosureConsent}}" value="public" disabled="{{disclosureBusy}}"/>同意审核通过后向顾客展示上述内容。重新提交后，旧版立即停止展示。</label></checkbox-group>',
  '    <view class="disclosure-actions">',
  '      <button class="primary" bindtap="submitDisclosure" disabled="{{disclosureBusy||!disclosureConsent}}">提交审核</button>',
  '      <button wx:if="{{disclosureCanWithdraw}}" bindtap="withdrawDisclosure" disabled="{{disclosureBusy}}">撤回公开资料</button>',
  '    </view>',
  '  </view>',
  '  <text wx:if="{{disclosureMessage}}" class="hint">{{disclosureMessage}}</text>',
  '</view>'
].join('\n');
const styles=[
  '.store-disclosure.card { background:#fff;border-color:#d4e4fc;color:#153051; }',
  '.store-disclosure .section-title,.store-disclosure .field-label { display:block;color:#153051;overflow-wrap:anywhere; }',
  '.store-disclosure .hint { display:block;margin:12rpx 0;color:#485f7d;overflow-wrap:anywhere; }',
  '.store-disclosure label { display:block;margin-top:14rpx;line-height:1.6;color:#153051; }',
  '.store-disclosure input { width:100%;box-sizing:border-box;color:#153051;background:#f8fbff;border-color:#cadaee; }',
  '.store-disclosure .disclosure-actions { display:flex;gap:14rpx;flex-wrap:wrap; }',
  '.store-disclosure button { margin:14rpx 0;color:#1254b0;background:#eef5ff;padding:12rpx 18rpx; }',
  '.store-disclosure button.primary { color:#fff;background:#1259c5; }',
  '.store-disclosure button[disabled] { color:#62748f;background:#edf2f9; }',
].join('\n');

function adapt({source,template,css,session}) {
  if (source.includes('./merchant-disclosure')||template.includes('store-disclosure')||session.includes('storefront_info')) throw Error('已适配，请核实当前版本');
  session=once(session,/!(['"]?\[[^\n]+?\])\.includes\(operation\)\|\|!params\|\|typeof params!=='object'\|\|Array\.isArray\(params\)\)throw Error\('INVALID_MERCHANT_REQUEST'\);/g,
    (match,ops)=>{
      if (!ops.includes("'workspaces'") || !ops.includes("'onboarding'")) throw Error('原鉴权参数已变更');
      return "!(operation==='storefront_info'?require('./disclosure-contract').allowed(params):"+ops+".includes(operation))||!params||typeof params!=='object'||Array.isArray(params))throw Error('INVALID_MERCHANT_REQUEST');";
    });
  source=once(source,/\bdata:\{(?=homeOrderState:)/g,m=>m+"...require('./merchant-disclosure').data,");
  source=once(source,/\bonShow\(\)\s*\{/g,m=>"...require('./merchant-disclosure').methods,\n "+m+'this.resumeDisclosure();');
  source=once(source,/\bonHide\(\)\s*\{/g,m=>m+'this.hideDisclosure();');
  for(const p of [/\bonUnload\(\)\s*\{/g,/\bcustomerSessionRevoked\([^)]*\)\s*\{/g,/\bchooseWorkspace\(e\)\{if\([^;]*?\)return;/g,
                  /\basync connect\(options=\{\}\)\{if\(this\.data\.pending\)return;/g,/\bback\(\)\s*\{/g]){
    source=once(source,p,m=>m+'this._savedDisclosure=null;this.clearDisclosure();');
  }
  source=once(source,/\{settings:r\}\)\}\);/g,m=>m+"if(view==='settings')this.reloadDisclosure();");
  source=once(source,/\beditProfile\(\)\s*\{/g,m=>m+'if(this.data.disclosureBusy)return;');
  source=once(source,/\bbackSettings\(\)\{if\(this\.data\.pending\)return;this\.setData\([^;]+\);/g,
    m=>m+"if(this.data.view==='settings'&&!this._disclosure)this.reloadDisclosure();");
  source=once(source,/\bthis\.setData\(\{view:'settings',settings,editor:null,status:'[^']*'\}\);/g,
    m=>m+"if(this.current()&&!this._disclosure)this.reloadDisclosure();");
  template=once(template,/<button\b[^>]*bindtap="editProfile"[^>]*>[^<]*<\/button>/g,m=>m+markup);
  new vm.Script(session);
  new vm.Script(source);
  return {source,template,css:css+'\n'+styles+'\n',session};
}
function load(root) {
  const files={source:'pages/merchant/index.js',template:'pages/merchant/index.wxml',css:'pages/merchant/index.wxss',session:'session.js'};
  return {files,input:Object.fromEntries(Object.entries(files).map(([key,name])=>[key,fs.readFileSync(path.join(root,name),'utf8')]))};
}
if (require.main===module) {
  const [, ,root,mode]=process.argv;
  if (!root || !['--check','--apply'].includes(mode)) throw Error('请指定隔离副本目录、--check 或 --apply');
  const {input,files}=load(root);
  const output=adapt(input);
  if (mode==='--apply') {
    for (const target of ['disclosure-contract.js','pages/merchant/merchant-disclosure.js']) {
      fs.copyFileSync(path.join(__dirname,path.basename(target)),path.join(root,target),fs.constants.COPYFILE_EXCL);
    }
    for (const key of Object.keys(files)) fs.writeFileSync(path.join(root,files[key]),output[key]);
  }
  console.log('F_MERCHANT_DISCLOSURE_OK',mode);
}
module.exports={adapt,load};
