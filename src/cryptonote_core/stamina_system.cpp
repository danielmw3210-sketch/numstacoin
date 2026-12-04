#include "stamina_system.h"
#include <algorithm>
#include <cstring>

namespace cryptonote {

StaminaSystem::StaminaSystem() {
  player_stamina_.clear();
}

void StaminaSystem::register_player(const std::string& username, uint64_t current_height) {
  if (player_stamina_.find(username) == player_stamina_.end()) {
    player_stamina_[username] = PlayerStamina(username, current_height);
  }
}

StaminaSystem::PlayerStamina StaminaSystem::get_player_stamina(const std::string& username) const {
  auto it = player_stamina_.find(username);
  if (it != player_stamina_.end()) {
    return it->second;
  }
  return PlayerStamina();
}

bool StaminaSystem::can_perform_action(const std::string& username, uint64_t stamina_cost) const {
  auto it = player_stamina_.find(username);
  if (it == player_stamina_.end()) {
    return false;
  }
  return it->second.current_stamina >= stamina_cost;
}

bool StaminaSystem::consume_stamina(const std::string& username, uint64_t stamina_cost) {
  auto it = player_stamina_.find(username);
  if (it == player_stamina_.end()) {
    return false;
  }

  if (it->second.current_stamina < stamina_cost) {
    return false;
  }

  it->second.current_stamina -= stamina_cost;
  it->second.total_stamina_used += stamina_cost;
  return true;
}

void StaminaSystem::regenerate_stamina(uint64_t current_height) {
  for (auto& pair : player_stamina_) {
    regenerate_player_stamina(pair.second, current_height);
  }
}

void StaminaSystem::regenerate_player_stamina(PlayerStamina& stamina, uint64_t current_height) {
  if (current_height > stamina.last_regen_height) {
    uint64_t blocks_passed = current_height - stamina.last_regen_height;
    uint64_t stamina_gained = blocks_passed * STAMINA_REGEN_PER_BLOCK;
    
    stamina.current_stamina = std::min(
      stamina.current_stamina + stamina_gained,
      stamina.max_stamina
    );
    stamina.last_regen_height = current_height;
  }
}

uint64_t StaminaSystem::get_action_cost(const std::string& action_type) const {
  if (action_type == "plot_purchase") {
    return PLOT_PURCHASE_COST;
  } else if (action_type == "event_encounter") {
    return EVENT_ENCOUNTER_COST;
  } else if (action_type == "discovery") {
    return DISCOVERY_COST;
  } else if (action_type == "asset_transfer") {
    return ASSET_TRANSFER_COST;
  }
  return 0;
}

std::vector<uint8_t> StaminaSystem::serialize() const {
  std::vector<uint8_t> data;
  
  // Serialize number of players
  uint32_t player_count = player_stamina_.size();
  data.resize(sizeof(player_count));
  std::memcpy(data.data(), &player_count, sizeof(player_count));

  for (const auto& pair : player_stamina_) {
    const std::string& username = pair.first;
    const PlayerStamina& stamina = pair.second;

    // Serialize username length and data
    uint16_t name_len = username.length();
    size_t offset = data.size();
    data.resize(offset + sizeof(name_len) + name_len);
    std::memcpy(data.data() + offset, &name_len, sizeof(name_len));
    std::memcpy(data.data() + offset + sizeof(name_len), username.c_str(), name_len);

    // Serialize stamina data
    offset = data.size();
    data.resize(offset + 
      sizeof(stamina.current_stamina) + 
      sizeof(stamina.max_stamina) + 
      sizeof(stamina.last_regen_height) + 
      sizeof(stamina.total_stamina_used)
    );
    
    std::memcpy(data.data() + offset, &stamina.current_stamina, sizeof(stamina.current_stamina));
    offset += sizeof(stamina.current_stamina);
    std::memcpy(data.data() + offset, &stamina.max_stamina, sizeof(stamina.max_stamina));
    offset += sizeof(stamina.max_stamina);
    std::memcpy(data.data() + offset, &stamina.last_regen_height, sizeof(stamina.last_regen_height));
    offset += sizeof(stamina.last_regen_height);
    std::memcpy(data.data() + offset, &stamina.total_stamina_used, sizeof(stamina.total_stamina_used));
  }

  return data;
}

bool StaminaSystem::deserialize(const std::vector<uint8_t>& data) {
  if (data.size() < sizeof(uint32_t)) {
    return false;
  }

  player_stamina_.clear();
  size_t offset = 0;

  // Deserialize number of players
  uint32_t player_count;
  std::memcpy(&player_count, data.data() + offset, sizeof(player_count));
  offset += sizeof(player_count);

  for (uint32_t i = 0; i < player_count; ++i) {
    if (offset + sizeof(uint16_t) > data.size()) {
      return false;
    }

    // Deserialize username
    uint16_t name_len;
    std::memcpy(&name_len, data.data() + offset, sizeof(name_len));
    offset += sizeof(name_len);

    if (offset + name_len > data.size()) {
      return false;
    }

    std::string username(reinterpret_cast<const char*>(data.data() + offset), name_len);
    offset += name_len;

    // Deserialize stamina data
    if (offset + 32 > data.size()) {
      return false;
    }

    PlayerStamina stamina(username, 0);
    std::memcpy(&stamina.current_stamina, data.data() + offset, sizeof(stamina.current_stamina));
    offset += sizeof(stamina.current_stamina);
    std::memcpy(&stamina.max_stamina, data.data() + offset, sizeof(stamina.max_stamina));
    offset += sizeof(stamina.max_stamina);
    std::memcpy(&stamina.last_regen_height, data.data() + offset, sizeof(stamina.last_regen_height));
    offset += sizeof(stamina.last_regen_height);
    std::memcpy(&stamina.total_stamina_used, data.data() + offset, sizeof(stamina.total_stamina_used));
    offset += sizeof(stamina.total_stamina_used);

    player_stamina_[username] = stamina;
  }

  return true;
}

} // namespace cryptonote
