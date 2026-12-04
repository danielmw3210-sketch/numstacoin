#include <iostream>
#include <cassert>
#include "stamina_system.h"

using namespace cryptonote;

int main() {
  std::cout << "=== Numista Stamina System Test ===" << std::endl;

  // Create stamina system instance
  StaminaSystem stamina;

  // Test 1: Register a player
  std::cout << "\nTest 1: Register player 'alice'" << std::endl;
  stamina.register_player("alice", 0);
  StaminaSystem::PlayerStamina alice = stamina.get_player_stamina("alice");
  std::cout << "  Current stamina: " << alice.current_stamina << "/" << alice.max_stamina << std::endl;
  assert(alice.current_stamina == StaminaSystem::MAX_STAMINA);
  std::cout << "  ✓ Player registered with max stamina" << std::endl;

  // Test 2: Check action costs
  std::cout << "\nTest 2: Check action costs" << std::endl;
  uint64_t plot_cost = stamina.get_action_cost("plot_purchase");
  std::cout << "  Plot purchase cost: " << plot_cost << " stamina" << std::endl;
  assert(plot_cost == StaminaSystem::PLOT_PURCHASE_COST);
  
  uint64_t event_cost = stamina.get_action_cost("event_encounter");
  std::cout << "  Event encounter cost: " << event_cost << " stamina" << std::endl;
  assert(event_cost == StaminaSystem::EVENT_ENCOUNTER_COST);
  std::cout << "  ✓ Action costs verified" << std::endl;

  // Test 3: Check stamina availability
  std::cout << "\nTest 3: Check if player can perform actions" << std::endl;
  bool can_buy = stamina.can_perform_action("alice", plot_cost);
  std::cout << "  Can perform plot purchase (needs " << plot_cost << "): " << (can_buy ? "YES" : "NO") << std::endl;
  assert(can_buy == true);
  std::cout << "  ✓ Player has enough stamina" << std::endl;

  // Test 4: Consume stamina
  std::cout << "\nTest 4: Consume stamina for plot purchase" << std::endl;
  bool consumed = stamina.consume_stamina("alice", plot_cost);
  alice = stamina.get_player_stamina("alice");
  std::cout << "  Consumed: " << (consumed ? "YES" : "NO") << std::endl;
  std::cout << "  Current stamina: " << alice.current_stamina << "/" << alice.max_stamina << std::endl;
  assert(consumed == true);
  assert(alice.current_stamina == StaminaSystem::MAX_STAMINA - plot_cost);
  std::cout << "  ✓ Stamina consumed successfully" << std::endl;

  // Test 5: Try to consume more than available
  std::cout << "\nTest 5: Try to consume more stamina than available" << std::endl;
  bool over_consume = stamina.consume_stamina("alice", 150);
  std::cout << "  Attempt to consume 150 stamina: " << (over_consume ? "SUCCESS" : "FAILED") << std::endl;
  assert(over_consume == false);
  alice = stamina.get_player_stamina("alice");
  std::cout << "  Current stamina still: " << alice.current_stamina << "/" << alice.max_stamina << std::endl;
  std::cout << "  ✓ Over-consumption prevented" << std::endl;

  // Test 6: Regenerate stamina
  std::cout << "\nTest 6: Regenerate stamina over blocks" << std::endl;
  uint64_t initial_stamina = alice.current_stamina;
  stamina.regenerate_stamina(10);  // Simulate 10 blocks passed
  alice = stamina.get_player_stamina("alice");
  uint64_t gained = alice.current_stamina - initial_stamina;
  std::cout << "  After 10 blocks: gained " << gained << " stamina" << std::endl;
  std::cout << "  Current stamina: " << alice.current_stamina << "/" << alice.max_stamina << std::endl;
  assert(gained == 10 * StaminaSystem::STAMINA_REGEN_PER_BLOCK);
  std::cout << "  ✓ Stamina regenerated correctly" << std::endl;

  // Test 7: Stamina capping at max
  std::cout << "\nTest 7: Stamina capping at max value" << std::endl;
  stamina.regenerate_stamina(1000);  // Simulate many blocks
  alice = stamina.get_player_stamina("alice");
  std::cout << "  After 1000 more blocks: " << alice.current_stamina << "/" << alice.max_stamina << std::endl;
  assert(alice.current_stamina == StaminaSystem::MAX_STAMINA);
  std::cout << "  ✓ Stamina capped at maximum" << std::endl;

  // Test 8: Serialization
  std::cout << "\nTest 8: Serialization and deserialization" << std::endl;
  stamina.consume_stamina("alice", 25);
  std::vector<uint8_t> serialized = stamina.serialize();
  std::cout << "  Serialized stamina system: " << serialized.size() << " bytes" << std::endl;

  StaminaSystem stamina2;
  bool deserialized = stamina2.deserialize(serialized);
  assert(deserialized == true);
  StaminaSystem::PlayerStamina alice2 = stamina2.get_player_stamina("alice");
  std::cout << "  Deserialized alice stamina: " << alice2.current_stamina << "/" << alice2.max_stamina << std::endl;
  assert(alice2.current_stamina == alice.current_stamina);
  std::cout << "  ✓ Serialization/deserialization successful" << std::endl;

  // Test 9: Multiple players
  std::cout << "\nTest 9: Multiple players" << std::endl;
  stamina.register_player("bob", 5);
  stamina.register_player("charlie", 5);
  stamina.consume_stamina("bob", 20);
  stamina.consume_stamina("charlie", 15);
  
  StaminaSystem::PlayerStamina bob = stamina.get_player_stamina("bob");
  StaminaSystem::PlayerStamina charlie = stamina.get_player_stamina("charlie");
  std::cout << "  Bob stamina: " << bob.current_stamina << std::endl;
  std::cout << "  Charlie stamina: " << charlie.current_stamina << std::endl;
  assert(bob.current_stamina == StaminaSystem::MAX_STAMINA - 20);
  assert(charlie.current_stamina == StaminaSystem::MAX_STAMINA - 15);
  std::cout << "  ✓ Multiple players handled correctly" << std::endl;

  std::cout << "\n=== All tests passed! ===" << std::endl;
  return 0;
}
