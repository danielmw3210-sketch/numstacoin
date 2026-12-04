# Stamina System for Numista Game

## Overview

The Stamina System is a blockchain-integrated game mechanic that tracks player stamina for in-game actions. Stamina is a limited resource that players consume when performing game actions and regenerates over time (per block).

## Configuration

### Default Values

- **Maximum Stamina**: 100
- **Regeneration Rate**: 1 stamina per block (~2 minutes assuming 120-second block time)
- **Action Costs**:
  - Plot Purchase: 10 stamina
  - Event Encounter: 5 stamina
  - Discovery: 3 stamina
  - Asset Transfer: 2 stamina

These values can be customized in [stamina_system.h](src/cryptonote_core/stamina_system.h):

```cpp
static constexpr uint64_t MAX_STAMINA = 100;
static constexpr uint64_t STAMINA_REGEN_PER_BLOCK = 1;
static constexpr uint64_t PLOT_PURCHASE_COST = 10;
static constexpr uint64_t EVENT_ENCOUNTER_COST = 5;
static constexpr uint64_t DISCOVERY_COST = 3;
static constexpr uint64_t ASSET_TRANSFER_COST = 2;
```

## Architecture

### Components

1. **StaminaSystem** (`stamina_system.h` / `stamina_system.cpp`)
   - Core stamina tracking and management
   - Handles player registration, stamina consumption, and regeneration
   - Thread-safe serialization/deserialization

2. **Blockchain Integration** (`blockchain.h` / `blockchain.cpp`)
   - Integrates stamina system with blockchain consensus
   - Regenerates stamina when blocks are added
   - Provides public API for checking and consuming stamina

### Player Stamina Structure

```cpp
struct PlayerStamina {
  std::string username;           // Player's registered username
  uint64_t current_stamina;       // Current stamina amount
  uint64_t max_stamina;           // Maximum stamina cap
  uint64_t last_regen_height;     // Last block height stamina was regenerated
  uint64_t total_stamina_used;    // Lifetime stamina consumption (analytics)
};
```

## Usage

### From Game Backend

The stamina system is integrated into the Blockchain class and can be accessed through wallet RPC:

#### Check Player Stamina

```cpp
const Blockchain& blockchain = get_blockchain();
const StaminaSystem& stamina = blockchain.get_stamina_system();

StaminaSystem::PlayerStamina player_stamina = stamina.get_player_stamina("player_username");
std::cout << "Current stamina: " << player_stamina.current_stamina << std::endl;
```

#### Check if Action is Possible

```cpp
Blockchain& blockchain = get_blockchain();
bool can_act = blockchain.can_perform_stamina_action("player_username", "plot_purchase");
if (can_act) {
  // Player has enough stamina
}
```

#### Consume Stamina

```cpp
Blockchain& blockchain = get_blockchain();
bool success = blockchain.consume_player_stamina("player_username", "plot_purchase");
if (success) {
  // Stamina was consumed
  // Now process the game action
} else {
  // Player doesn't have enough stamina
}
```

### Extending Stamina Costs

To add new action types, modify `StaminaSystem::get_action_cost()`:

```cpp
uint64_t StaminaSystem::get_action_cost(const std::string& action_type) const {
  if (action_type == "plot_purchase") {
    return PLOT_PURCHASE_COST;
  } else if (action_type == "new_action") {
    return 15;  // Add your custom cost here
  }
  return 0;  // Unknown action
}
```

And add a constant:

```cpp
static constexpr uint64_t NEW_ACTION_COST = 15;
```

## Stamina Regeneration

Stamina automatically regenerates when new blocks are added to the blockchain:

1. **Per-Block Regeneration**: Each block awards `STAMINA_REGEN_PER_BLOCK` stamina to all players
2. **Tracking**: Each player's `last_regen_height` is updated to prevent duplicate regeneration
3. **Capping**: Stamina never exceeds `max_stamina`

**Formula**: 
```
new_stamina = min(current_stamina + (blocks_passed × STAMINA_REGEN_PER_BLOCK), max_stamina)
```

**Example**:
- Player starts with 100/100 stamina
- Spends 50 stamina on an action → 50/100
- 20 blocks pass → 50 + (20 × 1) = 70/100 stamina
- 50 blocks pass → min(70 + 50, 100) = 100/100 stamina (capped)

## Integration with Numista Assets

When a player attempts an asset operation (mint, transfer, etc.) that requires stamina:

1. Backend calls `can_perform_stamina_action()` before proceeding
2. If stamina check passes, process the asset operation
3. Call `consume_player_stamina()` to deduct stamina
4. Submit the asset transaction through wallet RPC

```cpp
// Game backend pseudocode
if (blockchain.can_perform_stamina_action(username, "asset_transfer")) {
  if (blockchain.consume_player_stamina(username, "asset_transfer")) {
    // Now call wallet RPC to perform the actual transfer
    wallet_rpc.numista_asset_operation({
      "action": "transfer",
      "asset_id": asset_id,
      "recipient_username": recipient,
      "amount": amount
    });
  }
}
```

## State Persistence

Stamina state is managed in-memory during blockchain runtime. For long-term persistence:

1. **Serialize** stamina state: `std::vector<uint8_t> data = stamina_system.serialize();`
2. **Store** in database or snapshot
3. **Deserialize** on restart: `stamina_system.deserialize(data);`

The serialization format includes:
- Player count (uint32)
- For each player:
  - Username length (uint16) + username data
  - Current stamina (uint64)
  - Max stamina (uint64)
  - Last regen height (uint64)
  - Total stamina used (uint64)

## Thread Safety

The stamina system operations are protected by the blockchain's critical section lock (`m_blockchain_lock`). All public methods in Blockchain that access the stamina system automatically acquire this lock.

## Testing

Basic stamina operations can be tested in `tests/` directory by:

1. Creating a test Blockchain instance
2. Registering test players with `get_stamina_system().register_player()`
3. Simulating block additions and stamina checks
4. Verifying serialization/deserialization

## Future Enhancements

Potential improvements for the stamina system:

1. **Stamina Boosts**: Temporary multipliers to stamina regen or storage
2. **Stamina Potions**: Consumable items that instantly restore stamina
3. **Dynamic Costs**: Action costs that vary by game events or player level
4. **Stamina Events**: Special events that grant bonus stamina
5. **Leaderboards**: Track players with highest stamina usage
6. **RPC Methods**: Add dedicated wallet RPC endpoints for stamina queries

## Troubleshooting

### Stamina Not Regenerating

**Cause**: Blocks are not being added to the blockchain
**Solution**: Verify the daemon is running and mining/syncing blocks

### Stamina Consumption Failed

**Cause**: Player registered but stamina not initialized
**Solution**: Call `register_player()` with current block height before first action

### Serialization Errors

**Cause**: Malformed serialized data or version mismatch
**Solution**: Verify data integrity before deserialization

## References

- [Stamina System Header](src/cryptonote_core/stamina_system.h)
- [Stamina System Implementation](src/cryptonote_core/stamina_system.cpp)
- [Blockchain Integration](src/cryptonote_core/blockchain.h)
- [Game Developer Guide](gamedev.md)
- [Numista Assets Protocol](docs/WORLDTYCOON_NUMISTA_RPC_ADAPTER.md)
