# World Tycoon: Medieval Realms (Steam client)

A playable 2D medieval strategy game for Steam about claiming land, competing
with rival realms, joining guilds, negotiating treaties, and growing a kingdom.

## Included prototype systems

- Sixteen selectable world plots with terrain, cost, and income
- Gold and stamina economy
- Plot purchasing and daily rent
- Exploration discoveries and random medieval events
- Four autonomous NPC guilds with distinct commerce, expansion, conquest, and
  diplomacy strategies
- Four guild alliances with economic, exploration, defensive, and treaty bonuses
- Timed treaties with trust, trade income, and acceptance chances
- A multi-round turn loop in which all four guilds act after the player
- A persistent crown treasury funded by guild tribute and player deposits
- Council panels showing every guild's leader, gold, holdings, trust, and treaty
  state
- Six unlockable achievements
- Automatic local save and manual save button
- Linux and Windows Godot 3 export presets
- Optional GodotSteam runtime with graceful non-Steam fallback
- Steam achievement, stat, and rich-presence hooks
- F11 fullscreen toggle and Escape-to-windowed support

## The four guilds

| Guild | NPC leader | Strategy and player bonus |
| --- | --- | --- |
| Golden Ledger | Mara Vell | Prioritizes valuable holdings; +20% player land income |
| Verdant Pact | Elandor Reed | Prioritizes affordable expansion; +10 exploration gold |
| Ironbound Order | Brom Stoneward | Can pressure player trade routes; bandit losses are halved |
| Azure Concord | Seraphine Quill | Builds trust and favors diplomacy; treaty proposals cost 25% less |

Each round, spend stamina to claim or explore plots, join one guild, propose
treaties, and transfer available gold to or from the crown treasury. Ending the
round resolves player income, all four NPC guild turns, crown tribute, treaties,
random events, and stamina recovery.

The crown treasury is stored separately from spendable gold. It starts with 100
gold, receives tribute from every guild at the end of a round, and supports
deposits or withdrawals in 50-gold increments. Existing saves migrate with
their first four rival records preserved under the new guild leaders.

## Run

Open `game/project.godot` in Godot 3.5 and press F6/F5, or run:

```sh
godot3 --path game
```

## Export

Install the matching Godot 3.5 export templates, open Export in Godot, and use
the included Linux or Windows Desktop preset. Built packages are written below
`game/build/`.

## Steam setup

The game starts normally without Steam. To enable Steamworks:

1. Register an application and configure its depots in Steamworks.
2. Add the GodotSteam 3.5 module or GDNative build for your target.
3. Create these Steam achievement API names in Steamworks:

   - `ACH_FIRST_STANDARD`
   - `ACH_REALM_BUILDER`
   - `ACH_MASTER_CARTOGRAPHER`
   - `ACH_ROYAL_TREASURY`
   - `ACH_LORD_OF_THE_REALM`
   - `ACH_GUILD_DIPLOMAT`

4. Create the integer stats `DAYS_PLAYED` and `PLOTS_OWNED`.
5. In Steam Cloud, sync the platform save root produced by Godot:
   `%APPDATA%\Godot\app_userdata\World Tycoon_ Medieval Realms` on Windows and
   `~/.local/share/godot/app_userdata/World Tycoon_ Medieval Realms` on Linux.
   Confirm the generated path before configuring it for a production app.
6. For local testing only, put the assigned Steam App ID in `steam_appid.txt`
   beside the executable. Do not commit that file.
7. Build with GodotSteam enabled, launch Steam, then run the exported game.
8. Confirm the four NPC guilds, crown treasury, round loop, and treaty lifecycle in a
   password-protected Steam beta branch.

The bridge uses GodotSteam only when a `Steam` singleton is installed. This
keeps editor runs and unintegrated builds playable. See
[`STEAM_RELEASE.md`](STEAM_RELEASE.md) for release and depot checks.

## Steam publishing checklist

Publishing remains an account and store operation:

1. Complete store capsule artwork, screenshots, trailer, and descriptions.
2. Configure supported languages, controller input, price, age rating, and
   content descriptors.
3. Upload tested Linux and Windows depots, then assign launch options.
4. Test a password-protected branch from a separate Steam account.
5. Validate achievements, cloud saves, overlay behavior, and clean installs.
6. Run Steam Deck verification if Deck is a launch target.
7. Publish only after playtesting and a tagged release build.

The existing Numista blockchain repository remains separate; connect it later
through a backend service rather than directly bundling daemon credentials in
the Steam client.
