(function (root) {
  'use strict';
  const fail = (code, message) => Object.assign(new Error(message), {code});
  class DraftSession {
    static parseReferenceVideoLink(input){
     const text=String(input).replace(/(?:&#x20;|&#32;|&nbsp;)/gi,' ').replace(/\\(?=[:/])/g,'').trim();
     const match=text.match(/https?:\/\/[^\s<>"'，。；！？）】]+/i);
     const bare=text.match(/(?:^|\s)((?:[a-z0-9-]+\.)+[a-z]{2,}(?:[/:?#][^\s<>"'，。；！？）】]*)?)(?=\s|$)/i);
     const link=(match?.[0]??(bare?'https://'+bare[1]:'')).replace(/[),.;]+$/,'');
     let url;
     try{url=new URL(link);}catch{throw new Error('请粘贴视频链接或含链接的分享文案。');}
     if(!['http:','https:'].includes(url.protocol)||url.username||url.password)
      throw new Error('请输入不含登录信息的网页视频链接。');
     return url;
    }
    constructor(store, domain, sceneEdits) {
      this.store = store; this.domain = domain; this.sceneEdits = sceneEdits;
      this.workspace = null; this.queue = Promise.resolve(); this.stagedFiles = new WeakMap();
    }
    async open() {
      await this.store.open();
      const saved = await this.store.load();
      this.workspace = this.domain.upgradeWorkspace(saved);
      return this.workspace;
    }
    get active() { return this.workspace?.projects.find(p => p.id === this.workspace.activeProjectId) || null; }
    project(workspace, id) {
      const project = workspace.projects.find(p => p.id === id);
      if (!project) throw fail('PROJECT_NOT_FOUND', '原项目已不存在，未把修改应用到其他项目');
      return project;
    }
    transact(action) {
      const run = async () => {
        if (!this.workspace) throw fail('WORKSPACE_NOT_READY', '本地工作区尚未打开，未保存');
        const next = structuredClone(this.workspace);
        const result = await action(next);
        next.lastSavedAt = this.domain.now();
        const revision = await this.store.save(next);
        next._localRevision = revision;
        this.workspace = next;
        return result;
      };
      const pending = this.queue.then(run);
      this.queue = pending.catch(() => {});
      return pending;
    }
    select(projectId) {
      return this.transact(workspace => {
        if (projectId !== null) this.project(workspace, projectId);
        workspace.activeProjectId = projectId;
      });
    }
    create(title, goal, platforms, referenceText = '') {
      return this.transact(workspace => {
        const project = this.domain.createProject(title, goal);
        project.platforms = [...new Set(platforms.map(p => p.trim()).filter(Boolean))];
        if (referenceText) project.references.push(this.makeReferenceLink(referenceText));
        project.scriptText = ''; project.scriptSnapshots = [];
        workspace.projects.push(project); workspace.activeProjectId = project.id;
        return project.id;
      });
    }
    mutate(projectId, action) {
      return this.transact(async workspace => {
        const project = this.project(workspace, projectId);
        const result = await action(project);
        project.updatedAt = this.domain.now();
        return result;
      });
    }
    makeReferenceLink(text, note = '') {
      const link = DraftSession.parseReferenceVideoLink(text);
      const url = this.domain.validateReferenceLink(link.href);
      return {id:this.domain.id('ref'), kind:'link', name:url, url, note, originalText:text, createdAt:this.domain.now(), status:'local_draft'};
    }
    async addLink(projectId, text, note = '') {
      return this.mutate(projectId, project => {
        const row = this.makeReferenceLink(text, note);
        project.references.push(row); return row.id;
      });
    }
    async stageFile(projectId, file) {
      if (!(file instanceof Blob)) throw fail('LOCAL_FILE_REQUIRED', '请选择实际本地文件，参考文件不包含可保存的字节');
      if (file.size === 0) throw fail('LOCAL_FILE_EMPTY', '这个文件没有内容，请选择可读取的原文件');
      let records = this.stagedFiles.get(file);
      if (!records) { records = new Map(); this.stagedFiles.set(file, records); }
      let id = records.get(projectId);
      if (!id) {
        id = this.domain.id('file');
        await this.store.putFile(id, file);
        records.set(projectId, id);
      }
      return {fileId:id, fileName:file.name || '素材', sizeBytes:file.size, mimeType:file.type || '', lastModified:file.lastModified ?? null};
    }
    addReferenceFile(projectId, file, note = '', source = null) {
      return this.mutate(projectId, async project => {
        let provenance;
        if(source){
          const channel=String(source.channel??'').trim();
          const linked=source.referenceId?project.references.find(row=>row.id===source.referenceId&&row.kind==='link'):null;
          if(source.referenceId&&!linked)throw fail('REFERENCE_SOURCE_INVALID','原作品链接不在当前项目');
          const link=String(linked?.url??source.link??'').trim();
          if(!channel||channel.length>64||link.length>1500)throw fail('REFERENCE_SOURCE_INVALID','请填写有效的来源渠道和作品链接');
          let url;
          if(link){
            try{url=new URL(link);}catch{throw fail('REFERENCE_SOURCE_INVALID','作品链接需要完整网址');}
            if(!['https:','http:'].includes(url.protocol)||url.username||url.password){
              throw fail('REFERENCE_SOURCE_INVALID','请使用普通作品链接，不要填写带登录信息的网址');
            }
          }
          provenance={channel,link:url?.href??'',kind:source.fromLink===true?'linked_video':'user_supplied_file',...(linked?{sourceReferenceId:linked.id}:{})};
        }
        const meta = await this.stageFile(projectId, file);
        const row = {id:this.domain.id('ref'), kind:'file', name:meta.fileName, ...meta, note, createdAt:this.domain.now(), status:'local_file_saved',...(provenance?{provenance}:{})};
        project.references.push(row); return row.id;
      });
    }
    useReferenceAsMaterial(projectId, referenceId) {
      return this.mutate(projectId, async project => {
        const reference=project.references.find(row=>row.id===referenceId&&row.kind==='file');
        if(!reference?.fileId||!reference.mimeType?.startsWith('video/')){
          throw fail('REFERENCE_FILE_REQUIRED','请选择已保存且有权处理的实际对标视频');
        }
        await this.readFile(projectId,reference.fileId);
        const existing=project.assets.find(row=>row.referenceId===reference.id&&row.fileId===reference.fileId);
        if(existing)return existing.id;
        let number=1;
        const used=new Set(project.assets.map(row=>row.code.toUpperCase()));
        while(used.has('REF'+number))number++;
        const {fileId,fileName,sizeBytes,mimeType,lastModified}=reference;
        const asset={id:this.domain.id('asset'),code:'REF'+number,title:fileName,requirement:reference.note??'',
          rights:'pending',history:[],referenceId:reference.id,fileId,fileName,sizeBytes,mimeType,lastModified,
          ...(reference.provenance?{provenance:structuredClone(reference.provenance)}:{}),
          status:'local_file_saved'};
        project.assets.push(asset);
        return asset.id;
      });
    }
    // NEW reconnection correction: compare the captured content at commit time.
    scriptEditToken(projectId) {
      const p = this.project(this.workspace, projectId);
      return JSON.stringify({scriptText:p.scriptText || '', scenes:p.scenes});
    }
    normalizeScriptFields(scriptText, scenes) {
      if (typeof scriptText !== 'string' || !Array.isArray(scenes)) throw fail('SCRIPT_INVALID', '脚本或分镜格式无效');
      const ids = new Set();
      const normalized = scenes.map((row, index) => {
        if (!row || typeof row.id !== 'string' || !row.id || ids.has(row.id)) throw fail('SCENE_INVALID', '镜头标识无效或重复');
        ids.add(row.id);
        for (const key of ['title','duration','visual','voice']) if (typeof row[key] !== 'string') throw fail('SCENE_INVALID', '镜头字段必须是文本');
        if (!Array.isArray(row.assetCodes) || row.assetCodes.some(x => typeof x !== 'string')) throw fail('SCENE_INVALID', '素材编号格式无效');
        return {...row, number:index + 1, assetCodes:[...new Set(row.assetCodes.map(x => x.trim()).filter(Boolean))]};
      });
      return {scriptText, scenes:normalized};
    }
    saveScript(projectId, scriptText, scenes, expectedContent = this.scriptEditToken(projectId)) {
      return this.mutate(projectId, project => {
        if (expectedContent !== JSON.stringify({scriptText:project.scriptText || '', scenes:project.scenes})) throw fail('LOCAL_SCRIPT_CONFLICT', '打开编辑窗口后脚本或分镜已更新，本次未覆盖新稿；输入仍保留，请复制后重新核对');
        const normalized = this.normalizeScriptFields(scriptText, scenes).scenes;
        project.scriptSnapshots ||= [];
        if (project.scriptText || project.scenes.length) project.scriptSnapshots.push({id:this.domain.id('script_snapshot'), at:this.domain.now(), scriptText:project.scriptText || '', scenes:structuredClone(project.scenes)});
        project.scriptText = scriptText; project.scenes = normalized; project.scriptDirty = true;
      });
    }
    addMaterial(projectId, code, title, requirement) {
      return this.mutate(projectId, project => {
        code = code.trim(); title = title.trim();
        if (!code || !title) throw fail('MATERIAL_REQUIRED', '请填写素材编号与名称');
        if (project.assets.some(a => a.code.toLowerCase() === code.toLowerCase())) throw fail('MATERIAL_DUPLICATE', '这个素材编号已存在，请使用原条目');
        const asset = {id:this.domain.id('asset'), code, title, requirement:requirement.trim(), rights:'pending', fileId:null, history:[]};
        project.assets.push(asset); return asset.id;
      });
    }
    attachMaterial(projectId, assetId, file) {
      return this.mutate(projectId, async project => {
        const asset = project.assets.find(a => a.id === assetId);
        if (!asset) throw fail('MATERIAL_NOT_FOUND', '这个素材条目已不存在');
        const meta = await this.stageFile(projectId, file);
        if (asset.fileId) { asset.history ||= []; asset.history.push({at:this.domain.now(), fileId:asset.fileId, fileName:asset.fileName, sizeBytes:asset.sizeBytes, mimeType:asset.mimeType}); }
        Object.assign(asset, meta, {status:'local_file_saved'});
      });
    }
    async readFile(projectId, fileId) {
      const project = this.project(this.workspace, projectId);
      const row = [...project.references, ...project.assets, ...project.assets.flatMap(a => a.history || [])].find(item => item.fileId === fileId);
      if (!row) throw fail('LOCAL_FILE_NOT_REFERENCED', '当前项目没有关联这个文件');
      const file = await this.store.getFile(fileId);
      if (!(file instanceof Blob)) throw fail('LOCAL_FILE_MISSING', '本机文件内容已不可用，请重新选择原文件；未把文件名当作文件内容');
      if (file.size !== row.sizeBytes) throw fail('LOCAL_FILE_SIZE_CHANGED', '本机文件大小与保存记录不符，未继续使用');
      return {file, row};
    }
  }
  root.ShiliuDraftSession = DraftSession;
  if (typeof module !== 'undefined' && module.exports) module.exports = DraftSession;
})(globalThis);
