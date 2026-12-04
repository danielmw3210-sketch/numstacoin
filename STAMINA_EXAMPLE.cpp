/*
 * Example: Integrating Stamina System with Game Backend
 * 
 * This file demonstrates how to use the Stamina System in a game backend
 * that processes player actions and validates stamina before execution.
 */

#include "cryptonote_core/blockchain.h"
#include <string>

// Game backend class (example pseudocode)
class GameBackend {
private:
  Blockchain& blockchain_;
  
public:
  GameBackend(Blockchain& blockchain) : blockchain_(blockchain) {}

  /**
   * Process a player attempting to purchase a plot
   */
  bool process_plot_purchase(const std::string& username, uint64_t plot_id) {
    // Step 1: Check if player has enough stamina
    if (!blockchain_.can_perform_stamina_action(username, "plot_purchase")) {
      std::cerr << "Player " << username << " does not have enough stamina for plot purchase" << std::endl;
      return false;
    }

    // Step 2: Perform game logic (validate plot exists, ownership rules, etc.)
    if (!validate_plot_purchase(username, plot_id)) {
      std::cerr << "Plot purchase validation failed" << std::endl;
      return false;
    }

    // Step 3: Consume stamina (do this BEFORE submitting to blockchain)
    if (!blockchain_.consume_player_stamina(username, "plot_purchase")) {
      std::cerr << "Failed to consume stamina" << std::endl;
      return false;
    }

    // Step 4: Create and submit blockchain transaction
    if (!submit_plot_purchase_transaction(username, plot_id)) {
      std::cerr << "Failed to submit plot purchase transaction" << std::endl;
      // Optionally: restore stamina if transaction fails
      return false;
    }

    std::cout << "Plot purchase successful for " << username << std::endl;
    return true;
  }

  /**
   * Process a player encountering a game event (uses stamina)
   */
  bool process_event_encounter(const std::string& username) {
    // Check stamina
    if (!blockchain_.can_perform_stamina_action(username, "event_encounter")) {
      std::cerr << "Insufficient stamina for event encounter" << std::endl;
      return false;
    }

    // Consume stamina
    if (!blockchain_.consume_player_stamina(username, "event_encounter")) {
      return false;
    }

    // Execute event logic
    std::cout << "Event encountered for " << username << std::endl;
    return true;
  }

  /**
   * Process a player making an asset transfer (uses stamina)
   */
  bool process_asset_transfer(const std::string& from_user, 
                             const std::string& to_user, 
                             const std::string& asset_id,
                             uint64_t amount) {
    // Check stamina for sender
    if (!blockchain_.can_perform_stamina_action(from_user, "asset_transfer")) {
      std::cerr << "Insufficient stamina for asset transfer" << std::endl;
      return false;
    }

    // Consume stamina
    if (!blockchain_.consume_player_stamina(from_user, "asset_transfer")) {
      return false;
    }

    // Call wallet RPC to perform actual transfer (pseudocode)
    // wallet_rpc.numista_asset_operation({
    //   "action": "transfer",
    //   "asset_id": asset_id,
    //   "recipient_username": to_user,
    //   "amount": amount
    // });

    std::cout << "Asset transfer from " << from_user << " to " << to_user << std::endl;
    return true;
  }

  /**
   * Query player stamina status
   */
  void get_player_stamina_info(const std::string& username) {
    const StaminaSystem& stamina_sys = blockchain_.get_stamina_system();
    StaminaSystem::PlayerStamina stamina = stamina_sys.get_player_stamina(username);
    
    std::cout << "=== Stamina Info for " << username << " ===" << std::endl;
    std::cout << "Current Stamina: " << stamina.current_stamina << std::endl;
    std::cout << "Max Stamina: " << stamina.max_stamina << std::endl;
    std::cout << "Total Used: " << stamina.total_stamina_used << std::endl;
    std::cout << "Last Regen Height: " << stamina.last_regen_height << std::endl;
    
    // Calculate time until full stamina (approximate)
    if (stamina.current_stamina < stamina.max_stamina) {
      uint64_t stamina_needed = stamina.max_stamina - stamina.current_stamina;
      uint64_t blocks_needed = (stamina_needed + StaminaSystem::STAMINA_REGEN_PER_BLOCK - 1) 
                               / StaminaSystem::STAMINA_REGEN_PER_BLOCK;
      uint64_t time_seconds = blocks_needed * 120;  // Assuming 120-second blocks
      std::cout << "Time to full stamina: ~" << time_seconds << " seconds" << std::endl;
    }
  }

private:
  bool validate_plot_purchase(const std::string& username, uint64_t plot_id) {
    // Placeholder: Validate plot exists, is not owned, etc.
    return true;
  }

  bool submit_plot_purchase_transaction(const std::string& username, uint64_t plot_id) {
    // Placeholder: Create and submit blockchain transaction
    return true;
  }
};

/**
 * Example usage in game server
 */
void example_game_server_usage(Blockchain& blockchain) {
  GameBackend backend(blockchain);

  // Register players
  blockchain.get_stamina_system().register_player("player1", 0);
  blockchain.get_stamina_system().register_player("player2", 0);

  // Player 1 performs multiple actions
  std::cout << "\n--- Player 1 Actions ---" << std::endl;
  backend.get_player_stamina_info("player1");
  backend.process_plot_purchase("player1", 123);
  backend.process_event_encounter("player1");
  backend.process_event_encounter("player1");
  
  // Check stamina after actions
  std::cout << "\nAfter actions:" << std::endl;
  backend.get_player_stamina_info("player1");

  // Try to perform action with insufficient stamina
  std::cout << "\n--- Stamina Exhaustion Test ---" << std::endl;
  for (int i = 0; i < 20; i++) {
    if (!backend.process_event_encounter("player1")) {
      std::cout << "Cannot perform more actions - stamina exhausted" << std::endl;
      break;
    }
  }

  // Check final stamina
  backend.get_player_stamina_info("player1");
}
