import powhash from 'node-powhash';
import sha3 from 'js-sha3';
import { u64le } from './crypto.js';

const MAX = (1n << 256n) - 1n;
const KAWPOW_EPOCH_LENGTH = 7500;
const seedCache = new Map([[0, Buffer.alloc(32)]]);
const { keccak_256 } = sha3;

export const POW_ALGO = 'kawpow';

function fixedHex(hex, bytes, label) {
  const value = String(hex).replace(/^0x/i, '');
  if (!new RegExp(`^[0-9a-f]{${bytes * 2}}$`, 'i').test(value)) {
    throw new Error(`${label} must be ${bytes} bytes of hexadecimal`);
  }
  return Buffer.from(value, 'hex');
}

function nonceBuffer(nonceHex) {
  const value = String(nonceHex).replace(/^0x/i, '');
  if (!/^[0-9a-f]{1,16}$/i.test(value)) throw new Error('nonce must be at most 8 bytes of hexadecimal');
  return Buffer.from(value.padStart(16, '0'), 'hex');
}

export function kawpowSeedHash(height) {
  if (!Number.isSafeInteger(height) || height < 0) throw new RangeError('KawPow height must be a non-negative safe integer');
  const epoch = Math.floor(height / KAWPOW_EPOCH_LENGTH);
  if (!seedCache.has(epoch)) {
    let seed = Buffer.alloc(32);
    for (let i = 0; i < epoch; i++) seed = Buffer.from(keccak_256.arrayBuffer(seed));
    seedCache.set(epoch, seed);
  }
  return Buffer.from(seedCache.get(epoch));
}

export function targetForDifficulty(difficulty) {
  const d = BigInt(difficulty);
  if (d < 1n) throw new RangeError('difficulty must be a positive integer');
  return MAX / d;
}

export function targetHex(difficulty) {
  return targetForDifficulty(difficulty).toString(16).padStart(64, '0');
}

export function targetBits(difficulty) {
  const target = targetForDifficulty(difficulty);
  let hex = target.toString(16);
  if (hex.length % 2) hex = `0${hex}`;
  let size = hex.length / 2;
  let mantissa = size <= 3
    ? Number(target << BigInt(8 * (3 - size)))
    : Number(target >> BigInt(8 * (size - 3)));
  if (mantissa & 0x800000) {
    mantissa >>= 8;
    size += 1;
  }
  return (size * 0x1000000 + (mantissa & 0x7fffff)).toString(16).padStart(8, '0');
}

/** Recompute the real KawPow result and mix hash using the verifier's epoch light cache. */
export function kawpowWork(headerHex, nonceHex, height) {
  const header = fixedHex(headerHex, 32, 'header hash');
  const nonce = nonceBuffer(nonceHex);
  if (!Number.isSafeInteger(height) || height < 0) throw new RangeError('KawPow height must be a non-negative safe integer');
  const [hash, mixHash] = powhash.kawpow_light(header, nonce, height);
  return { hash, mixHash };
}

export function powHash(headerHex, nonceHex, height = 0) {
  return kawpowWork(headerHex, nonceHex, height).hash;
}

/** A hash meets `difficulty` when hash * difficulty <= 2^256 - 1. */
export function meetsDifficulty(hash, difficulty) {
  const d = BigInt(difficulty);
  if (d < 1n) throw new RangeError('difficulty must be a positive integer');
  if (!Buffer.isBuffer(hash) || hash.length !== 32) throw new TypeError('hash must be a 32-byte Buffer');
  return BigInt(`0x${hash.toString('hex')}`) <= MAX / d;
}

/** Verify miner-supplied KawPow mix data and share difficulty against the job height. */
export function checkShare(headerHex, nonceHex, submittedMixHash, height, difficulty) {
  let work;
  let mixHash;
  try {
    mixHash = fixedHex(submittedMixHash, 32, 'mix hash');
    work = kawpowWork(headerHex, nonceHex, height);
  } catch (error) {
    if (error instanceof Error && /must be|nonce must be/.test(error.message)) {
      return { valid: false, error: error.message };
    }
    throw error;
  }
  if (!work.mixHash.equals(mixHash)) return { valid: false, error: 'invalid KawPow mix hash' };
  const valid = meetsDifficulty(work.hash, difficulty);
  return { valid, hash: work.hash.toString('hex'), mixHash: work.mixHash.toString('hex') };
}

/** CPU reference solver for tests; actual hash search is performed by external GPU miners. */
export function solve(headerHex, difficulty, start = 0, height = 0) {
  for (let n = start; n < start + 50_000_000; n++) {
    const nonceHex = u64le(n).toString('hex');
    const { hash } = kawpowWork(headerHex, nonceHex, height);
    if (meetsDifficulty(hash, difficulty)) return nonceHex;
  }
  return null;
}
