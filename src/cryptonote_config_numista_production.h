// Copyright (c) 2026, The Numista Coins Project
// See LICENSE for licensing and attribution details.

#pragma once

#include <cstdint>
#include <string>
#include <boost/uuid/uuid.hpp>

namespace config
{
  namespace numista_production
  {
    // This production profile deliberately continues the existing Numista
    // chain so the current database, addresses, assets, and peer identity work.
    static const bool CONFIGURED = true;
    static const uint64_t CRYPTONOTE_PUBLIC_ADDRESS_BASE58_PREFIX = 153;
    static const uint64_t CRYPTONOTE_PUBLIC_INTEGRATED_ADDRESS_BASE58_PREFIX = 154;
    static const uint64_t CRYPTONOTE_PUBLIC_SUBADDRESS_BASE58_PREFIX = 163;
    static const uint16_t P2P_DEFAULT_PORT = 48080;
    static const uint16_t RPC_DEFAULT_PORT = 48081;
    static const uint16_t ZMQ_RPC_DEFAULT_PORT = 48082;
    static const boost::uuids::uuid NETWORK_ID = {{
      0x4e, 0x55, 0x4d, 0x49, 0x53, 0x54, 0x41, 0x00,
      0x54, 0x45, 0x53, 0x54, 0x00, 0x00, 0x00, 0x01
    }};
    static const std::string GENESIS_TX = "013c01ff0001ffffffffffff03029b2e4c0281c0b02e7c53291a94d1d0cbff8883f8024f5142ee494ffbbd08807121017767aafcde9be00dcfd098715ebcf7f410daebc582fda69d24a28e9d0bc890d1";
    static const uint32_t GENESIS_NONCE = 10004;
    static const uint8_t NUMISTA_ASSET_HARD_FORK_VERSION = 17;
    static const uint64_t NUMISTA_ASSET_HARD_FORK_HEIGHT = 1;
    static const char NUMISTA_ASSET_ISSUER_PUBLIC_KEY_HEX[] = "c98dc334ccfb8ecfc6f40557823b7702dbe3caaa1202d50eb84424925748e30d";
    static const char NUMISTA_GAME_FUND_SPEND_PUBLIC_KEY_HEX[] = "9ac8784a300bc03bb751edbb0365b91526eb7f33d7320ebf7bdc14bee4d3f101";
    static const char NUMISTA_GAME_FUND_VIEW_PUBLIC_KEY_HEX[] = "b688ceaac41f702fc80a7f3b9628457334744ae153ae7f2765e412c392c58f4f";
    static const uint64_t NUMISTA_GAME_FUND_REWARD = 500000000;
  }
}
