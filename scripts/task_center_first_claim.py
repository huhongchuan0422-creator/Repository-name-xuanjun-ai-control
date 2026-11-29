"""Scoped first-registration assembly; not an SSO, cookie or role issuer.

Only existing signed custody and protected DevelopmentHost bindings are used.
The Owner signature authenticates this exact first-registration contract only.
No OAuth scopes, admin principal, session, task or signing key is generated.
"""
import argparse
import copy
import hashlib
import json
import os
import secrets
import sys
from task_supervisor import Supervisor,canonical
from reusable_task_gateway import GatewayKernel,TestTenantAuthority
from execution_policy_gateway import ExecutionPolicyGateway
from task_writer_fence import Fence,LocalActionLocks
from task_center_mcp_development import DevelopmentHost,load_host
from task_center_mcp_claim import ClaimHost
from secure_file_input import read_owned_secret_file


def _atomic_write_json(path,payload):
    """Controlled durable write for the custody file and its renewal journal:
    same-directory 0600 temp, fsync, rename, directory fsync. Never a manual
    DB/status edit; recovery only replays the persisted original ticket.
    """
    tmp=os.path.join(os.path.dirname(os.path.abspath(path)),
        '.renewal-tmp-%s' % secrets.token_hex(8))
    try:
        fd=os.open(tmp,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
        with os.fdopen(fd,'w') as stream:
            stream.write(json.dumps(payload,sort_keys=True))
            stream.flush();os.fsync(stream.fileno())
        os.replace(tmp,path)
        parent=os.open(os.path.dirname(os.path.abspath(path)),
            os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
        try:os.fsync(parent)
        finally:os.close(parent)
    except BaseException:
        try:os.unlink(tmp)
        except OSError:pass
        raise


def _read_journal(path):
    """Read-only journal view for reconciliation; absent file is not an error."""
    if not os.path.exists(path):return None
    raw=read_owned_secret_file(path,"RENEWAL_JOURNAL")
    try:row=json.loads(raw)
    except ValueError:raise ValueError("RENEWAL_JOURNAL_UNREADABLE")
    if not isinstance(row,dict) or not {"schema","op_ref","task_id","issued_grant",
            "phase"} <= set(row):
        raise ValueError("RENEWAL_JOURNAL_UNREADABLE")
    return row


class FirstClaimAssembly:
    def __init__(self,development_host):
        if (not isinstance(development_host,DevelopmentHost)
                or not isinstance(getattr(development_host,"claim_host",None),ClaimHost)):
            raise ValueError("EXISTING_SIGNED_REGISTRATION_HOST_REQUIRED")
        self.host=development_host
        self.claim=development_host.claim_host

    def principal_mapper(self,verified):
        # Map cryptographically verified developer, never username/role labels.
        rows=[b for b in self.host.bindings if b["phase"]=="EXECUTOR"
            and b["task_id"]==verified["task_id"]
            and b["contract_sha256"]==verified["contract_sha256"]
            and b["authority_identity"]==verified["developer"]]
        if len(rows)!=1:raise ValueError("EXACT_REGISTERED_DEVELOPER_MAPPING_REQUIRED")
        return {k:rows[0][k] for k in ("tenant_id","principal_id","project_id","role_id","role_version")}

    def run(self,db_path,authority_key,task_id,action,*,admission_check=None,
            custody_file=None,issued_grant=None):
        if action not in ("register","claim","status","renew"):
            raise ValueError("EXACT_FIRST_REGISTRATION_ACTION_REQUIRED")
        if issued_grant is not None and action!="renew":
            raise ValueError("CONTROLLED_RENEWAL_ARGS_ON_RENEW_ONLY")
        if custody_file is not None and action not in ("renew","status"):
            raise ValueError("CONTROLLED_RENEWAL_ARGS_ON_RENEW_ONLY")
        if not os.path.isfile(db_path):raise ValueError("EXISTING_CANONICAL_DATABASE_REQUIRED")
        # Formal verifier never adopts or promotes a TEST_ONLY ledger.
        s=Supervisor(db_path,development_identity_verifier=self.claim.verifier)
        try:
            g=GatewayKernel(s,TestTenantAuthority(authority_key))
            rows=[b for b in self.host.bindings if b["task_id"]==task_id and b["phase"]=="EXECUTOR"]
            if len(rows)!=1:raise ValueError("EXACT_REGISTERED_DEVELOPER_MAPPING_REQUIRED")
            binding=rows[0]
            identity={k:binding[k] for k in ("tenant_id","principal_id","project_id")}
            context=g.tenants.issue(identity["tenant_id"],identity["principal_id"])
            def project(expected):
                row=s.db.execute("SELECT project_id FROM gateway_task_metadata WHERE task_id=?",(task_id,)).fetchone()
                if row is None or row[0]!=expected:raise ValueError("CURRENT_CANONICAL_CLAIM_SCOPE_REQUIRED")
            def current(*,verify_grant=True):
                g.assert_task_context(context,task_id)
                project(identity["project_id"])
                contract=self.host.pinned_contract(task_id,identity["tenant_id"],project)
                task=s._task(task_id)
                if (task["spec_sha256"]!=contract["spec_sha256"]
                        or task["checkpoint_sha256"]!=contract["checkpoint_sha256"]
                        or task["entry"]!=contract["entry"]):
                    raise ValueError("CURRENT_CANONICAL_CLAIM_SCOPE_REQUIRED")
                custody=copy.deepcopy(self.claim.custody_provider(dict(identity),task_id))
                if not isinstance(custody,dict) or set(custody)!={"owner_grant","developer_credential","caller","lock_root","valid_until"}:
                    raise ValueError("EXISTING_REGISTRATION_CUSTODY_REQUIRED")
                if verify_grant:
                    pin=hashlib.sha256(canonical(contract).encode()).hexdigest()
                    verified=self.claim.verifier.verify(custody["owner_grant"],custody["developer_credential"],task_id,pin)
                    mapped=self.principal_mapper(verified)
                    if (verified["owner"]!={"issuer":"owner-auth","subject":task["owner"]}
                            or verified["developer"]!=contract["developer"]
                            or any(mapped[k]!=identity[k] for k in identity)):
                        raise ValueError("CANONICAL_OWNER_CLAIM_REQUIRED")
                if admission_check is not None:admission_check()
                return contract,custody
            # Controlled renewal captures structure first; the expired stored
            # grant is neither a live verification nor bypassed — the single
            # already-issued ticket carries the full verifier gate instead.
            contract,custody=current(verify_grant=not (
                action=="renew" and issued_grant is not None))
            if action=="register":
                # Exact Owner-signed metadata, not a general admin capability.
                result=s.register_development_contract(task_id,contract,admission_check=current)
                result.update(task_id=task_id,action=action,browser_session_created=False,authority_created=False)
                return result
            registered=s.development_contract(task_id)
            if canonical(registered)!=canonical(contract):
                raise ValueError("CURRENT_CANONICAL_CLAIM_SCOPE_REQUIRED")
            if action=="renew":
                # Owner-approved same-task lease renewal only: same attempt,
                # lease, fence, epoch, caller and resources; the custodian
                # supplies the renewed signed grant through protected custody.
                if (issued_grant is None)!=(custody_file is None):
                    raise ValueError("RENEWAL_CUSTODY_AND_ISSUED_GRANT_PAIR_REQUIRED")
                if issued_grant is not None:
                    # Controlled intake boundary: this seat never signs; the one
                    # already-issued ticket drives custody write + canonical
                    # commit with journalled committed/uncommitted/unknown
                    # recovery branches, under the same-scope fence locks.
                    return self._renew_controlled(task_id,identity,contract,
                        custody,custody_file,issued_grant,s,current)
                result=self._renew_canonical(task_id,s,current,custody)
                task=s._task(task_id)
                result.update(action=action,task_id=task_id,
                    lease_generation_kept=True,claim_is_renewal=True,
                    execution_started=task["started_at"] is not None,
                    browser_session_created=False)
                return result
            if action=="claim":
                policy=ExecutionPolicyGateway(g,context)
                resources=g.canonical_resources(task_id)
                def claim_admission():
                    _,live=current()
                    # Custody replacing the original caller/grant cannot redirect
                    # an already-prepared claim at its storage-owner boundary.
                    if canonical(live)!=canonical(custody):raise ValueError("REGISTRATION_CUSTODY_CHANGED")
                    role=s.db.execute("SELECT phase,enabled,writer_allowed FROM role_templates WHERE tenant_id=? AND role_id=? AND version=?",
                        (identity["tenant_id"],binding["role_id"],binding["role_version"])).fetchone()
                    if role is None or tuple(role)!=("EXECUTOR",1,1):
                        raise ValueError("CURRENT_CLAIM_ROLE_ALLOWLIST_REQUIRED")
                    policy.require_dispatch_ready(task_id)
                    g.assert_start_allowed(context,task_id,resources)
                claim_admission()
                fence=Fence(s,custody["lock_root"])
                try:
                    fence.claim_first_development_writer(task_id,contract["entry"],custody["caller"],resources,
                        custody["valid_until"],custody["owner_grant"],custody["developer_credential"],admission_check=claim_admission)
                finally:fence.close()
            task=s._task(task_id)
            result={k:task[k] for k in ("task_id","state","attempt_id","lease_id","fence","epoch","authority_state")}
            result.update(action=action,claim_is_execution=False,browser_session_created=False,
                execution_started=task["started_at"] is not None)
            if action=="status":
                # Read-only safe reconciliation summary: actual canonical
                # deadline, same-generation renewal ref/count/digest and the
                # ticket/signature/deadline consistency booleans. It never
                # emits grant bodies, signatures, credentials or caller data.
                grant=custody["owner_grant"]
                ev=s.db.execute('''SELECT payload_json,evidence_ref FROM events
                  WHERE task_id=? AND attempt_id=? AND event_id=?''',
                  (task_id,result["attempt_id"],"authority-renewal-v1")).fetchone()
                count=s.db.execute("SELECT count(*) FROM events WHERE task_id=?"
                  " AND attempt_id=? AND kind='AUTHORITY_RENEWAL'",
                  (task_id,result["attempt_id"])).fetchone()[0]
                recorded=None
                if ev is not None:
                    try:recorded=json.loads(ev["payload_json"]).get("owner_grant")
                    except ValueError:recorded=None
                deadline=task["authority_valid_until"]
                result.update(
                    authority_valid_until=deadline,
                    renewal_count=count,
                    renewal_event_sha256=ev["evidence_ref"] if ev is not None else None,
                    grant_signature_verified=True,  # current() verified live custody above
                    renewal_ticket_matches_custody=(recorded is not None
                        and canonical(recorded)==canonical(grant)),
                    renewal_deadline_matches_canonical=(deadline is not None
                        and float(grant["valid_until"])==float(deadline)),
                    custody_outer_deadline_matches_grant=(float(custody["valid_until"])
                        ==float(grant["valid_until"])))
                if custody_file is not None:
                    journal=_read_journal(custody_file+".renewal-journal")
                    result["renewal_journal_phase"]=(journal or {}).get("phase")
                    result["renewal_journal_op_ref"]=(journal or {}).get("op_ref")
            return result
        finally:s.close()

    def _renew_canonical(self,task_id,s,current,custody_after):
        """Supervisor renewal with the claim path's in-transaction custody
        compare: the transactional re-read must equal the ticket captured for
        this attempt. A swapped second ticket rolls the whole transaction back
        with zero events and zero canonical updates."""
        def renew_admission():
            _,live=current()
            if canonical(live)!=canonical(custody_after):
                raise ValueError("REGISTRATION_CUSTODY_CHANGED")
        return s.renew_development_authority(task_id,
            custody_after["owner_grant"],custody_after["developer_credential"],
            admission_check=renew_admission)

    @staticmethod
    def _committed(s,task_id,grant):
        """Read-only evidence that THIS exact ticket is already canonical."""
        task=s._task(task_id)
        row=s.db.execute('''SELECT payload_json,evidence_ref FROM events
          WHERE task_id=? AND attempt_id=? AND event_id=?''',
          (task_id,task["attempt_id"],"authority-renewal-v1")).fetchone()
        if row is None:return None
        try:recorded=json.loads(row["payload_json"]).get("owner_grant")
        except ValueError:return None
        if (recorded is not None and task["authority_valid_until"] is not None
                and canonical(recorded)==canonical(grant)
                and float(grant["valid_until"])==float(task["authority_valid_until"])):
            return task,row["evidence_ref"]
        return None

    def _renew_controlled(self,task_id,identity,contract,custody,custody_file,
                          issued_grant,s,current):
        grant=issued_grant
        if not isinstance(grant,dict) or not isinstance(grant.get("valid_until"),(int,float)):
            raise ValueError("ISSUED_OWNER_GRANT_SHAPE_REQUIRED")
        pin=hashlib.sha256(canonical(contract).encode()).hexdigest()
        # The one issued ticket passes the unchanged verifier gate before the
        # protected file is touched; nothing is signed or re-signed here.
        verified=self.claim.verifier.verify(grant,custody["developer_credential"],task_id,pin)
        mapped=self.principal_mapper(verified)
        task0=s._task(task_id)
        if (verified["owner"]!={"issuer":"owner-auth","subject":task0["owner"]}
                or verified["developer"]!=contract["developer"]
                or any(mapped[k]!=identity[k] for k in identity)):
            raise ValueError("CANONICAL_OWNER_CLAIM_REQUIRED")
        journal_path=custody_file+".renewal-journal"
        keys=[r["resource_key"] for r in s.db.execute(
            "SELECT resource_key FROM resource_claims WHERE task_id=?"
            " ORDER BY resource_key",(task_id,)).fetchall()]
        if not keys:raise ValueError("RENEWAL_SAME_VALID_GENERATION_REQUIRED")
        # Same-scope original locks: the pinned fence lock root and the exact
        # canonical resource keys already held by this generation.
        locks=LocalActionLocks(custody["lock_root"])
        try:
            held=locks.acquire(keys,exclusive=True)
            try:
                doc=json.loads(read_owned_secret_file(custody_file,"CUSTODY"))
                row=doc.get(task_id) if isinstance(doc,dict) else None
                if (not isinstance(row,dict)
                        or set(row)!={"tenant_id","principal_id","project_id","custody"}
                        or not isinstance(row["custody"],dict)
                        or set(row["custody"])!=set(custody)):
                    raise ValueError("EXISTING_REGISTRATION_CUSTODY_REQUIRED")
                file_custody=row["custody"]
                if canonical(file_custody)!=canonical(custody):
                    raise ValueError("CUSTODY_FILE_CHANGED_DURING_CAPTURE")
                journal=_read_journal(journal_path)
                if (journal is not None and journal.get("phase")
                        in ("canonical_committed","rolled_back")):
                    journal=None  # terminal record of a finished op; a new
                                  # Owner ticket may start a fresh operation
                if journal is not None:
                    if journal["task_id"]!=task_id:
                        raise ValueError("RENEWAL_JOURNAL_TASK_MISMATCH")
                    if canonical(journal["issued_grant"])!=canonical(grant):
                        # An unresolved renewal is reconciled against the
                        # ORIGINAL ticket only; a different ticket is refused
                        # here, never silently re-signed or replaced.
                        raise ValueError("RENEWAL_PENDING_GRANT_MISMATCH")
                else:
                    journal={"schema":1,"op_ref":"renewal-op-"+secrets.token_hex(8),
                        "task_id":task_id,"issued_grant":copy.deepcopy(grant),
                        "previous_owner_grant":copy.deepcopy(file_custody["owner_grant"]),
                        "previous_valid_until":file_custody["valid_until"],
                        "canonical_before":{"state":task0["state"],
                            "attempt_id":task0["attempt_id"],"lease_id":task0["lease_id"],
                            "fence":task0["fence"],"epoch":task0["epoch"],
                            "authority_state":task0["authority_state"],
                            "authority_valid_until":task0["authority_valid_until"]},
                        "phase":"prepared"}
                    _atomic_write_json(journal_path,journal)
                committed=self._committed(s,task_id,grant)
                if committed is not None:
                    # Committed earlier with a lost response: finalize with the
                    # same ticket; no second write, no second signature.
                    task,evidence=committed
                    _atomic_write_json(journal_path,dict(journal,
                        phase="canonical_committed",duplicate=True,
                        response_reconciled=True,renewal_event_sha256=evidence))
                    return {"duplicate":True,"reconciled_from_journal":True,
                        "task_id":task_id,"attempt_id":task["attempt_id"],
                        "lease_id":task["lease_id"],"fence":task["fence"],
                        "epoch":task["epoch"],"state":task["state"],
                        "authority_valid_until":task["authority_valid_until"],
                        "renewal_event_sha256":evidence,
                        "action":"renew","lease_generation_kept":True,
                        "claim_is_renewal":True,"custody_updated":True,
                        "execution_started":task["started_at"] is not None,
                        "browser_session_created":False}
                target=dict(copy.deepcopy(file_custody),
                    owner_grant=copy.deepcopy(grant),
                    valid_until=grant["valid_until"])
                if canonical(file_custody)!=canonical(target):
                    doc[task_id]=dict(row,custody=target)
                    _atomic_write_json(custody_file,doc)
                    if canonical(json.loads(read_owned_secret_file(
                            custody_file,"CUSTODY"))[task_id]["custody"])!=canonical(target):
                        raise ValueError("CUSTODY_WRITE_VERIFY_FAILED")
                    _atomic_write_json(journal_path,dict(journal,phase="custody_written"))
                try:
                    result=self._renew_canonical(task_id,s,current,target)
                except ValueError as exc:
                    committed=self._committed(s,task_id,grant)
                    if committed is not None:
                        # DB committed but the response was lost: reconcile on
                        # the original ticket; never re-sign another one.
                        task,evidence=committed
                        _atomic_write_json(journal_path,dict(journal,
                            phase="canonical_committed",duplicate=True,
                            response_reconciled=True,renewal_event_sha256=evidence))
                        return {"duplicate":True,"response_reconciled":True,
                            "task_id":task_id,"attempt_id":task["attempt_id"],
                            "lease_id":task["lease_id"],"fence":task["fence"],
                            "epoch":task["epoch"],"state":task["state"],
                            "authority_valid_until":task["authority_valid_until"],
                            "renewal_event_sha256":evidence,
                            "action":"renew","lease_generation_kept":True,
                            "claim_is_renewal":True,"custody_updated":True,
                            "execution_started":task["started_at"] is not None,
                            "browser_session_created":False}
                    live=json.loads(read_owned_secret_file(custody_file,"CUSTODY"))
                    live=live[task_id]["custody"]
                    if canonical(live)!=canonical(target):
                        # External custody change while this operation is
                        # unresolved: fail closed, journal stays pending so
                        # --action status reports the real phase.
                        raise
                    restored=dict(copy.deepcopy(target),
                        owner_grant=copy.deepcopy(journal["previous_owner_grant"]),
                        valid_until=journal["previous_valid_until"])
                    doc_now=json.loads(read_owned_secret_file(custody_file,"CUSTODY"))
                    doc_now[task_id]=dict(doc_now[task_id],custody=restored)
                    _atomic_write_json(custody_file,doc_now)
                    _atomic_write_json(journal_path,dict(journal,
                        phase="rolled_back",failure=str(exc)))
                    raise
                _atomic_write_json(journal_path,dict(journal,
                    phase="canonical_committed",
                    duplicate=bool(result.get("duplicate")),
                    renewal_event_sha256=result.get("renewal_event_sha256")))
                task=s._task(task_id)
                result.update(action="renew",task_id=task_id,
                    lease_generation_kept=True,claim_is_renewal=True,
                    custody_updated=True,
                    execution_started=task["started_at"] is not None,
                    browser_session_created=False)
                return result
            finally:
                locks.release(held)
        finally:
            locks.close()


def main(argv=None):
    parser=argparse.ArgumentParser(description="Original signed first-registration only; never SSO")
    parser.add_argument("--db",required=True)
    parser.add_argument("--mcp-development-config-file",required=True)
    parser.add_argument("--authority-key-file",required=True)
    parser.add_argument("--task-id",required=True)
    parser.add_argument("--action",choices=("register","claim","status","renew"),required=True)
    parser.add_argument("--custody-file",help="protected custody file for controlled --action renew")
    parser.add_argument("--issued-grant-file",help="the single already-signed renewal grant (0600) for controlled --action renew")
    args=parser.parse_args(argv)
    host=load_host(args.mcp_development_config_file,db_path=args.db)
    assembly=FirstClaimAssembly(host)
    key=read_owned_secret_file(args.authority_key_file,"AUTHORITY_KEY").rstrip(chr(13)+chr(10)).encode()
    issued=None
    if args.issued_grant_file is not None:
        issued=json.loads(read_owned_secret_file(args.issued_grant_file,"ISSUED_GRANT"))
    result=assembly.run(args.db,key,args.task_id,args.action,
        custody_file=args.custody_file,issued_grant=issued)
    print(json.dumps(result,sort_keys=True))
    return 0


if __name__=="__main__":
    try:raise SystemExit(main())
    except Exception as exc:
        code=str(exc)
        if not code or len(code)>160 or any(c not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789" for c in code):
            code="FIRST_REGISTRATION_REJECTED"
        sys.stderr.write(code+chr(10));raise SystemExit(69)
