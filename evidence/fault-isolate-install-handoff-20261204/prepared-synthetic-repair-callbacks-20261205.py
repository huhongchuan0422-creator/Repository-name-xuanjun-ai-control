"""PREPARATION ONLY. Maintenance may run only after target scope is approved.
No unit/namespace/ledger creation. Uses existing operation receipt and case file.
"""
import argparse
import hashlib
import json
import pathlib
import sys
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--scripts', required=True)
p.add_argument('--intake-receipt', required=True)
p.add_argument('--operation-ref', required=True)
a = p.parse_args()
sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(a.scripts).resolve()))
from fault_intake import execute_fault_repairs
receipt_path = pathlib.Path(a.intake_receipt).resolve()
intake = json.loads(receipt_path.read_text())
# A synthetic case file supplied by maintenance inside that SAME approved
# operation directory; this script neither creates the environment nor DB.
case = receipt_path.parent / 'synthetic-repair-case.txt'
before = case.read_bytes()
expected_before = b'SYNTHETIC_BROKEN\n'
expected_after = b'SYNTHETIC_REPAIRED\n'
if before != expected_before:
    raise ValueError('CASE_NOT_ORIGINAL_SYNTHETIC_BROKEN_STATE_RECONCILE_FIRST')
if intake.get('nature') != 'MAINTENANCE_ISOLATE_SYNTHETIC_NOT_REAL_SOURCE':
    raise ValueError('NOT_SYNTHETIC_OPERATION_RECEIPT')
fault_id = intake['fault_id']
def digest():
    return hashlib.sha256(case.read_bytes()).hexdigest()
def apply():
    case.write_bytes(expected_after)
    return {'status': 'PASSED', 'changed': True, 'evidence_ref': digest()}
def retest():
    return {'status': 'PASSED' if case.read_bytes() == expected_after else 'FAILED',
            'evidence_ref': digest()}
def reconcile():
    value = case.read_bytes()
    return {'status': 'PASSED' if value == expected_after else
                     ('FAILED' if value == before else 'UNKNOWN'),
            'changed': value == expected_after, 'evidence_ref': digest()}
def rollback():
    case.write_bytes(before)
    return {'status': 'PASSED' if case.read_bytes() == before else 'FAILED',
            'evidence_ref': digest()}
r = execute_fault_repairs([{'id': fault_id + ':synthetic-repair',
    'executor_role': 'original maintenance writer, approved synthetic target only',
    'resources': [str(case)], 'authorized': True,
    'rollback_ref': 'same-operation-before-bytes'}],
    {fault_id + ':synthetic-repair': {'apply': apply, 'retest': retest,
      'reconcile': reconcile, 'rollback': rollback}}, chain_retest=retest)
# Successful synthetic repair must also demonstrate explicit restoration;
# restoration is not a second fault replay and never deletes fault history.
r['explicit_restoration'] = (
    {'status': 'NOT_RUN', 'reason': 'RECONCILE_EFFECT_ONLY'}
    if any(row['status'] == 'UNKNOWN' for row in r['items'])
    else rollback())
r.update(operation_ref=a.operation_ref, fault_id=fault_id,
         nature='SYNTHETIC_FILE_REPAIR_CALLBACK_ONLY_NOT_REAL_SOURCE',
         resident_service_acceptance='NOT_RUN',
         real_chain_acceptance='NOT_RUN',
         original_intake_receipt=str(receipt_path),
         before_sha256=hashlib.sha256(before).hexdigest())
print(json.dumps(r, ensure_ascii=False, indent=2))
sys.exit(0 if r['overall'] == 'PASSED' and
         r['explicit_restoration']['status'] == 'PASSED' else 1)
