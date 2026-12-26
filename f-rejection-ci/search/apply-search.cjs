'use strict';

// Apply only to an isolated F mini-program tree with the verified directory entry points.
const fs = require('node:fs');
const path = require('node:path');
const snippets = require('node:child_process');

function replaceOnce(source, pattern, replacement, name) {
  const matches = [...source.matchAll(pattern)];
  if (matches.length !== 1) throw Error('商家搜索适配锚点不唯一：' + name);
  return source.replace(pattern, replacement);
}

const markup = `<view class="card">
  <input aria-label="搜索商家" value="{{merchantSearchInput}}" maxlength="40" placeholder="店名、分类或介绍" confirm-type="search" bindinput="setMerchantSearchInput" bindconfirm="submitMerchantSearch"/>
  <button bindtap="submitMerchantSearch" disabled="{{merchantSearchState==='LOADING'}}">搜索店铺</button>
  <button wx:if="{{merchantSearchState||merchantSearchInput}}" bindtap="cancelMerchantSearch">{{merchantSearchState==='LOADING'?'取消搜索':'清除搜索'}}</button>
  <text wx:if="{{merchantSearchState==='LOADING'}}">正在搜索有权查看的店铺…</text>
  <text wx:elif="{{merchantSearchState==='INVALID'}}">请输入 1 至 40 字。</text>
  <text wx:elif="{{merchantSearchState==='SIGNED_OUT'}}">请登录后搜索店铺。</text>
  <text wx:elif="{{merchantSearchState==='FAILED'}}">搜索暂未完成，请重试。</text>
  <view wx:elif="{{merchantSearchState==='READY'}}">
    <text wx:if="{{merchantSearchMore}}">显示本批结果，后面还有店铺可查。</text>
    <text wx:elif="{{merchantSearchLimited}}">已达到查询上限，请缩小分类或调整关键词。</text>
    <text wx:if="{{!merchantSearchRows.length}}">{{merchantSearchLimited?'本批没有匹配店铺。':'本批没有更多匹配店铺。'}}</text>
    <button wx:for="{{merchantSearchRows}}" wx:key="id" data-id="{{item.id}}" bindtap="openRecommendation">{{item.name}}{{item.category_name?' · '+item.category_name:''}}</button>
  </view>
  <button wx:if="{{merchantSearchMore}}" bindtap="continueMerchantSearch" disabled="{{merchantSearchState==='LOADING'}}">继续搜索</button>
</view>`;

function adapt(source, template) {
  for (const method of ['customerReadToken', 'customerReadCurrent', 'customerReadDenied', 'validPublicStore', 'directoryVisible']) {
    if (!new RegExp(method + '\\s*\\(').test(source)) throw Error('缺少原目录方法：' + method);
  }
  if (source.includes('./search-page-methods')) throw Error('已适配，无需重复应用');
  source = replaceOnce(source, /\bdata\s*:\s*\{(?=\s*nativeCollectionEntry)/g,
    match => match + "...require('./search-page-methods').data,", '页面数据');
  source = replaceOnce(source, /\bopenRecommendation\s*\(e(?:,verifiedHomeRecord)?\)\s*\{\s*const id=e&&e\.currentTarget\.dataset\.id,listed=(?:verifiedHomeRecord\|\|)?this\.data\.directory\.find\(r=>r\.id===id\)/g,
    match => match + '||this.findMerchantSearchRow(id)', '详情入口');
  source = replaceOnce(source, /\basync openRecommendation\s*\(e(?:,verifiedHomeRecord)?\)/g,
    match => "...require('./search-page-methods').methods,\n  " + match, '页面方法');
  source = replaceOnce(source, /\bchooseCategory\(e\)\{\s*const id=e\.currentTarget\.dataset\.id;\s*if\(id!==''&&!this\.data\.categories\.some\(c=>c\.id===id\)\)return;/g,
    match => match + 'this.cancelMerchantSearch();', '切换分类');
  source = replaceOnce(source, /^[ \t]*customerSessionRevoked\([^\n]*\)\s*\{/gm,
    match => match + 'this.cancelMerchantSearch();', '会话撤销');
  source = replaceOnce(source, /\bonShow\(\)\s*\{/g,
    match => match + 'this.clearOutdatedMerchantSearch();', '页面回访');
  source = replaceOnce(source, /\bonUnload\(\)\s*\{/g,
    match => match + 'this.cancelMerchantSearch();', '卸载页面');
  template = replaceOnce(template, /<scroll-view\b[^>]*\bclass="industry-tabs"[^>]*>[\s\S]*?<\/scroll-view>/g,
    match => match + markup, '分类条后搜索表单');
  const check = snippets.spawnSync(process.execPath, ['--check', '-'], {input: source, encoding: 'utf8'});
  if (check.status !== 0) throw Error(check.stderr || '页面语法检查失败');
  return {source, template};
}

if (require.main === module) {
  const input = process.argv[2];
  if (!input) throw Error('用法：node apply-search.cjs <隔离的小程序目录> [--check]');
  const folder = path.join(path.resolve(input), 'pages', 'checkout');
  const candidates = ['page.js', 'index.js'].map(name => path.join(folder, name));
  const file = candidates.find(candidate => fs.existsSync(candidate) &&
    fs.readFileSync(candidate, 'utf8').includes('customerReadToken('));
  if (!file) throw Error('未找到原 checkout 实现');
  const templatePath = path.join(folder, 'index.wxml');
  const result = adapt(fs.readFileSync(file, 'utf8'), fs.readFileSync(templatePath, 'utf8'));
  if (process.argv.includes('--check')) {
    process.stdout.write('适配检查通过：' + path.basename(file) + '，未写文件\n');
  } else {
    for (const name of ['directory-search.js', 'search-page-methods.js']) {
      fs.copyFileSync(path.join(__dirname, name), path.join(folder, name), fs.constants.COPYFILE_EXCL);
    }
    fs.writeFileSync(file, result.source);
    fs.writeFileSync(templatePath, result.template);
    process.stdout.write('商家搜索补丁已应用到隔离目录\n');
  }
}
module.exports = {adapt};
