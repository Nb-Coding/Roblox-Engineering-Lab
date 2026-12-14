# Roblox Engineering Lab

A technical portfolio focused on reusable, maintainable,
and scalable game systems built with Roblox and Luau.

Roblox / Luauを使用したゲームシステムの設計・実装・
技術検証を行うエンジニアリングポートフォリオです。

## Overview

本リポジトリでは、ゲーム開発における汎用的な
システムの設計・実装・検証を行います。

動作するコードを作成するだけでなく、
保守性、拡張性、型安全性、パフォーマンス、
セキュリティを考慮した設計を目指します。

## Technical Stack

- Roblox Studio
- Luau
- Rojo
- Git / GitHub

## Engineering Principles

- Type Safety（型安全性）
- Separation of Concerns（関心の分離）
- Single Responsibility（単一責任）
- Server Authority（サーバー主導）
- Reusability（再利用性）
- Testability（テスト容易性）
- Performance Optimization（性能最適化）

## Systems

| System           | Description            | Status  |
| ---------------- | ---------------------- | ------- |
| Enemy AI         | FSM / Pathfinding      | Planned |
| Combat           | Damage / Hit Detection | Planned |
| Inventory        | Item Management        | Planned |
| Skill            | Cooldown Management    | Planned |
| Data Persistence | Save / Load            | Planned |
| Object Pool      | Resource Management    | Planned |
| UI Management    | Event-driven UI        | Planned |
| Stage Management | Stage Lifecycle        | Planned |

## Documentation

- [Architecture](docs/architecture.md)
- [Design Decisions](docs/design-decisions.md)

## Development Workflow

1. Requirements Definition
2. System Design
3. Implementation
4. Code Review
5. Testing
6. Performance Verification
7. Refactoring
8. Documentation

## AI-Assisted Development

開発工程の一部ではAIを活用します。

AIによるコード生成を目的とするのではなく、
設計の検討、実装の効率化、コードレビュー、
テストケースの洗い出しなどに活用します。

生成されたコードについては、開発者自身が
仕様との整合性、品質、安全性を確認します。

## Author

Roblox Game Developer / Programmer

Background:

- Business Application Development
- Web / Frontend Development
- VBA / VB.NET / C#
- JavaScript / TypeScript
- Luau
- 3D Modeling with Blender

## Getting Started

### Prerequisites

- Roblox Studio
- Rokit
- Rojo Studio Plugin

### Install Development Tools

```sh
rokit install
```

### Build

```sh
rojo build -o EngineeringLab.rbxl
```

### Development

```sh
rojo serve
```

Open EngineeringLab.rbxl in Roblox Studio
and connect using the Rojo plugin.

### Smoke Test

Start a Play session in Roblox Studio.

Expected output:

- Server initialized successfully
- Client initialized successfully

## Smoke Test Results

Tested: 2026-12-13

| Test Case               | Result |
| ----------------------- | ------ |
| Rojo Build              | PASS   |
| Server Script Execution | PASS   |
| Client Script Execution | PASS   |
| Shared Module Loading   | PASS   |
| Rojo Live Sync          | PASS   |

Development server port: 34873

## Implemented Systems

### State Machine

A reusable finite state machine implemented in strict Luau.

- Closure-based encapsulation
- Transition validation
- Defensive copying
- Terminal state support
- Independent instances
- 14 passing unit tests

### Unit Testing Infrastructure

A lightweight testing framework for Roblox Studio.

- Independent test execution
- Error isolation using pcall
- Generic equality assertions
- String containment assertions
- Expected and actual value diagnostics
- Automatic test result aggregation

## Quality Verification

| Metric               | Result   |
| -------------------- | -------- |
| Total unit tests     | 14       |
| Passed               | 14       |
| Failed               | 0        |
| Module load failures | 0        |
| Failure isolation    | Verified |

## Documentation

- [State Machine Specification](docs/specs/state-machine.md)
- [Design Decisions](docs/design-decisions.md)

## Development Roadmap

- [x] Development environment
- [x] State machine
- [x] Unit testing infrastructure
- [ ] Enemy AI
- [ ] Pathfinding
- [ ] Combat system
- [ ] Multiplayer networking
- [ ] Performance profiling
- [ ] Continuous integration
