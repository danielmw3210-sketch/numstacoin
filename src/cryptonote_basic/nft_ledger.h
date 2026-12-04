// Copyright (c) 2026, The Numista Coins Project
// Portions Copyright (c) 2014-2026, The Monero Project
// See LICENSE for licensing and attribution details.

// Hardfork v2 (HF_V2_NFT_LAYER) transparent NFT ledger.
// Consensus state is derived exclusively from tx_extra NFT tags and is rebuilt from the chain on start-up.

#pragma once

#include <map>
#include <set>
#include <string>
#include <vector>

#include "cryptonote_basic/tx_extra.h"

namespace cryptonote
{
  struct nft_collection_record
  {
    crypto::public_key creator_pubkey;
    crypto::public_key mint_authority;
    uint16_t royalty_bps;
    uint64_t max_supply;     // 0 = unlimited
    uint64_t minted;         // serials issued so far (burned NFTs still count, serials are never reused)
    uint64_t burned;
    bool mutable_metadata;
    std::string name;
    uint64_t royalties_accrued; // atomic units owed to creator_pubkey from on-chain declared sales
  };

  struct nft_record
  {
    crypto::hash collection_id;
    uint64_t serial;
    uint64_t creator_nonce;
    crypto::public_key owner_pubkey;
    std::string metadata_uri;
    std::string attributes;
    uint64_t sequence;       // number of transfers so far
    bool burned;             // tombstone: the mint_id can never be minted or spent again
  };

  struct l2_anchor_record
  {
    uint64_t l2_epoch;
    uint64_t l2_slot;
    crypto::hash state_root;
    crypto::hash prev_root;
    crypto::hash checkpoint_hash;
  };

  struct bridge_exit_record
  {
    uint64_t l2_epoch;
    uint64_t amount;
    crypto::hash dest_hash;
  };

  // mint_id = SHA-256(collection_id || serial_le64 || creator_nonce_le64)
  crypto::hash get_nft_mint_id(const crypto::hash& collection_id, uint64_t serial, uint64_t creator_nonce);
  crypto::hash get_nft_collection_id(const crypto::public_key& creator, uint64_t creator_nonce);
  uint64_t get_nft_royalty(uint64_t sale_price, uint16_t royalty_bps);

  bool sign_nft_collection(tx_extra_nft_collection& op, const crypto::public_key& pub, const crypto::secret_key& sec);
  bool sign_nft_mint(tx_extra_nft_mint& op, const crypto::public_key& pub, const crypto::secret_key& sec);
  bool sign_nft_transfer(tx_extra_nft_transfer& op, const crypto::public_key& pub, const crypto::secret_key& sec);
  bool sign_nft_burn(tx_extra_nft_burn& op, const crypto::public_key& pub, const crypto::secret_key& sec);

  bool add_nft_collection_operation(std::vector<uint8_t>& tx_extra, const tx_extra_nft_collection& op);
  bool add_nft_mint_operation(std::vector<uint8_t>& tx_extra, const tx_extra_nft_mint& op);
  bool add_nft_transfer_operation(std::vector<uint8_t>& tx_extra, const tx_extra_nft_transfer& op);
  bool add_nft_burn_operation(std::vector<uint8_t>& tx_extra, const tx_extra_nft_burn& op);
  bool sign_l2_state_root(tx_extra_l2_state_root& op, const crypto::public_key& pub, const crypto::secret_key& sec);
  bool sign_bridge_exit(tx_extra_bridge_exit& op, const crypto::public_key& pub, const crypto::secret_key& sec);
  bool add_l2_state_root_operation(std::vector<uint8_t>& tx_extra, const tx_extra_l2_state_root& op);
  bool add_bridge_exit_operation(std::vector<uint8_t>& tx_extra, const tx_extra_bridge_exit& op);

  // Returns false if the extra is malformed or carries more than NFT_MAX_OPS_PER_TX operations.
  bool count_nft_operations(const std::vector<uint8_t>& tx_extra, size_t& count);

  class nft_ledger
  {
  public:
    bool apply_tx_extra(const std::vector<uint8_t>& tx_extra, std::string* error = nullptr);
    bool revert_tx_extra(const std::vector<uint8_t>& tx_extra, std::string* error = nullptr);

    bool get_collection(const crypto::hash& collection_id, nft_collection_record& record) const;
    bool get_nft(const crypto::hash& mint_id, nft_record& record) const;
    std::vector<crypto::hash> get_nfts_by_owner(const crypto::public_key& owner) const;
    bool get_l2_anchor_tip(l2_anchor_record& record) const;
    bool get_bridge_exit(const crypto::hash& exit_id, bridge_exit_record& record) const;
    size_t anchor_count() const { return m_anchors.size(); }
    size_t collection_count() const { return m_collections.size(); }
    size_t nft_count() const { return m_nfts.size(); }

  private:
    bool apply(const tx_extra_nft_collection& op, std::string* error);
    bool apply(const tx_extra_nft_mint& op, std::string* error);
    bool apply(const tx_extra_nft_transfer& op, std::string* error);
    bool apply(const tx_extra_nft_burn& op, std::string* error);
    bool apply(const tx_extra_l2_state_root& op, std::string* error);
    bool apply(const tx_extra_bridge_exit& op, std::string* error);
    bool revert(const tx_extra_nft_collection& op, std::string* error);
    bool revert(const tx_extra_nft_mint& op, std::string* error);
    bool revert(const tx_extra_nft_transfer& op, std::string* error);
    bool revert(const tx_extra_nft_burn& op, std::string* error);
    bool revert(const tx_extra_l2_state_root& op, std::string* error);
    bool revert(const tx_extra_bridge_exit& op, std::string* error);
    static bool fail(std::string* error, const char* message);

    std::map<crypto::hash, nft_collection_record> m_collections;
    std::map<crypto::hash, nft_record> m_nfts;
    std::map<crypto::public_key, std::set<crypto::hash>> m_owner_index;
    std::vector<l2_anchor_record> m_anchors;
    std::map<crypto::hash, bridge_exit_record> m_exits;
    crypto::public_key m_anchor_authority = crypto::null_pkey;
  };
}
