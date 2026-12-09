'use strict';
// Offline contract for original V1 0.13.8 writer. Never called by verification.
const fs = require('node:fs'), path = require('node:path');
function reserveRevision({root, tree, run}) {
 if (!path.isAbsolute(root) || !/^[0-9a-f]{64}$/.test(tree) || !/^[0-9]+$/.test(run))
   throw Error('F0138_INVALID_FENCE_INPUT');
 const st=fs.lstatSync(root);
 if (!st.isDirectory() || st.isSymbolicLink() || st.uid!==process.getuid() || (st.mode & 0o077))
   throw Error('F0138_PRIVATE_FENCE_ROOT_REQUIRED');
 const dir=path.join(root,'f0138-one-development-upload-attempted');
 try { fs.mkdirSync(dir,{mode:0o700}); }
 catch(e){throw Error(e.code==='EEXIST'?'F0138_ALREADY_ATTEMPTED_NO_RETRY':'F0138_FENCE_UNAVAILABLE');}
 const p=path.join(dir,'receipt.json');
 const fd=fs.openSync(p,'wx',0o600);
 try{
  fs.writeFileSync(fd,JSON.stringify({version:'0.13.8',state:'RESERVED_OUTCOME_UNKNOWN_DO_NOT_RETRY',tree_sha256:tree,run_id:run}));
  fs.fsyncSync(fd);
 }finally{fs.closeSync(fd);}
 for (const d of [dir,root]) {const fd=fs.openSync(d,'r');try{fs.fsyncSync(fd);}finally{fs.closeSync(fd);}}
 return p;
}
module.exports={reserveRevision};
