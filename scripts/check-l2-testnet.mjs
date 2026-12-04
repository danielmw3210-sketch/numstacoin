#!/usr/bin/env node
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { keypairFromSecret } from '../server/l2-solana/crypto.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const l1Rpc = process.env.L1_RPC_URL ?? 'http://127.0.0.1:58081/json_rpc';
const walletRpc = process.env.L1_WALLET_RPC_URL ?? 'http://127.0.0.1:58083/json_rpc';
const l2Base = process.env.L2_RPC_URL ?? 'http://127.0.0.1:58899';
const keysFile = process.env.L2_KEYS_FILE ?? path.join(os.homedir(), '.numstacoin-testnet/l2/keys.json');
const timeout = 8000;

async function request(url, options = {}) {
  const response = await fetch(url, { ...options, signal: AbortSignal.timeout(timeout) });
  const body = await response.json();
  if (!response.ok) throw new Error(`${url} returned HTTP ${response.status}: ${JSON.stringify(body)}`);
  return body;
}

async function daemonRpc(method, params = {}) {
  const body = await request(l1Rpc, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: method, method, params }),
  });
  if (body.error) throw new Error(`L1 ${method}: ${body.error.message}`);
  return body.result;
}

async function l2Rpc(method, params = []) {
  const body = await request(`${l2Base}/`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: method, method, params }),
  });
  if (body.error) throw new Error(`L2 ${method}: ${body.error.message}`);
  return body.result;
}

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

try {
  const l1 = await daemonRpc('get_block_count');
  assert(Number.isInteger(l1.count) && l1.count > 0, 'L1 testnet returned an invalid block height');
  const anchorSupport = await daemonRpc('get_l2_anchor');
  assert(anchorSupport && typeof anchorSupport.found === 'boolean', 'L1 v2 get_l2_anchor RPC is unavailable');
  console.log(`PASS L1 testnet RPC: height ${l1.count}; v2 anchor RPC available`);

  assert(await l2Rpc('getHealth') === 'ok', 'L2 JSON-RPC health check failed');
  const status = await request(`${l2Base}/api/l2/status`);
  assert(status.slotMs === 1000, `expected 1000ms L2 slots, got ${status.slotMs}`);
  assert(Number.isInteger(status.slot), 'L2 status did not include a slot');
  let blocks = [];
  const blockDeadline = Date.now() + 6000;
  while (blocks.length < 3 && Date.now() < blockDeadline) {
    blocks = await request(`${l2Base}/api/l2/blocks?limit=5`);
    if (blocks.length < 3) await new Promise((resolve) => setTimeout(resolve, 200));
  }
  assert(Array.isArray(blocks), 'L2 blocks endpoint did not return an array');
  const recent = blocks.filter((b) => Number.isInteger(b.slot)).sort((a, b) => a.slot - b.slot).slice(-3);
  assert(recent.length >= 2, 'not enough L2 blocks to verify slot cadence');
  const gaps = recent.slice(1).map((b, i) => b.time - recent[i].time);
  assert(gaps.every((ms) => ms >= 500 && ms <= 2000), `L2 slot intervals outside tolerance: ${gaps.join(', ')}ms`);
  assert(await l2Rpc('getSlot') >= status.slot, 'L2 getSlot returned an invalid slot');
  console.log(`PASS L2 RPC/slots: slot ${status.slot}; recent intervals ${gaps.join(', ')}ms`);

  const reward = 10n * 10n ** 12n;
  for (const block of recent) {
    const adminRewards = block.systemEvents.filter((event) =>
      event.reason === `admin-block-reward:${block.slot}` && BigInt(event.amount) === reward);
    assert(adminRewards.length === 1, `slot ${block.slot} did not credit exactly 10 L2-NUM to the admin`);
  }
  console.log(`PASS admin reward: exactly 10 L2-NUM (${reward} atomic units) in each checked slot`);

  const bridgeStatus = await request(`${l2Base}/api/l2/bridge/status`);
  const exits = await request(`${l2Base}/api/l2/bridge/exits`);
  const payouts = await request(`${l2Base}/api/l2/bridge/payouts`);
  assert(Array.isArray(exits) && Array.isArray(payouts), 'bridge exits/payouts endpoints are unavailable');
  assert(typeof bridgeStatus.authority === 'string' && bridgeStatus.authority.length > 0, 'bridge authority is missing');
  const backing = BigInt(bridgeStatus.deposited) - BigInt(bridgeStatus.withdrawn);
  assert(backing >= 0n && backing.toString() === bridgeStatus.backing, 'bridge backing status is inconsistent');
  const keys = JSON.parse(fs.readFileSync(keysFile, 'utf8'));
  const admin = keypairFromSecret(Buffer.from(keys.admin, 'hex'));
  const deposit = await request(`${l2Base}/api/l2/bridge/deposit-address?address=${encodeURIComponent(admin.address)}`);
  assert(typeof deposit.paymentId === 'string' && typeof deposit.l1Address === 'string' && deposit.l1Address.length > 0,
    'bridge deposit-address endpoint did not return an L1 address');
  const wallet = await request(walletRpc, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: 'wallet-height', method: 'get_height' }),
  });
  assert(!wallet.error && Number.isInteger(wallet.result?.height), 'L1 wallet RPC is not ready');
  console.log(`PASS bridge readiness: deposit address issued; exit queue/payout APIs available; backing ${backing} atomic units`);
  console.log(`INFO exit payout is anchor-gated; last anchored L2 epoch: ${bridgeStatus.lastAnchoredEpoch}`);
} catch (error) {
  console.error(`FAIL L1/L2 testnet health check: ${error.message}`);
  process.exitCode = 1;
}
