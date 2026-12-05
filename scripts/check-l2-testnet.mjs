#!/usr/bin/env node
import net from 'node:net';

const args = new Set(process.argv.slice(2));
const quick = args.has('--quick');
const requireWallet = args.has('--require-wallet-rpc');
const requireHfV2 = args.has('--require-hf-v2');
const l1Url = process.env.L1_RPC_URL ?? 'http://127.0.0.1:58081/json_rpc';
const walletUrl = process.env.L1_WALLET_RPC_URL ?? 'http://127.0.0.1:58083/json_rpc';
const l2Url = process.env.L2_RPC_URL ?? 'http://127.0.0.1:58899';
const stratumPort = Number(process.env.L2_STRATUM_PORT ?? 3335);
const failures = [];

function requireLocalTestnetRpc(url, port, label) {
  let endpoint;
  try { endpoint = new URL(url); }
  catch (error) { throw new Error(`${label} URL ${url} is invalid: ${error.message}`); }
  const loopback = ['127.0.0.1', 'localhost', '[::1]'].includes(endpoint.hostname);
  if (!loopback || endpoint.protocol !== 'http:' || endpoint.port !== String(port) || endpoint.pathname !== '/json_rpc') {
    throw new Error(`refusing ${label} URL ${url}; expected local testnet endpoint http://127.0.0.1:${port}/json_rpc`);
  }
}

function assert(ok, message) {
  if (ok) console.log(`  PASS ${message}`);
  else { failures.push(message); console.error(`  FAIL ${message}`); }
}
async function postJson(url, body) {
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(3000),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}
async function getJson(url) {
  const res = await fetch(url, { signal: AbortSignal.timeout(3000) });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}
function tcp(port) {
  return new Promise((resolve) => {
    const sock = net.connect(port, '127.0.0.1');
    const timer = setTimeout(() => { sock.destroy(); resolve(false); }, 2000);
    sock.once('connect', () => { clearTimeout(timer); sock.destroy(); resolve(true); });
    sock.once('error', () => { clearTimeout(timer); resolve(false); });
  });
}
async function check(label, fn) {
  try { return await fn(); }
  catch (e) { assert(false, `${label}: ${e.message}`); return null; }
}

console.log('Numista experimental L1 + L2 testnet health');
let wallet = null;
const status = await check(`L2 status at ${l2Url}`, () => getJson(`${l2Url}/api/l2/status`));
const l1Mode = status?.l1Mode ?? (process.env.L1_MODE === 'mock' ? 'mock' : 'rpc');
if (l1Mode === 'mock') {
  assert(true, 'L1 in-process MockL1 is active');
  if (requireHfV2) assert(false, 'Hardfork v2 cannot be checked with in-process MockL1');
  if (requireWallet) assert(false, 'L1 wallet RPC is unavailable in in-process MockL1 mode');
} else if (l1Mode === 'rpc') {
  const l1 = await check(`L1 daemon JSON-RPC at ${l1Url}`, async () => {
    requireLocalTestnetRpc(l1Url, 58081, 'L1 daemon');
    const r = await postJson(l1Url, { jsonrpc: '2.0', id: 'health', method: 'get_block_count', params: {} });
    if (r.error) throw new Error(r.error.message);
    const height = Number(r.result?.count);
    if (!Number.isSafeInteger(height) || height < 1) throw new Error('invalid block count response');
    assert(true, `L1 testnet height ${height}`);
    return height;
  });
  const l1Info = await check(`L1 daemon info at ${l1Url}`, () => {
    requireLocalTestnetRpc(l1Url, 58081, 'L1 daemon');
    return postJson(l1Url, { jsonrpc: '2.0', id: 'health', method: 'get_info', params: {} });
  });
  const hfVersion = Number(l1Info?.result?.hard_fork_version ?? 0);
  if (requireHfV2) assert(hfVersion >= 18, `L1 reports active Hardfork v2 (version ${hfVersion})`);
  else if (hfVersion) console.log(`  INFO L1 hardfork version ${hfVersion}${hfVersion < 18 ? ' (v2 not active yet)' : ' (v2 active)'}`);

  try {
    requireLocalTestnetRpc(walletUrl, 58083, 'L1 wallet');
    const r = await postJson(walletUrl, { jsonrpc: '2.0', id: 'health', method: 'get_version', params: {} });
    if (r.error || !r.result) throw new Error(r.error?.message ?? 'no version response');
    wallet = r.result;
    assert(true, `wallet RPC reachable at ${walletUrl}`);
  } catch (e) {
    if (requireWallet) assert(false, `L1 wallet RPC at ${walletUrl}: ${e.message}`);
    else console.warn(`  WARN L1 wallet RPC unavailable at ${walletUrl} (${e.message}); bridge can only use mock mode.`);
  }
} else {
  assert(false, `unsupported L1 mode reported by L2: ${l1Mode}`);
}
const health = await check('L2 JSON-RPC', async () =>
  postJson(l2Url, { jsonrpc: '2.0', id: 1, method: 'getHealth', params: [] }));
assert(health?.result === 'ok', 'L2 JSON-RPC getHealth');

if (status) {
  assert(status.slotMs === 1000, `configured L2 slot cadence is 1000 ms (actual ${status.slotMs})`);
  assert(BigInt(status.adminBlockReward ?? 0) === 10n * 10n ** 12n,
    `admin reward is 10 L2-NUM/slot (atomic ${status.adminBlockReward})`);
  const latest = await check('L2 slot production', () => getJson(`${l2Url}/api/l2/blocks?limit=1`));
  if (latest?.length) {
    const block = latest[0];
    const reward = block.systemEvents?.find((e) => e.to === status.admin && e.reason === `admin-block-reward:${block.slot}`);
    assert(Boolean(reward) && BigInt(reward.amount) === 10n * 10n ** 12n,
      `latest block ${block.slot} includes the 10 NUM admin reward`);
  } else assert(false, 'L2 has produced at least one slot');

  if (!quick) {
    const first = Number((await postJson(l2Url, { jsonrpc: '2.0', id: 2, method: 'getSlot', params: [] })).result);
    await new Promise((resolve) => setTimeout(resolve, 1200));
    const second = Number((await postJson(l2Url, { jsonrpc: '2.0', id: 3, method: 'getSlot', params: [] })).result);
    assert(second > first, `L2 slot advances (${first} → ${second})`);
  }
}

const bridge = await check('L2 bridge status', () => getJson(`${l2Url}/api/l2/bridge/status`));
if (bridge) {
  const fieldsPresent = ['deposited', 'withdrawn', 'backing', 'pendingExits'].every((k) => k in bridge);
  assert(fieldsPresent, 'bridge deposit / exit status is available');
  assert(BigInt(bridge.backing ?? -1) >= 0n, `withdrawal cap reports non-negative L1-backed balance ${bridge.backing}`);
}
const addr = status?.admin;
if (addr) {
  const deposit = await check('L2 bridge deposit-address API', () =>
    getJson(`${l2Url}/api/l2/bridge/deposit-address?address=${encodeURIComponent(addr)}`));
  assert(Boolean(deposit?.paymentId && deposit?.l1Address), 'bridge deposit address is ready');
}
const exits = await check('L2 bridge exits API', () => getJson(`${l2Url}/api/l2/bridge/exits`));
assert(Array.isArray(exits), 'bridge exit queue is queryable');

assert(await tcp(stratumPort), `GPU Stratum TCP listens on ${stratumPort}`);
if (l1Mode === 'rpc') {
  assert(await tcp(58080), 'L1 testnet P2P listens on 58080');
  assert(await tcp(58081), 'L1 testnet RPC listens on 58081');
  if (requireWallet) assert(await tcp(58083), 'L1 wallet RPC listens on 58083');
  else if (!wallet) console.warn('  WARN no listener found on wallet RPC port 58083.');
}
assert(await tcp(58899), 'L2 RPC / WebSocket TCP listens on 58899');

if (failures.length) {
  console.error(`\nHealth check failed (${failures.length} failure${failures.length === 1 ? '' : 's'}).`);
  process.exitCode = 1;
} else {
  console.log('\nAll required health checks passed.');
}
