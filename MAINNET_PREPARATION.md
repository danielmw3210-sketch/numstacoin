# Numista Mainnet Preparation Checklist

## ✅ COMPLETED

### 1. Core Network Configuration
- [x] 2-node architecture established (Oracle + Home node)
- [x] Hardcoded Oracle seed node (79.72.95.24:48080)
- [x] Network ID synchronized for consensus
- [x] P2P networking tested and stabilized

### 2. Blockchain Consensus
- [x] Asset system integration (v17 hard fork)
- [x] Checkpoint system implemented and tested
- [x] Block reward calculations verified
- [x] Transaction validation rules enforced

### 3. Wallet & RPC
- [x] Enhanced wallet API (wallet2_api.h)
- [x] RPC server improvements
- [x] Integrated address support
- [x] Asset-aware transaction handling

### 4. Tokenomics Update
- [x] Preserve the existing emission curve until its normal Monero tail calculation reaches 0.3 NUM/minute
- [x] Set the Numista tail floor to 2 NUM per minute from that transition onward
  - Atomic units: 2,000,000,000,000 per minute
  - At a 120-second target: 4 NUM per block once the tail floor activates
  - Annual tail issuance after activation: approximately 1,051,200 NUM

### 5. Testing Infrastructure
- [x] Network topology tests (numista_network.cpp)
- [x] Checkpoint validation tests
- [x] Asset system unit tests
- [x] RPC endpoint tests

## 🔄 IN PROGRESS / TODO

### 1. Production Network Profile
**File:** `src/cryptonote_config_numista_production.h`

Configured to continue the existing chain identity and state. Genesis, network
ID, address prefixes, ports, and public keys match the existing Numista chain;
the existing data directory is retained for compatibility:
```
[x] Address prefixes, P2P/RPC/ZMQ ports, network ID, and genesis continuity
[x] Asset issuer and game fund public keys preserved
[x] `--numista-mainnet` production selector added
[ ] Back up and verify existing 1,800-block data on both nodes
[ ] Build and run consensus, sync, restart, and reorganization tests
```

### 2. Pre-Launch Verification
- [ ] Full chain sync test (oracle node)
- [ ] Secondary node sync and consensus validation
- [ ] Transaction propagation across 2-node network
- [ ] Asset issuance and transfer on mainnet
- [ ] Game backend integration test
- [ ] Stress test: Transaction throughput
- [ ] Load test: Block propagation under high network conditions

### 3. Security & Validation
- [ ] Code audit of asset system changes
- [ ] Network partition recovery test
- [ ] Double-spend prevention verification
- [ ] Orphaned block handling
- [ ] Transaction pool consistency

### 4. Deployment Checklist
- [ ] Mainnet version tag (e.g., v1.0.0)
- [ ] Release notes with breaking changes
- [ ] Seed node infrastructure finalized
- [ ] DNS bootstrap configuration
- [ ] Fallback peer list prepared
- [ ] Game backend API integration complete

### 5. Operational Readiness
- [ ] Oracle node monitoring setup
- [ ] Home node monitoring setup
- [ ] Blockchain explorer readiness
- [ ] Transaction verification tools ready
- [ ] Incident response procedures documented
- [ ] Rollback plan documented

## 🚀 Network Parameters Reference

### Current Configuration
- **Network Type:** Numista (isolated from Monero)
- **Block Time:** 120 seconds (difficulty target v2)
- **Mining Reward Cycle:** 100 blocks
- **Difficulty Window:** 720 blocks
- **Emission before Monero tail transition:** Existing curve unchanged
- **Numista tail emission:** 2 NUM per minute (4 NUM per 120-second block) once the unmodified calculation drops below 0.3 NUM/minute
- **Display Decimal Points:** 12 (1 NUM = 10^12 atomic units)

### Key Files Modified
1. `src/cryptonote_config.h` - Main configuration
2. `src/cryptonote_config_numista_production.h` - Production profile (continues existing chain)
3. `src/cryptonote_core/blockchain.cpp` - Consensus rules
4. `src/p2p/net_node.inl` - P2P networking
5. `src/wallet/wallet2_api.h` - Wallet integration

### Consensus Rules
- Asset system v17 hard fork
- Checkpoint validation
- Block reward scaling
- Transaction validation with asset support

## 📋 Next Steps

1. **Complete Production Profile:**
   - Define production network parameters
   - Set up production asset issuer and game fund keys
   - Configure bootstrap and seed nodes

2. **Finalization Tests:**
   - Run complete mainnet simulation
   - Validate both nodes can maintain consensus
   - Test asset operations on mainnet

3. **Launch Preparation:**
   - Freeze code changes (only critical hotfixes)
   - Build release binaries
   - Prepare monitoring and alerting
   - Brief operations team

## 📞 Network Contact Info

**Oracle Node:** 79.72.95.24:48080  
**Configuration:** 2-node consensus network

---
**Last Updated:** 2026-11-28  
**Status:** Ready for production profile completion
