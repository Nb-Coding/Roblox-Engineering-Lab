**English** | [日本語](README.ja.md)

# Roblox Engineering Lab

An engineering portfolio for Roblox / Luau: a server-side enemy AI and a validated
client-to-server skill request, built from small, typed, testable modules, with behavior,
performance and limits measured and written down.

![Luau](https://img.shields.io/badge/Language-Luau%20--!strict-00A2FF)
![Rojo](https://img.shields.io/badge/Workflow-Rojo-7957D5)
![Version](https://img.shields.io/badge/Version-v0.3.0-blue)
![Tests](https://img.shields.io/badge/Tests-192%2F192%20%28Studio%29-brightgreen)

This is a technical demonstration of game systems, not a finished game.

## At a Glance

| Area | What is in the repository |
|---|---|
| Enemy AI | FSM (`Idle` / `Chase` / `Attack` / `Search` / `Dead`), line of sight, target memory, pathfinding |
| Concurrency | Cooperative cancellation, "latest wins" movement coordination, stale-result protection |
| Combat | Server-side hit re-validation, cooldown, ForceField handling |
| Networking | Rate limiting, input validation, server-side player identity and state cleanup |
| Skill | Heal skill executed and cooled down by the server (Studio-only demo) |
| Testability | Dependency injection for time, targets, path computation and movement |
| Quality | 192 automated tests, StyLua, Selene, Luau strict type checking |
| Performance | Load measurement with up to 50 NPCs, raw data included |
| Multiplayer | Scripted verification with 1 server and 2 clients in Studio |

Test results and measurements are recorded by hand from Roblox Studio. There is no CI yet.

## Engineering Highlights

Each item is a problem that appears in real enemy AI, and how this project handles it.

| Problem | Approach | Code |
|---|---|---|
| A new destination arrives while the old movement is still running | Cancel cooperatively, wait for cleanup, then start only the latest request. No `task.cancel` | [`MovementCoordinator`](src/Server/Navigation/MovementCoordinator.luau) |
| A slow path computation finishes after it became irrelevant | Request ids and tokens keep stale results from changing state | [`NavigationSession`](src/Server/Navigation/NavigationSession.luau) |
| `MoveToFinished:Wait()` can hang | Poll every frame with timeout, death, removal and cancellation exits; always disconnect | [`HumanoidMovement`](src/Server/Navigation/HumanoidMovement.luau) |
| Two targets at similar distance make the enemy flip-flop | Keep the current target unless another is at least 3 studs nearer | [`EnemyController`](src/Server/Enemy/EnemyController.luau) |
| A target moving around the attack range flickers between `Attack` and `Chase` | 0.6 s grace period out of range; immediate chase beyond 7 studs | [`EnemyBrain`](src/Server/Enemy/EnemyBrain.luau) |
| The target disappears behind a wall | Search only the last seen position, for up to 5 s | [`TargetMemory`](src/Server/Spatial/TargetMemory.luau) |

For the target and attack-range changes, state transitions and target switches were counted
before and after under the same conditions; see
[design decisions](docs/design-decisions.md) (Japanese).

## Architecture

```mermaid
flowchart TD
    Controller[EnemyController] --> Brain[EnemyBrain]
    Brain --> FSM[StateMachine]
    Controller --> Sight[LineOfSight]
    Controller --> Memory[TargetMemory]
    Controller --> Cooldown[AttackCooldown]
    Controller --> Damage[DamageService]
    Controller --> Session[NavigationSession]
    Session --> Coordinator[MovementCoordinator]
    Session --> Token[CancellationToken]
    Coordinator --> Token
    Session --> Planner[PathPlanner]
    Session --> Follower[PathFollower]
    Follower --> Cursor[WaypointCursor]
    Session --> Movement[HumanoidMovement]
    Planner --> Engine[(Roblox engine APIs)]
    Movement --> Engine
    Damage --> Engine
    Sight --> Engine
```

### Enemy States

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Chase : target visible
    Idle --> Attack : target within 6 studs
    Chase --> Attack : target within 6 studs
    Attack --> Chase : beyond 7 studs, or out of range for 0.6 s
    Chase --> Search : sight lost
    Attack --> Search : sight lost
    Search --> Chase : target seen again
    Search --> Attack : seen again within 6 studs
    Search --> Idle : position reached or memory expired
    Chase --> Idle : target gone
    Attack --> Idle : target gone
    Idle --> Dead
    Chase --> Dead
    Attack --> Dead
    Search --> Dead
    Dead --> [*]
```

Module responsibilities, data flow and lifecycle rules are described in
[docs/architecture.md](docs/architecture.md) (Japanese).

## Network Security and Heal Skill

The client sends only which skill it wants to use. The server decides whether it runs and
how much it heals.

```mermaid
sequenceDiagram
    participant C as Client (SkillDemo)
    participant B as RemoteEventBinding
    participant H as SecureRemoteHandler
    participant S as SkillService

    C->>B: FireServer("Heal")
    Note over B: player is supplied by the engine
    B->>H: handleRequest(player.UserId, ...)
    Note over H: 1. rate limit<br/>2. exactly one argument<br/>3. string of 1-32 bytes
    alt a check fails
        Note over H: dropped, nothing executes
    else all checks pass
        H->>S: tryUseSkill(userId, skillId)
        Note over S: known skill, living character, cooldown
        S->>S: add 20 HP, up to MaxHealth
    end
    Note over C,S: no reply is sent; Health reaches the client by standard replication
```

| Module | Responsibility |
|---|---|
| [`RateLimiter`](src/Server/Network/RateLimiter.luau) | Token bucket; the demo allows a burst of 2 and refills 1 per second, per player |
| [`RequestValidator`](src/Server/Network/RequestValidator.luau) | Type, range, size and finiteness checks |
| [`RemoteRegistry`](src/Server/Network/RemoteRegistry.luau) | Creates or reuses a RemoteEvent; rejects invalid, duplicate and colliding names |
| [`SecureRemoteHandler`](src/Server/Network/SecureRemoteHandler.luau) | Rate limit, argument count, validation, execution; catches errors |
| [`RemoteEventBinding`](src/Server/Network/RemoteEventBinding.luau) | Connects one handler per remote and releases player state on leave |
| [`SkillService`](src/Server/Skill/SkillService.luau) | `Heal`: +20 HP up to `MaxHealth`, 3 s cooldown, living characters only |

The rate limit is checked first, so rejected requests also use up tokens.

**Checked in Studio with two clients:** using the heal skill, and no healing from a wrong
data type, an extra argument or an undefined skill.

**Not recorded in detail:** the result of rate limiting over real remote traffic. The limit
is covered by automated tests.

These are application-level controls. They do not prevent vulnerabilities in the Roblox
engine, the operating system or other platform components, including remote code execution
(RCE). Threat model and limits: [Security Architecture](docs/security.md).

## Testing

192 tests, all passing in a Roblox Studio server.

| Suite | Tests | Suite | Tests |
|---|---:|---|---:|
| EnemyController | 20 | RequestValidator | 11 |
| EnemyBrain | 18 | PathFollower | 8 |
| StateMachine | 14 | HumanoidMovement | 8 |
| RateLimiter | 12 | SkillService | 8 |
| AttackCooldown | 11 | WaypointCursor | 7 |
| MovementCoordinator | 10 | RemoteRegistry | 6 |
| NavigationSession | 10 | DamageService | 5 |
| TargetMemory | 10 | LineOfSight | 5 |
| SecureRemoteHandler | 10 | SkillNetwork (integration) | 5 |
| NavigationCancellation (integration) | 4 | RemoteEventBinding | 3 |
| CancellationToken | 4 | PathPlanner | 3 |
| | | **Total** | **192** |

```text
[TestRunner] Total: 192 | Passed: 192 | Failed: 0 | Load failed: 0
```

The suite mixes pure logic tests with tests that use real Humanoids and `PathfindingService`.

## Performance

50 R15 NPCs against 5 simulated targets, medians of three 30-second runs.
Measured on v0.2.0; not measured again for v0.3.0.

| Metric | 0 NPCs | 50 NPCs |
|---|---:|---:|
| Server frame interval, P95 | 18.04 ms | 18.10 ms |
| AI `step` time per frame, mean | - | 0.40 ms |
| AI `step` time per frame, P95 | - | 1.24 ms |
| Path computations per 30 s | 0 | 2325 |

Read these numbers with their conditions:

- Roblox Studio Play on one PC (Intel Core Ultra 7 255U, 31.5 GB). **Not a dedicated server.**
- Targets are scripted models, not players. No remote clients and no network latency.
- The frame interval is capped near 60 Hz, so it does not show how much headroom is left.
- Path computation CPU time was not measured separately.
- Runs disturbed by another game on the same PC are excluded from these figures and kept
  in the raw data, with the reason.
- One run showed a chasing NPC standing still for 3 seconds. The cause is not identified.

Details and raw data: [docs/performance-baseline.md](docs/performance-baseline.md) (Japanese).

## Multiplayer Verification

Enemy AI verification, run on v0.2.0: a Studio test with 1 server, 2 clients, real player
characters and R15 enemies.
Ten scenarios cover detection, target switching, cancellation, occlusion, server damage,
ForceField, death / respawn / leave, enemy removal, several enemies and client sync.
No defect in the game code was found.

- Full run: 63 of 66 checks passed. The 3 failures were traced to the test harness
  (log aggregation and position sampling time).
- Focused re-check of those areas: 23 of 23. Two seconds after an enemy stops, client and
  server positions differ by at most 0.005 studs. While moving, clients trail the server
  path by about 0.2 - 0.26 s.

**Not verified:** keyboard or touch controlled players, visual smoothness, added network
latency, published servers, and three or more players.

Details: [docs/multiplayer-validation.md](docs/multiplayer-validation.md) (Japanese).

## Known Limitations

- Line of sight is a single ray between root parts, and other enemies block it. In a
  50 NPC measurement, most moments of lost sight were caused by other NPCs.
- Search lasts 5 seconds; a long detour may not reach the last seen position in time.
- Slow path computation reduces how much a chasing enemy advances.
- A target that cannot be reached on foot is not handled specially.
- Cancellation is cooperative: a movement that never returns blocks its coordinator.
- No attack animations or animation-synchronized hit detection.
- `Heal` is the only skill, and its demo runs in Studio only.
- Rejected requests get no reply, and those stopped before `SkillService` are not logged.
- Rate limit and cooldown state is removed on leave, so rejoining resets it.
- "Server-authoritative" here means that AI and damage run on the server. It does not use
  Roblox's Server Authority (`AuthorityMode`) feature.

## Roadmap (not implemented)

CI, object pooling, inventory, data persistence, UI and stage management.

## Getting Started

Requirements: Roblox Studio, [Rokit](https://github.com/rojo-rbx/rokit), Git and the Rojo
Studio plugin. **The plugin version must match the Rojo version in `rokit.toml` (7.7.1)**;
otherwise files may not sync.

```sh
rokit install
rojo build default.project.json -o EngineeringLab.rbxl   # overwrites an existing file
rojo serve default.project.json --port 34873             # then connect the plugin
```

**Tests:** press Play. `TestRunner` runs on the Studio server and prints to Output.

**Demo:** the built place has no models. Add an anchored floor, a `SpawnLocation` and an R15
rig named `TestEnemy` directly under `Workspace` (unanchored), put the spawn more than
60 studs away, press Play and walk up to it. The enemy exposes its state in the `AIState`
attribute.

**Heal demo:** press Play, lower your character's health from the server, then press `H`.
The server prints the result and the health before and after.

**Benchmark and multiplayer scripts:** [tests/benchmarks](tests/benchmarks/README.md),
[tests/multiplayer](tests/multiplayer/README.md) (Japanese). Neither runs on a normal Play.

**Quality checks:**

```sh
stylua --check src tests
selene src tests
git diff --check
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json \
  --definitions=@roblox=<path to globalTypes.d.luau> src tests
```

The type check reports one known error: `TestRunner` loads test modules dynamically
(`Unknown require: unsupported path`).

## Project Structure

```text
src/
  Server/
    Core/         StateMachine, CancellationToken
    Network/      RateLimiter, RequestValidator, RemoteRegistry,
                  SecureRemoteHandler, RemoteEventBinding
    Skill/        SkillService
    Enemy/        EnemyController, EnemyBrain, EnemyConfig
    Combat/       AttackCooldown, DamageService
    Spatial/      LineOfSight, TargetMemory
    Navigation/   NavigationSession, MovementCoordinator, PathPlanner,
                  PathFollower, WaypointCursor, HumanoidMovement
  Shared/         Config
  Client/         Main (startup), SkillDemo (heal input)
tests/
  unit/           automated tests
  benchmarks/     load measurement
  multiplayer/    server and client verification
docs/             architecture, decisions, measurement reports
```

## Documentation

- [Architecture](docs/architecture.md)
- [Design Decisions](docs/design-decisions.md)
- [Security Architecture](docs/security.md) ([日本語](docs/security.ja.md))
- [Performance Baseline](docs/performance-baseline.md)
- [Multiplayer Validation](docs/multiplayer-validation.md)
- [Changelog](CHANGELOG.md)

## Development Workflow

Design, test design, RED, GREEN, REFACTOR, static analysis and review, integration check,
documentation, pull request. GitHub Flow with one branch per feature.

## AI-Assisted Development

AI is used in part of the development process: exploring designs, speeding up
implementation, reviewing code, listing test cases and isolating causes of problems.

Generating code with AI is not the goal in itself. The developer checks generated code
against the specification for quality and safety, and verifies and corrects it based on
test and execution results, with an emphasis on understanding the algorithms and design
decisions.

## Author

Roblox game developer / programmer with a background in business application development,
maintenance of existing systems and web front-end development.

- VBA / VB.NET / C#
- JavaScript / TypeScript
- Roblox / Luau
- 3D modeling with Blender
