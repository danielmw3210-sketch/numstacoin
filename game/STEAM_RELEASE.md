# Steam release guide

## Build

Use Godot 3.5 with the same GodotSteam build on every target supported by the
Steam depots.

1. Add the approved Steamworks App ID to `steam_appid.txt` in the test output.
2. Export the **Linux/X11** and **Windows Desktop** presets.
3. Confirm the export contains the engine, game `.pck` or data files, and the
   GodotSteam native library.
4. Launch through Steam and watch the client console for initialization errors.

Do not include `steam_appid.txt` in the committed repository or public depots.

## Depot layout

Use separate depots for the Linux and Windows executables where possible. Keep
cross-platform game data in the same depot only if the native library layout
remains unambiguous. In Steamworks, create launch options for:

- `WorldTycoon.x86_64` on Linux
- `WorldTycoon.exe` on Windows

## Verification

Before promoting a build:

- Start the game from Steam, not by directly opening the executable.
- Verify rich presence changes to `Building a realm - Round 1`.
- Unlock an achievement and confirm it appears in the Steam overlay.
- Join each guild in separate saves and confirm its stated bonus.
- Play several rounds and verify all four NPC guilds can claim land, earn gold,
  use their distinct strategies, and pay crown tribute.
- Verify the crown treasury starts independently, receives tribute, and supports
  deposits and withdrawals without changing the total realm balance.
- Accept a treaty and confirm it grants trade income, improves trust, and
  expires in the recorded round.
- Save, relaunch, and confirm the realm restores.
- End a round and confirm `DAYS_PLAYED` and `PLOTS_OWNED` update.
- Test a clean Windows install and a clean Linux install.
- Inspect the depot for credentials, wallet files, logs, and development keys.
- Move only after the private test branch passes.
