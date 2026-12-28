# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.2.0] - Unreleased

### Added

- Line-of-sight detection with raycasts.
- Target memory with expiry and input validation, and a `Search` enemy state.
- Path planning, waypoint following and Humanoid movement.
- `CancellationToken` and cooperative cancellation in path following and movement.
- `MovementCoordinator` ("latest wins") and `NavigationSession`.
- Dependency injection in `EnemyController` and `NavigationSession`.
- Load benchmark for up to 50 NPCs, with raw data.
- Multiplayer verification scripts for one server and two clients.
- Japanese README, architecture and decision records, this changelog.

### Changed

- Enemies follow computed paths instead of calling `Humanoid:MoveTo()` directly from the
  controller.
- The current target is kept unless another one is at least 3 studs nearer.
- `Attack` is left only after 0.6 s out of range, or at once beyond 7 studs.
- The enemy root's network owner is set to the server.
- Automated tests grew from 40 to 137.
- The README is now in English.

### Known Issues

- Other enemies block line of sight.
- One benchmark run showed a chasing NPC standing still for 3 seconds; cause unknown.
- Player-controlled input, added network latency and published servers are not verified.

## [0.1.0] - 2026-12-14

### Added

- `StateMachine` with transition validation.
- Enemy AI with `Idle`, `Chase`, `Attack` and `Dead`.
- `AttackCooldown` and `DamageService` with ForceField handling.
- Test runner, assertion helper and 40 tests.
- Rojo project, StyLua and Selene configuration.
