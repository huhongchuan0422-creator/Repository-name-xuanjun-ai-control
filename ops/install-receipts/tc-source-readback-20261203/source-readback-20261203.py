import pathlib as pl,json,subprocess as sp,os,hashlib,datetime,ast,stat
P=pl.Path;pid=sp.check_output(['systemctl','show','xuanjun-task-center-test','-p','MainPID','--value']).decode().strip();args=P('/proc/'+pid+'/cmdline').read_bytes().decode().split(chr(0));arg=lambda k:args[args.index(k)+1];root=P('/opt/xuanjun-task-center-test/current').resolve();cfgp=P(arg('--mcp-development-config-file'));cfg=json.load(open(cfgp));anchor=P(cfg['claim_registration']['owner_public_key_file']);sha=lambda p:hashlib.sha256(P(p).read_bytes()).hexdigest();mf=json.load(open(root/'INSTALL_MANIFEST.json'));files=[e for e in mf['entries'] if e['type']=='file'];bad=sum(sha(root/e['path'])!=e['sha256'] for e in files)
roots=[anchor.parent,cfgp.parent,cfgp.parent.parent];candidates=[];refrows=[];seen=set();read_count=0;skip=[]
for d in roots:
 for p in sorted(d.glob('*.json')):
  if p in seen:continue
  seen.add(p)
  if any(w in p.name.lower() for w in ['identities','credential','oauth','token','secret','keyring','bootstrap']):skip.append(p.name);continue
  if p.is_symlink() or p.stat().st_size>2097152:continue
  try:v=json.load(open(p));read_count+=1
  except (ValueError,OSError):continue
  if not isinstance(v,dict):continue
  if v.get('kind')=='TC_HOST_PROVENANCE_CONFIG_V1':candidates.append(p)
  for key in ['host_provenance_config_file','credential_custody_ref','host_credential_custody_ref']:
   if isinstance(v.get(key),str) and v[key]:
    ref=P(v[key]);refrows.append({'registration_ref':str(p),'field':key,'target_ref':str(ref),'exists':ref.is_file()})
    if key=='host_provenance_config_file' and ref.is_file() and ref not in candidates:candidates.append(ref)
if '--host-provenance-config-file' in args:
 p=P(arg('--host-provenance-config-file'))
 if p not in candidates:candidates.insert(0,p)
checks=[]
for p in candidates:
 v=json.load(open(p));info=p.stat();rows=v.get('principals',[]);bs=[x for x in cfg['bindings'] if x['phase']=='EXECUTOR'];matching=[r for r in rows if any(r.get('binding',{}).get('principal_id')==b['principal_id'] and r.get('binding',{}).get('tenant_id')==b['tenant_id'] and r.get('binding',{}).get('task_id')==b['task_id'] for b in bs)]
 row={'config_file':str(p),'config_sha256':sha(p),'owner_uid':info.st_uid,'mode':oct(stat.S_IMODE(info.st_mode)),'schema_kind_matches':v.get('kind')=='TC_HOST_PROVENANCE_CONFIG_V1','executor_matching_rows':len(matching),'credential_holder_confirmed':'UNKNOWN_NO_CUSTODY_RECEIPT','constructed':False}
 import sys;sys.path.insert(0,str(root/'scripts'))
 from task_center_provenance_source import HostProvenanceSource,DevelopmentExecutorMapper
 from task_center_mcp_development import DevelopmentHost
 try:
  source=HostProvenanceSource(str(anchor),str(p));mapper=DevelopmentExecutorMapper(source,DevelopmentHost(cfg['bindings']));row.update(constructed=True,mapper_callable=callable(mapper),binding_signature_and_expiry_valid=True)
 except Exception as ex:row.update(error_class=type(ex).__name__,binding_signature_and_expiry_valid=False)
 checks.append(row)
signer=anchor.parent/'grant_signer.py';sr=signer.read_bytes();state=json.load(open(P(__file__).parent/'FORMAL-PORT-install-state.json'));lock=sp.run(['fuser','/run/xuanjun-task-center-carrier/operation.lock'],stdout=sp.PIPE,stderr=sp.PIPE)
r={'observed_at':datetime.datetime.now().astimezone().isoformat(),'pid':pid,'release':str(root),'manifest_sha256':sha(root/'INSTALL_MANIFEST.json'),'manifest_file_count':len(files),'manifest_mismatches':bad,'install_receipt_paths_match':str(root)==state['release'],'install_receipt_unit_config_invariants_match':all(sha(p)==h for p,h in state['invariants'].items()),'direct_app_entry':any(x.endswith('scripts/task_center_app.py') for x in args),'test_identity_selected':'--test-identity-file' in args,'formal_source_selected':'--host-provenance-config-file' in args,'observer_interval':arg('--correction-observer-interval') if '--correction-observer-interval' in args else None,'carrier_lock_held':lock.returncode==0,'source_roots_checked':[str(d) for d in roots],'json_schema_documents_checked':read_count,'credential_files_not_read_n':len(skip),'registered_source_or_custody_refs':refrows,'real_source_candidates_n':len(candidates),'source_checks':checks,'anchor_ref':str(anchor),'anchor_exists':anchor.is_file(),'anchor_matches_service_object':os.path.samestat(anchor.stat(),(P('/proc/'+pid+'/root')/str(anchor).lstrip('/')).stat()),'signer_sha256':hashlib.sha256(sr).hexdigest(),'signer_has_host_binding_branch':b'HOST_PRINCIPAL_BINDING_V1' in sr,'credential_holder_confirmed':'UNKNOWN_NO_CUSTODY_RECEIPT','source_config_missing_exact_field':'--host-provenance-config-file / TC_HOST_PROVENANCE_CONFIG_V1 protected config_file' if not candidates else None,'db_opened':False,'network_calls':0,'business_calls':0,'site_mutation':False,'known_business_effects':'NOT_REPLAYED_NOT_QUERIED_NO_SUPPORTED_FORMAL_IDENTITY'}
print(json.dumps(r,indent=2))
