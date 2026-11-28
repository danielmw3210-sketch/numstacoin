# Numista Coins agent handoff

## Required next work

The Numista asset APIs and game-fund consensus reward are implemented, and the
production profile now continues the existing chain identity and database.
The current changes have not yet passed a complete build and test run. Do not
call the release operational or publish a Windows executable until these
steps have completed successfully:

1. In Codespaces, initialize the repository submodules and configure a clean
   release build with tests enabled.
2. Build the project and run the complete CTest suite, including the
   `numista_assets` unit tests. Fix failures caused by this fork, then repeat
   the full build and test commands. Report any unrelated baseline failures.
3. Check Numista mainnet startup using the preserved database, restart/reopen,
   version-17 activation, game-fund reward validation, and asset-ledger
   rollback/reorganization behavior. Record that the test issuer private key
   is not in the repository.
4. Once the source build and tests pass, build the Windows x64 release
   executables using the project's Windows cross-compilation dependencies or
   a Windows build runner. Do not label a Linux binary or an untested build as
   the Windows release.
5. Verify the resulting PE files and run each executable's `--version` and
   `--help` checks. Confirm that `--numista-mainnet` selects the Numista
   production chain and preserves the existing data directory. Confirm that
   Monero mainnet remains separately selected with `--mainnet`.
6. Report exact build/test commands, outcomes, and the paths of the resulting
   Windows executables. Keep generated binaries and build trees out of source
   control unless explicitly requested.

## Build and test notes

- The project uses CMake and Ninja/Make; consult `README.md`, `Makefile`, and
  `contrib/depends` for current platform dependencies.
- CMake's `BUILD_TESTS` option defaults to `OFF`; explicitly enable it for
  validation. Run CTest from the configured build directory after building.
- Use a fresh build directory when changing compiler, generator, target
  platform, or toolchain. Do not reuse the existing `build/CMakeCache.txt`
  for a different toolchain.
- A successful Linux/Codespaces build does not produce or validate a Windows
  executable. The Windows target must be built and checked separately.

## Network and key safety

- Numista production retains the former testnet chain identity and values.
  Do not reset or replace the existing database; `--numista-testnet` remains
  only as a compatibility alias for `--numista-mainnet`.
- Monero mainnet, testnet, and stagenet parameters remain independent.
- Keep all private signing keys out of the source tree. Public issuer and
  game-fund keys are consensus-fixed in the production profile.
- The existing emission curve is preserved until its normal Monero calculation
  reaches the 0.3 NUM/minute tail; Numista then uses a 2 NUM/minute floor while
  Monero retains its 0.3 NUM/minute floor.
- Asset daemon RPCs and wallet CLI/RPC operations are implemented. Do not
  describe the release as operational until the modified code has built and
  passed consensus and restart/reorganization tests.
