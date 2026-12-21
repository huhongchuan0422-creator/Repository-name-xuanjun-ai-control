'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

function replaceOnce(source, needle, replacement) {
  assert.equal(source.split(needle).length, 2, 'Expected exactly one matching frontend anchor');
  return source.replace(needle, () => replacement);
}

function assemble(shell, portal, orderComponent, userComponent) {
  const ordersStart = shell.indexOf('function createPortalMallOrders(');
  const ordersEnd = shell.indexOf('function createPortalMerchantPoints(', ordersStart);
  assert.ok(ordersStart >= 0 && ordersEnd > ordersStart);
  assert.ok(orderComponent.startsWith('function createPortalMallOrders('));
  shell = shell.slice(0, ordersStart) + orderComponent.trimEnd() + '\n ' + shell.slice(ordersEnd);

  const userStart = userComponent.indexOf(' async function readPlatformCustomers(');
  const userEnd = userComponent.indexOf(' async function platformView(', userStart);
  assert.ok(userStart >= 0 && userEnd > userStart);
  const platformView = ' async function platformView(t,operation,params){';
  portal = replaceOnce(portal, platformView, userComponent.slice(userStart, userEnd) + platformView);
  const authRole = 'auth={csrf:context.csrf,workspace:context.workspace,role:context.role,';
  portal = replaceOnce(portal, authRole, authRole + 'adminKind:context.admin?.kind,');
  const fetchResult = 'try{const r=await call(operation,params,t);if(!current())return;';
  portal = replaceOnce(portal, fetchResult,
    "try{const r=await (operation==='platform_customers'?readPlatformCustomers(params,t):call(operation,params,t));if(!current())return;");
  return { shell, portal };
}

if (require.main === module) {
  const [shellPath, portalPath, ordersPath, usersPath, outputDirectory] = process.argv.slice(2);
  const read = file => fs.readFileSync(file, 'utf8');
  const result = assemble(read(shellPath), read(portalPath), read(ordersPath), read(usersPath));
  fs.writeFileSync(path.join(outputDirectory, 'admin-shell.js'), result.shell, { flag: 'wx' });
  fs.writeFileSync(path.join(outputDirectory, 'portal.js'), result.portal, { flag: 'wx' });
}

module.exports = { assemble };
