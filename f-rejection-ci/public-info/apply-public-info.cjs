'use strict';
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function once(source, pattern, fn, name) {
  if ([...source.matchAll(pattern)].length !== 1) throw Error('检查唯一锚点 ' + name);
  return source.replace(pattern,fn);
}

const markup = [
  '<view wx:if="{{selectedRecommendation.public_info}}">',
  '  <text wx:if="{{selectedRecommendation.public_info.business_hours}}" class="description">营业时间　{{selectedRecommendation.public_info.business_hours}}</text>',
  '  <text wx:if="{{selectedRecommendation.public_info.address}}" class="description">地址　{{selectedRecommendation.public_info.address}}</text>',
  '  <button wx:if="{{selectedRecommendation.public_info.phone}}" class="text-link" bindtap="callPublicStore">致电 {{selectedRecommendation.public_info.phone}}</button>',
  '  <button wx:if="{{selectedRecommendation.public_info.canNavigate}}" class="text-link" bindtap="navigatePublicStore">地图导航</button>',
  '</view>',
].join('\n');

function adapt(source, template) {
  if (source.includes('./public-store-info') || template.includes('selectedRecommendation.public_info')) {
    throw Error('公开资料已适配');
  }
  for (const name of ['customerReadDenied','customerReadCurrent','validPublicStore','_detailRequest']) {
    if (!source.includes(name)) throw Error('缺少原详情权限判断 ' + name);
  }
  // Reuse the precise params of the host, including its own demo/media split.
  let params;
  source = once(source,/(?:const|let)\s+r\s*=\s*await\s+[^;\n]*?request\.session\.customer\(\s*['"]store['"]\s*,\s*([^;\n]+?\})\s*\)\s*\)?\s*;/g,
    (match, args) => {
      params=args;
      if (!/\bid\b/.test(params) || !/^\s*(?:entryView\s*===|id\.startsWith\(|\{)/.test(params)) throw Error('未知详情参数');
      return match.replace(/\bawait\s+/,'this.reviewedStoreDetail(await ').replace(/;$/,',request);');
    },'读取门店');
  source = once(source,/\bawait\s+request\.session\.customer\(\s*['"]directory['"]\s*,\s*params\s*\)/g,
    match=>'this.directorySummaries('+match+')','目录摘要');
  source = once(source,/\basync openRecommendation\s*\(e(?:,\s*verifiedHomeRecord)?\)/g,
    match=>"...require('./public-store-info').methods,\n  publicStoreParams(id){return "+params+";},\n  "+match,'打开详情');
  source = once(source,/\bonShow\(\)\s*\{/g,match=>match+'this.showPublicStoreInfo();','回访');
  if (/\bonHide\(\)\s*\{/.test(source)) {
    source = once(source,/\bonHide\(\)\s*\{/g,match=>match+'this.hidePublicStoreInfo();','隐藏');
  } else {
    source = source.replace(/\bonShow\(\)\s*\{/,match=>'onHide(){this.hidePublicStoreInfo();},\n  '+match);
  }
  source = once(source,/\bonUnload\(\)\s*\{/g,match=>match+'this.hidePublicStoreInfo();','离开');
  template = once(template,/<text\b[^>]*>\s*\{\{selectedRecommendation\.description([^<>]*?)\}\}\s*<\/text>/g,
    match=>match.replace('selectedRecommendation.description','(selectedRecommendation.public_info&&selectedRecommendation.public_info.description)||selectedRecommendation.description')+markup,
    '门店原介绍');
  new vm.Script(source);
  return {source,template};
}

if (require.main === module) {
  const [, ,root,mode] = process.argv;
  if (!root || !['--check','--apply'].includes(mode)) throw Error('请指定小程序隔离副本路径、--check 或 --apply');
  const dir = path.join(path.resolve(root),'pages','checkout');
  const js = ['page.js','index.js'].map(name=>path.join(dir,name))
    .find(file=>fs.existsSync(file) && fs.readFileSync(file,'utf8').includes('async openRecommendation'));
  const ui = path.join(dir,'index.wxml');
  if (!js) throw Error('缺少门店详情入口');
  const output = adapt(fs.readFileSync(js,'utf8'),fs.readFileSync(ui,'utf8'));
  if (mode === '--apply') {
    fs.copyFileSync(path.join(__dirname,'public-store-info.js'),path.join(dir,'public-store-info.js'),fs.constants.COPYFILE_EXCL);
    fs.writeFileSync(js,output.source);
    fs.writeFileSync(ui,output.template);
  }
  console.log('F_PUBLIC_INFO_ADAPTER_OK', mode);
}
module.exports = {adapt};
