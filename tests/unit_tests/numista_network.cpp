// Copyright (c) 2026, The Numista Coins Project
// See LICENSE for licensing and attribution details.

#include <cstring>

#include "gtest/gtest.h"

#include "cryptonote_config.h"

namespace
{
  bool same_uuid(const boost::uuids::uuid& a, const boost::uuids::uuid& b)
  {
    return std::memcmp(&a, &b, sizeof(boost::uuids::uuid)) == 0;
  }
}

TEST(numista_network, every_network_has_a_distinct_identity)
{
  using namespace cryptonote;
  const network_type nettypes[] = { MAINNET, TESTNET, STAGENET, NUMISTA_TESTNET };
  const size_t count = sizeof(nettypes) / sizeof(nettypes[0]);

  // P2P handshakes compare NETWORK_ID, so two networks sharing an identity
  // would accept each other's peers and only fail later during sync.
  for (size_t i = 0; i < count; ++i)
  {
    for (size_t j = i + 1; j < count; ++j)
    {
      EXPECT_FALSE(same_uuid(get_config(nettypes[i]).NETWORK_ID, get_config(nettypes[j]).NETWORK_ID));
      EXPECT_NE(get_config(nettypes[i]).P2P_DEFAULT_PORT, get_config(nettypes[j]).P2P_DEFAULT_PORT);
    }
  }
}
