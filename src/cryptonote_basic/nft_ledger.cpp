// Copyright (c) 2026, The Numista Coins Project
// Portions Copyright (c) 2014-2026, The Monero Project
// See LICENSE for licensing and attribution details.

#include "nft_ledger.h"

#include <algorithm>
#include <cstring>
#include <sstream>

#include "serialization/binary_archive.h"
#include "serialization/string.h"
#include "crypto/crypto.h"
#include "cryptonote_basic/cryptonote_format_utils.h"

namespace cryptonote
{
  namespace
  {
    constexpr char DOMAIN_COLLECTION[] = "NumistaNFTCollectionV1";
    constexpr char DOMAIN_MINT[] = "NumistaNFTMintV1";
    constexpr char DOMAIN_TRANSFER[] = "NumistaNFTTransferV1";
    constexpr char DOMAIN_BURN[] = "NumistaNFTBurnV1";
    constexpr char DOMAIN_L2_ROOT[] = "NumistaL2StateRootV1";
    constexpr char DOMAIN_EXIT[] = "NumistaBridgeExitV1";

    // Minimal self-contained SHA-256 (FIPS 180-4) so mint ids match the L2 node's crypto.createHash('sha256').
    struct sha256_ctx
    {
      uint32_t h[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
      uint8_t buf[64];
      size_t buf_len = 0;
      uint64_t total = 0;

      static uint32_t rotr(uint32_t x, int n) { return (x >> n) | (x << (32 - n)); }

      void block(const uint8_t* p)
      {
        static const uint32_t k[64] = {
          0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
          0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
          0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
          0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
          0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
          0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
          0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
          0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2};
        uint32_t w[64];
        for (int i = 0; i < 16; ++i)
          w[i] = (uint32_t(p[4*i]) << 24) | (uint32_t(p[4*i+1]) << 16) | (uint32_t(p[4*i+2]) << 8) | p[4*i+3];
        for (int i = 16; i < 64; ++i)
        {
          const uint32_t s0 = rotr(w[i-15], 7) ^ rotr(w[i-15], 18) ^ (w[i-15] >> 3);
          const uint32_t s1 = rotr(w[i-2], 17) ^ rotr(w[i-2], 19) ^ (w[i-2] >> 10);
          w[i] = w[i-16] + s0 + w[i-7] + s1;
        }
        uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
        for (int i = 0; i < 64; ++i)
        {
          const uint32_t t1 = hh + (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) + ((e & f) ^ (~e & g)) + k[i] + w[i];
          const uint32_t t2 = (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
          hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
      }

      void update(const uint8_t* data, size_t len)
      {
        total += len;
        while (len--)
        {
          buf[buf_len++] = *data++;
          if (buf_len == 64) { block(buf); buf_len = 0; }
        }
      }

      void finish(uint8_t out[32])
      {
        const uint64_t bits = total * 8;
        const uint8_t pad = 0x80;
        update(&pad, 1);
        const uint8_t zero = 0;
        while (buf_len != 56)
          update(&zero, 1);
        uint8_t len_be[8];
        for (int i = 0; i < 8; ++i)
          len_be[i] = uint8_t(bits >> (56 - 8 * i));
        update(len_be, 8);
        for (int i = 0; i < 8; ++i)
        {
          out[4*i] = uint8_t(h[i] >> 24); out[4*i+1] = uint8_t(h[i] >> 16);
          out[4*i+2] = uint8_t(h[i] >> 8); out[4*i+3] = uint8_t(h[i]);
        }
      }
    };

    void put_le64(uint8_t* out, uint64_t v)
    {
      for (int i = 0; i < 8; ++i)
        out[i] = uint8_t(v >> (8 * i));
    }

    template<typename T>
    bool signing_hash(const char* domain, const T& op, crypto::hash& hash)
    {
      std::ostringstream stream;
      binary_archive<true> archive(stream);
      std::string domain_str(domain);
      T copy = op;
      copy.signature = {};
      if (!::do_serialize(archive, domain_str) || !::do_serialize(archive, copy))
        return false;
      const std::string data = stream.str();
      hash = crypto::cn_fast_hash(data.data(), data.size());
      return true;
    }

    template<typename T>
    bool sign_op(const char* domain, T& op, const crypto::public_key& pub, const crypto::secret_key& sec)
    {
      crypto::hash hash;
      if (!crypto::check_key(pub) || !signing_hash(domain, op, hash))
        return false;
      crypto::generate_signature(hash, pub, sec, op.signature);
      return true;
    }

    template<typename T>
    bool verify_op(const char* domain, const T& op, const crypto::public_key& signer)
    {
      crypto::hash hash;
      return crypto::check_key(signer) && signing_hash(domain, op, hash)
        && crypto::check_signature(hash, signer, op.signature);
    }

    template<typename T>
    bool add_op(std::vector<uint8_t>& tx_extra, uint8_t tag, const T& op)
    {
      std::ostringstream stream;
      binary_archive<true> archive(stream);
      T copy = op;
      if (!::do_serialize(archive, tag) || !::do_serialize(archive, copy))
        return false;
      const std::string data = stream.str();
      tx_extra.insert(tx_extra.end(), data.begin(), data.end());
      return true;
    }

    bool printable(const std::string& s, size_t max_size, bool allow_empty)
    {
      if ((s.empty() && !allow_empty) || s.size() > max_size)
        return false;
      return std::all_of(s.begin(), s.end(), [](unsigned char c) { return c >= 0x20 && c != 0x7f; });
    }
  }

  crypto::hash get_nft_mint_id(const crypto::hash& collection_id, uint64_t serial, uint64_t creator_nonce)
  {
    uint8_t data[48];
    std::memcpy(data, collection_id.data, 32);
    put_le64(data + 32, serial);
    put_le64(data + 40, creator_nonce);
    sha256_ctx ctx;
    ctx.update(data, sizeof(data));
    crypto::hash out;
    ctx.finish(reinterpret_cast<uint8_t*>(out.data));
    return out;
  }

  crypto::hash get_nft_collection_id(const crypto::public_key& creator, uint64_t creator_nonce)
  {
    uint8_t data[sizeof(DOMAIN_COLLECTION) - 1 + 32 + 8];
    std::memcpy(data, DOMAIN_COLLECTION, sizeof(DOMAIN_COLLECTION) - 1);
    std::memcpy(data + sizeof(DOMAIN_COLLECTION) - 1, creator.data, 32);
    put_le64(data + sizeof(DOMAIN_COLLECTION) - 1 + 32, creator_nonce);
    sha256_ctx ctx;
    ctx.update(data, sizeof(data));
    crypto::hash out;
    ctx.finish(reinterpret_cast<uint8_t*>(out.data));
    return out;
  }

  uint64_t get_nft_royalty(uint64_t sale_price, uint16_t royalty_bps)
  {
    return static_cast<uint64_t>((static_cast<unsigned __int128>(sale_price) * royalty_bps) / 10000);
  }

  bool sign_nft_collection(tx_extra_nft_collection& op, const crypto::public_key& pub, const crypto::secret_key& sec) { return sign_op(DOMAIN_COLLECTION, op, pub, sec); }
  bool sign_nft_mint(tx_extra_nft_mint& op, const crypto::public_key& pub, const crypto::secret_key& sec) { return sign_op(DOMAIN_MINT, op, pub, sec); }
  bool sign_nft_transfer(tx_extra_nft_transfer& op, const crypto::public_key& pub, const crypto::secret_key& sec) { return sign_op(DOMAIN_TRANSFER, op, pub, sec); }
  bool sign_nft_burn(tx_extra_nft_burn& op, const crypto::public_key& pub, const crypto::secret_key& sec) { return sign_op(DOMAIN_BURN, op, pub, sec); }

  bool add_nft_collection_operation(std::vector<uint8_t>& e, const tx_extra_nft_collection& op) { return add_op(e, TX_EXTRA_TAG_NFT_COLLECTION, op); }
  bool add_nft_mint_operation(std::vector<uint8_t>& e, const tx_extra_nft_mint& op) { return add_op(e, TX_EXTRA_TAG_NFT_MINT, op); }
  bool add_nft_transfer_operation(std::vector<uint8_t>& e, const tx_extra_nft_transfer& op) { return add_op(e, TX_EXTRA_TAG_NFT_TRANSFER, op); }
  bool add_nft_burn_operation(std::vector<uint8_t>& e, const tx_extra_nft_burn& op) { return add_op(e, TX_EXTRA_TAG_NFT_BURN, op); }

  bool sign_l2_state_root(tx_extra_l2_state_root& op, const crypto::public_key& pub, const crypto::secret_key& sec) { return sign_op(DOMAIN_L2_ROOT, op, pub, sec); }
  bool sign_bridge_exit(tx_extra_bridge_exit& op, const crypto::public_key& pub, const crypto::secret_key& sec) { return sign_op(DOMAIN_EXIT, op, pub, sec); }
  bool add_l2_state_root_operation(std::vector<uint8_t>& e, const tx_extra_l2_state_root& op) { return add_op(e, TX_EXTRA_TAG_L2_STATE_ROOT, op); }
  bool add_bridge_exit_operation(std::vector<uint8_t>& e, const tx_extra_bridge_exit& op) { return add_op(e, TX_EXTRA_TAG_BRIDGE_EXIT, op); }

  bool count_nft_operations(const std::vector<uint8_t>& tx_extra, size_t& count)
  {
    std::vector<tx_extra_field> fields;
    if (!parse_tx_extra(tx_extra, fields))
      return false;
    count = 0;
    for (const tx_extra_field& f : fields)
    {
      const std::type_info& t = f.type();
      if (t == typeid(tx_extra_nft_collection) || t == typeid(tx_extra_nft_mint)
        || t == typeid(tx_extra_nft_transfer) || t == typeid(tx_extra_nft_burn)
        || t == typeid(tx_extra_l2_state_root) || t == typeid(tx_extra_bridge_exit))
        ++count;
    }
    return count <= NFT_MAX_OPS_PER_TX;
  }

  bool nft_ledger::fail(std::string* error, const char* message)
  {
    if (error)
      *error = message;
    return false;
  }

  bool nft_ledger::apply(const tx_extra_nft_collection& op, std::string* error)
  {
    if (op.version != 1)
      return fail(error, "Unsupported NFT collection version");
    if (!printable(op.name, NFT_MAX_NAME_SIZE, false))
      return fail(error, "Invalid collection name");
    if (op.royalty_bps > NFT_MAX_ROYALTY_BPS)
      return fail(error, "royalty_bps exceeds 10000");
    if (op.mutable_metadata > 1)
      return fail(error, "Invalid mutable_metadata flag");
    if (!crypto::check_key(op.creator_pubkey) || !crypto::check_key(op.mint_authority))
      return fail(error, "Invalid creator or mint authority key");
    if (op.collection_id != get_nft_collection_id(op.creator_pubkey, op.creator_nonce))
      return fail(error, "collection_id does not match creator and nonce");
    if (m_collections.count(op.collection_id))
      return fail(error, "Duplicate NFT collection");
    if (!verify_op(DOMAIN_COLLECTION, op, op.creator_pubkey))
      return fail(error, "Invalid collection creator signature");

    m_collections[op.collection_id] = {op.creator_pubkey, op.mint_authority, op.royalty_bps, op.max_supply, 0, 0,
      op.mutable_metadata != 0, op.name, 0};
    return true;
  }

  bool nft_ledger::apply(const tx_extra_nft_mint& op, std::string* error)
  {
    if (op.version != 1)
      return fail(error, "Unsupported NFT mint version");
    const auto col = m_collections.find(op.collection_id);
    if (col == m_collections.end())
      return fail(error, "Mint into unknown collection");
    nft_collection_record& c = col->second;
    if (op.mint_id != get_nft_mint_id(op.collection_id, op.serial, op.creator_nonce))
      return fail(error, "mint_id does not match collection, serial and nonce");
    if (m_nfts.count(op.mint_id))
      return fail(error, "Duplicate NFT mint");
    if (op.serial != c.minted)
      return fail(error, "NFT serial must equal the collection's next serial");
    if (c.max_supply && c.minted >= c.max_supply)
      return fail(error, "Collection max supply reached");
    if (!crypto::check_key(op.owner_pubkey))
      return fail(error, "Invalid NFT owner key");
    if (!printable(op.metadata_uri, NFT_MAX_METADATA_URI_SIZE, false))
      return fail(error, "Invalid metadata URI");
    if (!printable(op.attributes, NFT_MAX_ATTRIBUTES_SIZE, true))
      return fail(error, "Invalid attributes");
    if (!verify_op(DOMAIN_MINT, op, c.mint_authority))
      return fail(error, "Unauthorized collection mint");

    m_nfts[op.mint_id] = {op.collection_id, op.serial, op.creator_nonce, op.owner_pubkey, op.metadata_uri, op.attributes, 0, false};
    m_owner_index[op.owner_pubkey].insert(op.mint_id);
    ++c.minted;
    return true;
  }

  bool nft_ledger::apply(const tx_extra_nft_transfer& op, std::string* error)
  {
    if (op.version != 1)
      return fail(error, "Unsupported NFT transfer version");
    const auto it = m_nfts.find(op.mint_id);
    if (it == m_nfts.end())
      return fail(error, "Transfer of unknown NFT");
    nft_record& n = it->second;
    if (n.burned)
      return fail(error, "Transfer of burned NFT");
    if (n.owner_pubkey != op.from_pubkey)
      return fail(error, "Transfer sender is not the NFT owner");
    if (op.sequence != n.sequence)
      return fail(error, "Stale or replayed NFT transfer sequence");
    if (!crypto::check_key(op.to_pubkey) || op.to_pubkey == op.from_pubkey)
      return fail(error, "Invalid NFT transfer recipient");
    if (!verify_op(DOMAIN_TRANSFER, op, op.from_pubkey))
      return fail(error, "Invalid NFT owner signature");

    nft_collection_record& c = m_collections.at(n.collection_id);
    const uint64_t royalty = get_nft_royalty(op.sale_price, c.royalty_bps);
    if (c.royalties_accrued > UINT64_MAX - royalty)
      return fail(error, "Royalty accumulator overflow");
    c.royalties_accrued += royalty;

    m_owner_index[op.from_pubkey].erase(op.mint_id);
    if (m_owner_index[op.from_pubkey].empty())
      m_owner_index.erase(op.from_pubkey);
    m_owner_index[op.to_pubkey].insert(op.mint_id);
    n.owner_pubkey = op.to_pubkey;
    ++n.sequence;
    return true;
  }

  bool nft_ledger::apply(const tx_extra_nft_burn& op, std::string* error)
  {
    if (op.version != 1)
      return fail(error, "Unsupported NFT burn version");
    const auto it = m_nfts.find(op.mint_id);
    if (it == m_nfts.end())
      return fail(error, "Burn of unknown NFT");
    nft_record& n = it->second;
    if (n.burned)
      return fail(error, "NFT already burned");
    if (n.owner_pubkey != op.owner_pubkey)
      return fail(error, "Burn signer is not the NFT owner");
    if (op.sequence != n.sequence)
      return fail(error, "Stale NFT burn sequence");
    if (!verify_op(DOMAIN_BURN, op, op.owner_pubkey))
      return fail(error, "Invalid NFT owner signature");

    n.burned = true;
    m_owner_index[op.owner_pubkey].erase(op.mint_id);
    if (m_owner_index[op.owner_pubkey].empty())
      m_owner_index.erase(op.owner_pubkey);
    ++m_collections.at(n.collection_id).burned;
    return true;
  }

  bool nft_ledger::apply(const tx_extra_l2_state_root& op, std::string* error)
  {
    if (op.version != 1)
      return fail(error, "Unsupported L2 state root version");
    const bool first = m_anchors.empty();
    if (!crypto::check_key(op.authority) || (!first && op.authority != m_anchor_authority))
      return fail(error, "L2 anchor signed by an unregistered authority");
    if (first ? op.prev_root != crypto::null_hash : op.prev_root != m_anchors.back().state_root)
      return fail(error, "L2 anchor prev_root does not extend the anchored chain");
    if (!first && (op.l2_epoch != m_anchors.back().l2_epoch + 1 || op.l2_slot <= m_anchors.back().l2_slot))
      return fail(error, "L2 anchor epoch/slot must strictly advance");
    if (!verify_op(DOMAIN_L2_ROOT, op, op.authority))
      return fail(error, "Invalid L2 anchor signature");
    if (first)
      m_anchor_authority = op.authority;
    m_anchors.push_back({op.l2_epoch, op.l2_slot, op.state_root, op.prev_root, op.checkpoint_hash});
    return true;
  }

  bool nft_ledger::apply(const tx_extra_bridge_exit& op, std::string* error)
  {
    if (op.version != 1)
      return fail(error, "Unsupported bridge exit version");
    if (m_anchors.empty() || op.authority != m_anchor_authority)
      return fail(error, "Bridge exit signed by an unregistered authority");
    if (op.l2_epoch > m_anchors.back().l2_epoch)
      return fail(error, "Bridge exit references an epoch that is not anchored yet");
    if (m_exits.count(op.exit_id))
      return fail(error, "Bridge exit already settled");
    if (!op.amount)
      return fail(error, "Bridge exit amount is zero");
    if (!verify_op(DOMAIN_EXIT, op, op.authority))
      return fail(error, "Invalid bridge exit signature");
    m_exits[op.exit_id] = {op.l2_epoch, op.amount, op.dest_hash};
    return true;
  }

  bool nft_ledger::apply_tx_extra(const std::vector<uint8_t>& tx_extra, std::string* error)
  {
    if (error)
      error->clear();
    std::vector<tx_extra_field> fields;
    if (!parse_tx_extra(tx_extra, fields))
      return fail(error, "Malformed transaction extra");
    size_t count = 0;
    if (!count_nft_operations(tx_extra, count))
      return fail(error, "Too many NFT operations in one transaction");
    // Operations apply in tx_extra order; a failing operation aborts the tx and the caller discards its candidate ledger.
    for (const tx_extra_field& f : fields)
    {
      bool ok = true;
      if (const auto* op = boost::get<tx_extra_nft_collection>(&f)) ok = apply(*op, error);
      else if (const auto* op = boost::get<tx_extra_nft_mint>(&f)) ok = apply(*op, error);
      else if (const auto* op = boost::get<tx_extra_nft_transfer>(&f)) ok = apply(*op, error);
      else if (const auto* op = boost::get<tx_extra_nft_burn>(&f)) ok = apply(*op, error);
      else if (const auto* op = boost::get<tx_extra_l2_state_root>(&f)) ok = apply(*op, error);
      else if (const auto* op = boost::get<tx_extra_bridge_exit>(&f)) ok = apply(*op, error);
      if (!ok)
        return false;
    }
    return true;
  }

  bool nft_ledger::revert(const tx_extra_nft_collection& op, std::string* error)
  {
    const auto it = m_collections.find(op.collection_id);
    if (it == m_collections.end() || it->second.minted != 0)
      return fail(error, "Cannot undo collection creation");
    m_collections.erase(it);
    return true;
  }

  bool nft_ledger::revert(const tx_extra_nft_mint& op, std::string* error)
  {
    const auto it = m_nfts.find(op.mint_id);
    const auto col = m_collections.find(op.collection_id);
    if (it == m_nfts.end() || col == m_collections.end() || it->second.sequence != 0
      || it->second.burned || it->second.owner_pubkey != op.owner_pubkey || col->second.minted != op.serial + 1)
      return fail(error, "Cannot undo NFT mint");
    m_owner_index[op.owner_pubkey].erase(op.mint_id);
    if (m_owner_index[op.owner_pubkey].empty())
      m_owner_index.erase(op.owner_pubkey);
    m_nfts.erase(it);
    --col->second.minted;
    return true;
  }

  bool nft_ledger::revert(const tx_extra_nft_transfer& op, std::string* error)
  {
    const auto it = m_nfts.find(op.mint_id);
    if (it == m_nfts.end() || it->second.burned || it->second.owner_pubkey != op.to_pubkey || it->second.sequence != op.sequence + 1)
      return fail(error, "Cannot undo NFT transfer");
    nft_collection_record& c = m_collections.at(it->second.collection_id);
    const uint64_t royalty = get_nft_royalty(op.sale_price, c.royalty_bps);
    if (c.royalties_accrued < royalty)
      return fail(error, "Cannot undo royalty accrual");
    c.royalties_accrued -= royalty;
    m_owner_index[op.to_pubkey].erase(op.mint_id);
    if (m_owner_index[op.to_pubkey].empty())
      m_owner_index.erase(op.to_pubkey);
    m_owner_index[op.from_pubkey].insert(op.mint_id);
    it->second.owner_pubkey = op.from_pubkey;
    --it->second.sequence;
    return true;
  }

  bool nft_ledger::revert(const tx_extra_nft_burn& op, std::string* error)
  {
    const auto it = m_nfts.find(op.mint_id);
    if (it == m_nfts.end() || !it->second.burned || it->second.owner_pubkey != op.owner_pubkey)
      return fail(error, "Cannot undo NFT burn");
    it->second.burned = false;
    m_owner_index[op.owner_pubkey].insert(op.mint_id);
    --m_collections.at(it->second.collection_id).burned;
    return true;
  }

  bool nft_ledger::revert(const tx_extra_l2_state_root& op, std::string* error)
  {
    if (m_anchors.empty() || m_anchors.back().state_root != op.state_root || m_anchors.back().l2_epoch != op.l2_epoch)
      return fail(error, "Cannot undo L2 anchor");
    m_anchors.pop_back();
    if (m_anchors.empty())
      m_anchor_authority = crypto::null_pkey;
    return true;
  }

  bool nft_ledger::revert(const tx_extra_bridge_exit& op, std::string* error)
  {
    if (!m_exits.erase(op.exit_id))
      return fail(error, "Cannot undo bridge exit");
    return true;
  }

  bool nft_ledger::get_l2_anchor_tip(l2_anchor_record& record) const
  {
    if (m_anchors.empty())
      return false;
    record = m_anchors.back();
    return true;
  }

  bool nft_ledger::get_bridge_exit(const crypto::hash& exit_id, bridge_exit_record& record) const
  {
    const auto it = m_exits.find(exit_id);
    if (it == m_exits.end())
      return false;
    record = it->second;
    return true;
  }

  bool nft_ledger::revert_tx_extra(const std::vector<uint8_t>& tx_extra, std::string* error)
  {
    if (error)
      error->clear();
    std::vector<tx_extra_field> fields;
    if (!parse_tx_extra(tx_extra, fields))
      return fail(error, "Malformed transaction extra");
    for (auto f = fields.rbegin(); f != fields.rend(); ++f)
    {
      bool ok = true;
      if (const auto* op = boost::get<tx_extra_nft_collection>(&*f)) ok = revert(*op, error);
      else if (const auto* op = boost::get<tx_extra_nft_mint>(&*f)) ok = revert(*op, error);
      else if (const auto* op = boost::get<tx_extra_nft_transfer>(&*f)) ok = revert(*op, error);
      else if (const auto* op = boost::get<tx_extra_nft_burn>(&*f)) ok = revert(*op, error);
      else if (const auto* op = boost::get<tx_extra_l2_state_root>(&*f)) ok = revert(*op, error);
      else if (const auto* op = boost::get<tx_extra_bridge_exit>(&*f)) ok = revert(*op, error);
      if (!ok)
        return false;
    }
    return true;
  }

  bool nft_ledger::get_collection(const crypto::hash& collection_id, nft_collection_record& record) const
  {
    const auto it = m_collections.find(collection_id);
    if (it == m_collections.end())
      return false;
    record = it->second;
    return true;
  }

  bool nft_ledger::get_nft(const crypto::hash& mint_id, nft_record& record) const
  {
    const auto it = m_nfts.find(mint_id);
    if (it == m_nfts.end())
      return false;
    record = it->second;
    return true;
  }

  std::vector<crypto::hash> nft_ledger::get_nfts_by_owner(const crypto::public_key& owner) const
  {
    const auto it = m_owner_index.find(owner);
    if (it == m_owner_index.end())
      return {};
    return std::vector<crypto::hash>(it->second.begin(), it->second.end());
  }
}
