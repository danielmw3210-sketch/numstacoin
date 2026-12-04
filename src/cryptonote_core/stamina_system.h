#pragma once

#include <cstdint>
#include <unordered_map>
#include <string>
#include <vector>

namespace cryptonote {

/*
 * Stamina System for Game Actions
 * 
 * This module tracks player stamina for in-game actions.
 * Stamina regenerates over time (per block) and is consumed by actions.
 */

class StaminaSystem {
public:
  static constexpr uint64_t MAX_STAMINA = 100;
  static constexpr uint64_t STAMINA_REGEN_PER_BLOCK = 1;
  static constexpr uint64_t PLOT_PURCHASE_COST = 10;
  static constexpr uint64_t EVENT_ENCOUNTER_COST = 5;
  static constexpr uint64_t DISCOVERY_COST = 3;
  static constexpr uint64_t ASSET_TRANSFER_COST = 2;

  struct PlayerStamina {
    std::string username;
    uint64_t current_stamina;
    uint64_t max_stamina;
    uint64_t last_regen_height;
    uint64_t total_stamina_used;

    PlayerStamina() 
      : username(""), 
        current_stamina(MAX_STAMINA), 
        max_stamina(MAX_STAMINA),
        last_regen_height(0),
        total_stamina_used(0) {}

    PlayerStamina(const std::string& name, uint64_t height)
      : username(name),
        current_stamina(MAX_STAMINA),
        max_stamina(MAX_STAMINA),
        last_regen_height(height),
        total_stamina_used(0) {}
  };

  StaminaSystem();
  ~StaminaSystem() = default;

  // Initialize stamina for a new player
  void register_player(const std::string& username, uint64_t current_height);

  // Get player stamina data
  PlayerStamina get_player_stamina(const std::string& username) const;

  // Check if player has enough stamina for an action
  bool can_perform_action(const std::string& username, uint64_t stamina_cost) const;

  // Consume stamina for an action
  bool consume_stamina(const std::string& username, uint64_t stamina_cost);

  // Regenerate stamina based on block height
  void regenerate_stamina(uint64_t current_height);

  // Get stamina cost for different actions
  uint64_t get_action_cost(const std::string& action_type) const;

  // Serialize stamina state
  std::vector<uint8_t> serialize() const;

  // Deserialize stamina state
  bool deserialize(const std::vector<uint8_t>& data);

private:
  std::unordered_map<std::string, PlayerStamina> player_stamina_;

  // Regenerate stamina for a specific player
  void regenerate_player_stamina(PlayerStamina& stamina, uint64_t current_height);
};

} // namespace cryptonote
