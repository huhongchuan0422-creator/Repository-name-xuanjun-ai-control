const $=s=>document.querySelector(s);
function sourceTab(name){for(const b of document.querySelectorAll('[data-source-tab]'))b.setAttribute('aria-selected',String(b.dataset.sourceTab===name));$('#source-local').hidden=name!=='local';$('#source-link-panel').hidden=name!=='link';$('#source-search-panel').hidden=name!=='search';$('#online-source-options').hidden=name==='local';}
function useTab(name){for(const b of document.querySelectorAll('[data-use-tab]'))b.setAttribute('aria-selected',String(b.dataset.useTab===name));for(const id of ['materials','people','learning'])$('#use-'+id).hidden=id!==name;}
for(const b of document.querySelectorAll('[data-source-tab]'))b.onclick=()=>sourceTab(b.dataset.sourceTab);
for(const b of document.querySelectorAll('[data-use-tab]'))b.onclick=()=>useTab(b.dataset.useTab);
sourceTab('local');useTab('materials');
new MutationObserver(()=>{$('#role-feedback').textContent=$('#person-status').textContent.startsWith('{')?'已完成，可到下方預覽。':'這一步尚未完成，原資料保留；詳情見驗收資訊。';}).observe($('#person-status'),{childList:true,characterData:true,subtree:true});
new MutationObserver(()=>{const s=$('#learning-status').textContent;$('#learning-feedback').textContent=s.startsWith('已另存')?'已另存新版本，父版保留。':s.startsWith('已讀回')?'已讀回所選版本。':s.startsWith('已實際渲染')?'已完成，可到下方預覽。':'這一步尚未完成，原資料保留；詳情見驗收資訊。';}).observe($('#learning-status'),{childList:true,characterData:true,subtree:true});
window.BCompactUIReady=true;
