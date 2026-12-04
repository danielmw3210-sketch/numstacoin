# Numista Stamina Game Integration Guide

## Overview

Your Numista Coins blockchain has been successfully upgraded with a **Stamina System**! This is a game mechanic that limits player actions based on a regenerating stamina resource.

## What's New

### Files Added/Modified

#### Core Implementation
1. **[`src/cryptonote_core/stamina_system.h`](src/cryptonote_core/stamina_system.h)** - Stamina system header with API
2. **[`src/cryptonote_core/stamina_system.cpp`](src/cryptonote_core/stamina_system.cpp)** - Stamina system implementation
3. **[`src/cryptonote_core/blockchain.h`](src/cryptonote_core/blockchain.h)** - Added stamina integration
4. **[`src/cryptonote_core/blockchain.cpp`](src/cryptonote_core/blockchain.cpp)** - Added stamina methods

#### Documentation & Examples
5. **[`STAMINA_SYSTEM.md`](STAMINA_SYSTEM.md)** - Complete stamina system documentation
6. **[`STAMINA_EXAMPLE.cpp`](STAMINA_EXAMPLE.cpp)** - Game backend integration example
7. **[`tests/stamina_test.cpp`](tests/stamina_test.cpp)** - Unit tests for stamina system
8. **[`src/cryptonote_core/CMakeLists.txt`](src/cryptonote_core/CMakeLists.txt)** - Build configuration updated

## Quick Start

### 1. Build the Project
```bash
cd /workspaces/numstacoin
cmake -B build
cmake --build build
```

### 2. Access Stamina in Blockchain
```cpp
#include "cryptonote_core/blockchain.h"

// From your blockchain instance
Blockchain& blockchain = get_blockchain();

// Check if player can perform an action
if (blockchain.can_perform_stamina_action("player_username", "plot_purchase")) {
  // Consume stamina for the action
  blockchain.consume_player_stamina("player_username", "plot_purchase");
}
```

### 3. Configure Stamina Values

Edit [stamina_system.h](src/cryptonote_core/stamina_system.h) to customize:

```cpp
static constexpr uint64_t MAX_STAMINA = 100;              // Maximum stamina
static constexpr uint64_t STAMINA_REGEN_PER_BLOCK = 1;    // Stamina gained per block
static constexpr uint64_t PLOT_PURCHASE_COST = 10;        // Cost for each action type
static constexpr uint64_t EVENT_ENCOUNTER_COST = 5;
static constexpr uint64_t DISCOVERY_COST = 3;
static constexpr uint64_t ASSET_TRANSFER_COST = 2;
```

## Stamina Mechanics

### How It Works

1. **Players start with MAX_STAMINA** (100 by default)
2. **Game actions consume stamina**:
   - Plot Purchase: 10 stamina
   - Event Encounter: 5 stamina
   - Discovery: 3 stamina
   - Asset Transfer: 2 stamina
3. **Stamina regenerates per block**: +1 stamina per block (~2 minutes)
4. **Stamina caps at maximum**: Won't exceed 100

### Example Scenario

```
Time 0: Player alice registers with 100/100 stamina
Time 1: alice purchases a plot (-10 stamina) → 90/100
Time 2: alice encounters event (-5 stamina) → 85/100
Time 3: 10 blocks pass (+10 stamina) → 95/100
Time 4: 50 blocks pass (+50 stamina, but capped) → 100/100 ✓
```

## Integration with Game Backend

### Workflow

1. **Player initiates action** → game backend receives request
2. **Check stamina** → `can_perform_stamina_action()`
3. **Validate game rules** → check plot ownership, asset availability, etc.
4. **Consume stamina** → `consume_player_stamina()`
5. **Execute action** → submit blockchain transaction if applicable
6. **Return result** → success or failure to player

### Code Example

```cpp
bool GameBackend::handle_plot_purchase(const std::string& username, uint64_t plot_id) {
  Blockchain& blockchain = get_blockchain();
  
  // Check stamina
  if (!blockchain.can_perform_stamina_action(username, "plot_purchase")) {
    return error("Insufficient stamina for plot purchase");
  }
  
  // Validate game rules
  if (!is_plot_available(plot_id)) {
    return error("Plot not available");
  }
  
  // Consume stamina
  blockchain.consume_player_stamina(username, "plot_purchase");
  
  // Record purchase in database
  add_player_plot(username, plot_id);
  
  return success();
}
```

## Stamina Regeneration

Stamina automatically regenerates when **new blocks are added to the blockchain**:

- Triggered in `Blockchain::add_new_block()`
- Called for all registered players
- Uses player's `last_regen_height` to prevent duplicate regen
- Capped at `max_stamina`

**Formula**: 
```
new_stamina = min(current + (blocks × rate), max)
```

## Adding New Action Types

To add a new stamina-consuming action:

### 1. Add constant in `stamina_system.h`:
```cpp
static constexpr uint64_t NEW_ACTION_COST = 15;
```

### 2. Add case in `get_action_cost()`:
```cpp
uint64_t StaminaSystem::get_action_cost(const std::string& action_type) const {
  if (action_type == "new_action") {
    return NEW_ACTION_COST;
  }
  // ... existing cases ...
}
```

### 3. Use in game backend:
```cpp
blockchain.can_perform_stamina_action(username, "new_action");
blockchain.consume_player_stamina(username, "new_action");
```

## State Management

### Persistence

Stamina state is managed in-memory. For persistence across restarts:

```cpp
// Save
std::vector<uint8_t> data = blockchain.get_stamina_system().serialize();
// Store in database

// Load
stamina_system.deserialize(data);
```

### Thread Safety

All stamina operations in `Blockchain` are automatically protected by the critical section lock. Direct access to `StaminaSystem` requires external locking.

## Player Queries

### Get Player Stamina
```cpp
const auto& stamina_sys = blockchain.get_stamina_system();
auto player_stamina = stamina_sys.get_player_stamina("username");
std::cout << "Current: " << player_stamina.current_stamina 
          << " Max: " << player_stamina.max_stamina << std::endl;
```

### Calculate Time to Full Stamina
```cpp
uint64_t deficit = max_stamina - current_stamina;
uint64_t blocks_needed = (deficit + REGEN_PER_BLOCK - 1) / REGEN_PER_BLOCK;
uint64_t seconds = blocks_needed * 120;  // assuming 120-sec blocks
std::cout << "Time to full: " << seconds << " seconds" << std::endl;
```

## Testing

Run the included test suite:
```bash
cd /workspaces/numstacoin/build
cmake --build . --target stamina_test
./bin/stamina_test
```

Expected output:
```
=== Numista Stamina System Test ===
Test 1: Register player 'alice'
  Current stamina: 100/100
  ✓ Player registered with max stamina
...
=== All tests passed! ===
```

## API Reference

### Blockchain Methods

```cpp
// Get stamina system
StaminaSystem& get_stamina_system();
const StaminaSystem& get_stamina_system() const;

// Check if action is possible
bool can_perform_stamina_action(const std::string& username, 
                               const std::string& action_type);

// Consume stamina for action
bool consume_player_stamina(const std::string& username, 
                           const std::string& action_type);
```

### StaminaSystem Methods

```cpp
// Register new player
void register_player(const std::string& username, uint64_t current_height);

// Get player stamina
PlayerStamina get_player_stamina(const std::string& username) const;

// Check if player can perform action
bool can_perform_action(const std::string& username, uint64_t stamina_cost) const;

// Consume stamina
bool consume_stamina(const std::string& username, uint64_t stamina_cost);

// Regenerate stamina at current height
void regenerate_stamina(uint64_t current_height);

// Get cost for action type
uint64_t get_action_cost(const std::string& action_type) const;

// Serialization
std::vector<uint8_t> serialize() const;
bool deserialize(const std::vector<uint8_t>& data);
```

## Troubleshooting

### Stamina Not Regenerating
- **Check**: Are blocks being added to blockchain?
- **Solution**: Start mining or sync the blockchain

### Player Actions Fail
- **Check**: Is player registered? Does player have stamina?
- **Solution**: Call `register_player()` before first action attempt

### Build Errors
- **Check**: Did you update CMakeLists.txt?
- **Solution**: Run `cmake --build . --target clean` and rebuild

## Example Configurations

### Casual Game (slow stamina consumption)
```cpp
static constexpr uint64_t MAX_STAMINA = 200;
static constexpr uint64_t STAMINA_REGEN_PER_BLOCK = 2;
static constexpr uint64_t PLOT_PURCHASE_COST = 5;
```

### Hardcore Game (fast stamina consumption)
```cpp
static constexpr uint64_t MAX_STAMINA = 50;
static constexpr uint64_t STAMINA_REGEN_PER_BLOCK = 1;
static constexpr uint64_t PLOT_PURCHASE_COST = 25;
```

### PvP-Focused (stamina for competition)
```cpp
static constexpr uint64_t MAX_STAMINA = 150;
static constexpr uint64_t STAMINA_REGEN_PER_BLOCK = 3;
// Add PvP-specific action costs
```

## Future Enhancements

Potential additions to the stamina system:

- **Stamina Boosts**: Temporary multipliers to regeneration rate
- **Potion Items**: Consumable NFTs that restore stamina
- **Dynamic Costs**: Action costs that vary by time/events
- **Leaderboards**: Top stamina users / fastest to recovery
- **RPC Endpoints**: Dedicated wallet RPC for stamina queries
- **Events**: Special events that grant bonus stamina

## Support

For questions about the stamina system:
1. Check [STAMINA_SYSTEM.md](STAMINA_SYSTEM.md) for detailed documentation
2. Review [STAMINA_EXAMPLE.cpp](STAMINA_EXAMPLE.cpp) for code examples
3. Run [tests/stamina_test.cpp](tests/stamina_test.cpp) to verify functionality
4. Check blockchain logs for stamina-related messages

---

**Your Numista Coins blockchain is now a stamina game!** 🎮⚡
