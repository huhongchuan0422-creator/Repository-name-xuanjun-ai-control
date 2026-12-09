#!/usr/bin/env python3
"""Stage one exact F revision after the original V1 60/60 verifier. No network."""
import hashlib,json,os,pathlib,re,stat,sys,zipfile
ARCH="738aa53ec26452eda3c38c1ce9b124fb55a9b1ea9f8ff3a5e3e4d2256b1d3b70"
MAN="6fb38202fef87c4681bc8770a29cf984ef96349f744351a8d0168f0254046da1"
FILE="pages/profile/index.js"
BEFORE="54123ae6dc27a9f6d4a83de60d28a040f6c67d6819b5f2ff2cb426d1ba8d0128"
AFTER="d2d1f4a7d7ad48202a4785d179d9111df323fe2cff740f17bc8ba10581c1fe5c"
VERSION="0.13.8"
MERCHANT="pages/merchant-join/index.js"
MERCHANT_BEFORE="11e0d7b276fda5d0f31cdf21269d7a856310abb7ce25f8b07c79900b8d9037d2"
MERCHANT_AFTER="01e0e5e32a9114a6261e0d1a3a683ac4a928e413116e284f5cc595bc3b58722f"
SESSION="session.js"
SESSION_BEFORE="593a4f60a2d06c957d97979a9d633529ef2ccfb4feee4d61dd2eb982126d14c6"
SESSION_AFTER="d00385e13b05bd5f04384cb60f47a39821e176c1acb7eb4d013556287146ff3c"
GUIDE="pages/merchant-join/index.wxml"
GUIDE_BEFORE="2938c2913219c634541bca01927eb1d35da99ce32ade8a84cfc87c35071b49f6"
GUIDE_AFTER="04c00380c253924838323da3a57372eb219e347596b876c3ad7f403fd475730b"
sha=lambda b:hashlib.sha256(b).hexdigest()
def ensure(ok, why):
    if not ok:raise ValueError(why)
def read_regular(p):
    ensure(stat.S_ISREG(p.lstat().st_mode),'NOT_REGULAR_FILE')
    return p.read_bytes()
def verify_tree(root, expected):
    actual={}
    for p in root.rglob('*'):
        mode=p.lstat().st_mode
        ensure(stat.S_ISDIR(mode) or stat.S_ISREG(mode),'UNEXPECTED_TYPE')
        if stat.S_ISREG(mode):
            actual[p.relative_to(root).as_posix()]=sha(p.read_bytes())
    ensure(actual==expected,'EXACT_TREE_MISMATCH')
def amend(root,files,candidate):
    ensure(len(files)==60 and files.get(FILE)==BEFORE,'BASELINE_PIN_MISMATCH')
    verify_tree(root,files)
    data=read_regular(candidate)
    ensure(sha(data)==AFTER,'AMENDMENT_PIN_MISMATCH')
    target=root/FILE
    temp=target.with_name(target.name+'.f0138.tmp')
    with temp.open('xb') as f:f.write(data)
    os.replace(temp,target)
    merchant=root/MERCHANT
    source=read_regular(merchant)
    ensure(files.get(MERCHANT)==MERCHANT_BEFORE and sha(source)==MERCHANT_BEFORE,'MERCHANT_BASELINE_MISMATCH')
    start=source.index(b'  const pick=()=>this.plannedUploadedReviewMaterials(sides);\n')
    stop=source.index(b'   const remaining=pick();\n',start)+len(b'   const remaining=pick();\n')
    fragment=source[start:stop]
    for anchor,insert,before_anchor in ((b"  const pick=()=>this.plannedUploadedReviewMaterials(sides);\n",b"  const validate=()=>form.reviewMaterialPlan(this.data.reviewGroups||[],this.data.application,sides);\n",False),(b"  this.reviewMaterialStage=null;\n",b"  validate();\n",False),(b"   const remaining=pick();\n",b"   validate();\n",True)):
        ensure(fragment.count(anchor)==1,'MERCHANT_AMENDMENT_ANCHOR_MISMATCH')
        fragment=fragment.replace(anchor,insert+anchor if before_anchor else anchor+insert,1)
    revised=source[:start]+fragment+source[stop:]
    ensure(sha(revised)=='527ce2a8f35f24c426e0128f043d79b8ec26866381b0710ef540b59fe5a7c3fd','MERCHANT_0132_PREIMAGE_MISMATCH')
    replacements=[["    this.setData({uploadFeedback:photoOverlay(),status:'照片已保存到原申请',application:result,materialPreviews:{...this.data.materialPreviews,[kind]:path}});\n","    this.setData({uploadFeedback:photoOverlay(),status:'照片已保存到原申请',application:result,materialPreviews:{...this.data.materialPreviews,[kind]:path}});\n    this.materialPreviewRestore=this.restoreUploadedMaterialPreviews(kind);\n"],["    this.setData({uploadFeedback:null,status:'营业执照照片已保存到原申请',application:savedApplication,materialPreviews:{...this.data.materialPreviews,[kind]:path}});\n","    this.setData({uploadFeedback:null,status:'营业执照照片已保存到原申请',application:savedApplication,materialPreviews:{...this.data.materialPreviews,[kind]:path}});\n    this.materialPreviewRestore=this.restoreUploadedMaterialPreviews(kind);\n"],["}});if(!binding.current())return;if((bankOcrKind||ocrKind))await this.recognizeCurrentDocument","}});\n   this.materialPreviewRestore=this.restoreUploadedMaterialPreviews(kind);\n   if(!binding.current())return;if((bankOcrKind||ocrKind))await this.recognizeCurrentDocument"],[" async restoreUploadedMaterialPreviews(){"," async restoreUploadedMaterialPreviews(freshKind){"],["   if(!current()){clearRevoked();return;}if(!app.materials||!app.materials[kind])continue;\n","   if(!current()){clearRevoked();return;}\n   if(!app.materials||!app.materials[kind]||kind===freshKind&&this.data.materialPreviews[kind])continue;\n"]]
    for previous,new in replacements:
        previous,new=previous.encode(),new.encode()
        ensure(revised.count(previous)==1,'MERCHANT_PREVIEW_AMENDMENT_ANCHOR_MISMATCH')
        revised=revised.replace(previous,new,1)
    ensure(sha(revised)=='8aa931735f487fce14fa54ad03dd726637dfde8a94b5ea5f411ce8d3f0534880','MERCHANT_0133_PREIMAGE_MISMATCH')
    for previous,new in [["this.cancelReuse();this.refresh();if(previous&&previous.application===app.application","this.cancelReuse();this.refresh();this.materialPreviewRestore=this.restoreUploadedMaterialPreviews();if(previous&&previous.application===app.application"],["this.queueUploadedOcrRestore();this.materialPreviewRestore=this.restoreUploadedMaterialPreviews();this.scheduleProviderPoll();","this.queueUploadedOcrRestore();this.scheduleProviderPoll();"],["    }else if(status.state!=='NOT_STARTED')fail('营业执照媒体回执仍待核实；未重复发送或提交。');","    }else if(status.state==='PENDING_OR_UNKNOWN'){\n     if(typeof wx.showModal!=='function')fail('营业执照媒体回执仍待核实；未重复发送或提交。');\n     const foreground=this.providerForeground,providerVersion=this.version;\n     const confirmed=await new Promise(resolve=>wx.showModal({title:'重新发送营业执照？',\n      content:'上一次发送没有收到回执。确认后将从原草稿发送这份营业执照一次，成功后继续本次提交。',\n      confirmText:'确认发送',cancelText:'先不发送',success:result=>resolve(result.confirm===true),fail:()=>resolve(false)}));\n     if(!current())return;\n     if(!confirmed)fail('已取消发送营业执照，原草稿已保留。');\n     if(this.ocrHidden||this.providerForeground!==foreground||this.version!==providerVersion||\n        this.data.application.revision!==revision||JSON.stringify(this.data.application.materials[kind])!==sources[kind])\n      fail('原申请或版本已变化；未发送本材料。');\n     validate();\n    }else if(status.state==='UPLOADING')fail('营业执照正在发送，请等待本次回执。');\n    else if(status.state!=='NOT_STARTED')fail('营业执照媒体回执仍待核实；未重复发送或提交。');"]]:
        previous,new=previous.encode(),new.encode()
        ensure(revised.count(previous)==1,'F0138_AMENDMENT_ANCHOR_MISMATCH')
        revised=revised.replace(previous,new,1)
    ensure(sha(revised)=='bb0e71d1af464b44d7e27584753c99c7830c4340e4da3c85fe9bd47d97191708','MERCHANT_0134_PREIMAGE_MISMATCH')
    for previous,new in [["   const expectedSource=result.source_sha256;\n","   const expectedSource=result.source_sha256;\n   const startedAt=Date.now();let shownWait=0;\n"],["   while(result.state==='UPLOADING'){\n    if(!active())throw unknown();\n","   while(result.state==='UPLOADING'){\n    if(!active())throw unknown();\n    const elapsed=Math.floor((Date.now()-startedAt)/1000);\n    const stage=this.reviewMaterialStage;\n    if(stage&&elapsed>=shownWait+15){\n     shownWait=elapsed;\n     this.setData({status:'正在关联'+stage.material+'（'+stage.count+'）：已等待微信媒体回执 '+elapsed+' 秒，尚未提交微信审核。请勿重复提交。'});\n    }\n"],["['business_license','identity_front','identity_back','bank_card','settlement_proof']","['business_license','identity_front','identity_back','storefront_photo','interior_photo','bank_card','settlement_proof']"]]:
        previous,new=previous.encode(),new.encode()
        ensure(revised.count(previous)==1,'F0138_PHOTO_AMENDMENT_ANCHOR_MISMATCH')
        revised=revised.replace(previous,new,1)
    ensure(sha(revised)==MERCHANT_AFTER,'MERCHANT_AMENDMENT_PIN_MISMATCH')
    temp=merchant.with_name(merchant.name+'.f0138.tmp')
    with temp.open('xb') as f:f.write(revised)
    os.replace(temp,merchant)
    session=root/SESSION
    source=read_regular(session)
    ensure(files.get(SESSION)==SESSION_BEFORE and sha(source)==SESSION_BEFORE,'SESSION_PREIMAGE_MISMATCH')
    for previous,new in [["data.params.operation==='direct_ocr_sign'?30000:path","data.params.operation==='direct_ocr_sign'?30000:path==='/mini/merchant'&&data.operation==='onboarding'&&data.params?.operation==='material_preview'?20000:path"]]:
        previous,new=previous.encode(),new.encode()
        ensure(source.count(previous)==1,'F0138_AMENDMENT_ANCHOR_MISMATCH')
        source=source.replace(previous,new,1)
    ensure(sha(source)=='b36a9f35ea1cf7bce3ae3b479823f1903ae3adbf1176cb75b3adbc1117580c42','SESSION_0135_PREIMAGE_MISMATCH')
    previous,new=["data.params?.operation==='material_preview'?20000","['material_preview','wechat_owner_sign_qr'].includes(data.params?.operation)?20000"]
    previous,new=previous.encode(),new.encode()
    ensure(source.count(previous)==1,'F0138_QR_TIMEOUT_ANCHOR_MISMATCH')
    source=source.replace(previous,new,1)
    ensure(sha(source)==SESSION_AFTER,'SESSION_AMENDMENT_PIN_MISMATCH')
    temp=session.with_name(session.name+'.f0138.tmp')
    with temp.open('xb') as f:f.write(source)
    os.replace(temp,session)
    guide=root/GUIDE
    source=read_regular(guide)
    ensure(files.get(GUIDE)==GUIDE_BEFORE and sha(source)==GUIDE_BEFORE,'GUIDE_PREIMAGE_MISMATCH')
    previous,new=["<block wx:if=\"{{wechatReviewState==='SUBMITTED_TO_PROVIDER' && wechatState==='APPLYMENT_STATE_TO_BE_SIGNED'}}\">","<block wx:if=\"{{wechatReviewState==='SUBMITTED_TO_PROVIDER'}}\"><text wx:if=\"{{wechatState==='APPLYMENT_STATE_TO_BE_SIGNED'}}\" class=\"hint\">请申请单上的超级管理员本人用微信操作。点「去签约」后长按识别二维码，按微信提示完成核验和签约。</text><text wx:elif=\"{{wechatState==='APPLYMENT_STATE_TO_BE_CONFIRMED'}}\" class=\"hint\">当前待账户验证。请申请单超级管理员按微信支付商家助手的消息办理，完成后刷新此处。</text><text wx:elif=\"{{wechatState==='NOT_SUBMITTED'||wechatState==='NOT_VERIFIED'||wechatState==='APPLYMENT_STATE_AUDITING'}}\" class=\"hint\">申请已受理。请申请单超级管理员留意微信支付商家助手消息，也可在这里刷新进度。</text><button class=\"text-link\" wx:if=\"{{wechatState!=='APPLYMENT_STATE_FINISHED'}}\" bindtap=\"refreshApplication\" disabled=\"{{pending||!authenticated||!application}}\">刷新微信进度</button></block><block wx:if=\"{{wechatReviewState==='SUBMITTED_TO_PROVIDER' && wechatState==='APPLYMENT_STATE_TO_BE_SIGNED'}}\">"]
    previous,new=previous.encode(),new.encode()
    ensure(source.count(previous)==1,'GUIDE_ANCHOR_MISMATCH')
    source=source.replace(previous,new,1)
    ensure(sha(source)=='d1686f8abbfefbb41115eb068f4abe2c4c5afcfebce2b1c5f5c4a6fe2aa5c0b2','GUIDE_0136_PREIMAGE_MISMATCH')
    for previous,new in [["<text wx:if=\"{{wechatState==='APPLYMENT_STATE_TO_BE_SIGNED'}}\" class=\"hint\">","<text wx:if=\"{{wechatState==='APPLYMENT_STATE_TO_BE_SIGNED'&&!signQrImage}}\" class=\"hint\">"],["<button class=\"primary\" bindtap=\"showSigningQr\" disabled=\"{{pending||!ready||!application||signQrPending}}\" loading=\"{{signQrPending}}\">去签约</button>","<button wx:if=\"{{!signQrImage}}\" class=\"primary\" bindtap=\"showSigningQr\" disabled=\"{{pending||!ready||!application||signQrPending}}\" loading=\"{{signQrPending}}\">去签约</button><view wx:else class=\"status-notice submit-feedback\" aria-live=\"polite\"><text>长按识别二维码去签约</text></view>"],["<text wx:if=\"{{signQrStatus}}\" class=\"hint\">","<text wx:if=\"{{signQrStatus&&!signQrImage}}\" class=\"hint\">"]]:
        previous,new=previous.encode(),new.encode()
        ensure(source.count(previous)==1,'F0138_SIGN_QR_UI_ANCHOR_MISMATCH')
        source=source.replace(previous,new,1)
    ensure(sha(source)==GUIDE_AFTER,'GUIDE_AMENDMENT_PIN_MISMATCH')
    temp=guide.with_name(guide.name+'.f0138.tmp')
    with temp.open('xb') as f:f.write(source)
    os.replace(temp,guide)
    collection='f-collection-code.js'
    collection_before='48f56631b63f2975add5725d11c693de3cfd200b37bb3f935dad55eba74b4b93'
    collection_after='03dff736ef2b422005e88857fabc5be91950c5fa3b3b3edbbac684b33cb92cee'
    collection_path=root/collection
    ensure(files.get(collection)==collection_before and sha(read_regular(collection_path))==collection_before,'COLLECTION_PREIMAGE_MISMATCH')
    collection_data="'use strict';\n\nconst F_CASHIER_ENTRY = 'https://uk.wenwenwenyiyiyi.work/community-f-0130/go/';\n\nfunction matchesCollectionEntry(packet, scene) {\n  if (packet.kind === 'RELEASE_MINI_COLLECTION_CODE') {\n    return packet.page === 'pages/checkout/index' &&\n      !Object.prototype.hasOwnProperty.call(packet, 'fixed_url') &&\n      !Object.prototype.hasOwnProperty.call(packet, 'locator');\n  }\n  return packet.kind === 'SELF_HOSTED_CASHIER_ENTRY_QR' && /^wxn_[a-f0-9]{28}$/.test(scene) &&\n    typeof packet.locator === 'string' && /^fx[a-f0-9]{24}$/.test(packet.locator) &&\n    packet.fixed_url === F_CASHIER_ENTRY + packet.locator && packet.mime === 'image/png' &&\n    packet.approval_verified === true && packet.payable === false && packet.payment_product_admitted === false;\n}\n\n// Workbench only. The authorized merchant() adapter owns the session and\n// workspace. The response does not itself grant access or confirm payment.\nasync function readOwnCollectionCode({ merchant, readContext, verifyBytes }) {\n  const context = readContext();\n  if (!context || !context.scene || !context.workspace) return { state: 'UNBOUND' };\n  let packet;\n  try {\n    packet = await merchant(context.scene, 'collection_code', { workspace: context.workspace });\n  } catch (_) { return { state: 'UNBOUND' }; }\n  if (readContext() !== context || !packet || packet.scene !== context.scene ||\n      packet.payment_completed !== false || !matchesCollectionEntry(packet, context.scene) ||\n      !['image/png', 'image/jpeg'].includes(packet.mime) ||\n      typeof packet.sha256 !== 'string' || !/^[0-9a-f]{64}$/.test(packet.sha256) ||\n      typeof packet.content_base64 !== 'string' || packet.content_base64.length < 44 ||\n      packet.content_base64.length > 1333336 || packet.content_base64.length % 4 !== 0 ||\n      !/^[A-Za-z0-9+/]+={0,2}$/.test(packet.content_base64) ||\n      !(packet.mime === 'image/png' ? packet.content_base64.startsWith('iVBORw0KGgo') :\n                                    packet.content_base64.startsWith('/9j/')) ||\n      typeof verifyBytes !== 'function') return { state: 'UNBOUND' };\n  try {\n    if (await verifyBytes(packet.content_base64, packet.sha256, packet.mime) !== true ||\n        readContext() !== context) return { state: 'UNBOUND' };\n  } catch (_) { return { state: 'UNBOUND' }; }\n  return { state: 'VERIFIED_COLLECTION_ENTRY_NOT_RECEIPT', image: packet.content_base64, mime: packet.mime };\n}\n\nmodule.exports = { readOwnCollectionCode };\n".encode()
    ensure(sha(collection_data)==collection_after,'COLLECTION_AMENDMENT_PIN_MISMATCH')
    temp=collection_path.with_name(collection_path.name+'.f0138.tmp')
    with temp.open('xb') as out:out.write(collection_data)
    os.replace(temp,collection_path)
    expected={**files,FILE:AFTER,MERCHANT:MERCHANT_AFTER,SESSION:SESSION_AFTER,GUIDE:GUIDE_AFTER,collection:collection_after}
    verify_tree(root,expected)
    return expected
def main():
    zpath,root,candidate=map(pathlib.Path,sys.argv[1:])
    ensure(sha(read_regular(zpath))==ARCH,'ORIGINAL_ARCHIVE_MISMATCH')
    with zipfile.ZipFile(zpath) as z:
        names=[i for i in z.namelist() if i.rsplit('/',1)[-1]=='F-PREPARED-MANIFEST.json']
        ensure(len(names)==1,'ORIGINAL_MANIFEST_COUNT')
        manifest=z.read(names[0]);ensure(sha(manifest)==MAN,'ORIGINAL_MANIFEST_MISMATCH')
        files=json.loads(manifest)['files']
    ensure(all(not name.startswith('/') and '..' not in name.split('/') and re.fullmatch('[0-9a-f]{64}',digest) for name,digest in files.items()),'UNSAFE_MANIFEST')
    expected=amend(root,files,candidate)
    digest=sha(json.dumps(expected,sort_keys=True,separators=(',',':')).encode())
    if os.getenv('F0138_PREPARED_MAP'):
        with pathlib.Path(os.environ['F0138_PREPARED_MAP']).open('x') as out:out.write(json.dumps(expected,sort_keys=True,separators=(',',':')))
    print(json.dumps(dict(status='F0138_VERIFIED_ONLY',version=VERSION,base_archive_sha256=ARCH,source_count=60,changed=[FILE,MERCHANT,SESSION,GUIDE,'f-collection-code.js'],prepared_tree_sha256=digest,network_calls=0,upload_allowed=False,run_id=os.getenv('GITHUB_RUN_ID'))))
if __name__=='__main__':main()
