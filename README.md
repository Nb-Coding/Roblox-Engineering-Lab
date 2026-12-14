# Roblox Engineering Lab

A technical portfolio focused on designing, implementing, and testing reusable,
maintainable, and scalable game systems with Roblox and Luau.

Roblox / Luauを使用したゲームシステムの設計・実装・技術検証を行う
エンジニアリングポートフォリオです。

![Luau](https://img.shields.io/badge/Language-Luau-00A2FF)
![Rojo](https://img.shields.io/badge/Workflow-Rojo-7957D5)
![Version](https://img.shields.io/badge/Version-v0.1.0-blue)
![Test results](https://img.shields.io/badge/Verified_tests-40%2F40-brightgreen)

## Overview

ゲーム開発における汎用的なシステムを、独立したモジュールとして設計・実装し、
テストを通じて仕様と動作を検証するプロジェクトです。

動作するコードを作るだけでなく、第三者が理解しやすい命名、責務の分離、
型安全性、保守性、拡張性、セキュリティを重視しています。
パフォーマンスについても今後、計測と検証を進めます。

v0.1.0では、有限状態機械（FSM）、敵AI、攻撃クールダウン、
サーバー側のダメージ処理および自動テスト基盤を実装しています。

## Current Release — v0.1.0

- **State Machine** — 許可された状態遷移、初期状態・遷移定義の検証、終端状態の管理
- **Enemy AI** — 最寄りの生存プレイヤーの検知、距離に応じた行動判断、追跡・攻撃・死亡状態
- **Attack Cooldown** — 敵ごとに独立した攻撃間隔の管理、入力値検証、待機によるAI更新の停止を回避
- **Damage Service** — ダメージ量の検証、残りHPを上限とするダメージ処理、死亡済みの対象・ForceFieldへの対応
- **Test Infrastructure** — Roblox Studio内で動作するテストランナー、アサーションヘルパー、正常系・境界値・異常系テスト

2026-12-14のStudioテストで **40 / 40 PASS** を確認しています。
バッジは確認済みのテスト結果を示すもので、CIによる自動更新ではありません。

## Technical Stack

| Tool / Technology    | Purpose                                |
| -------------------- | -------------------------------------- |
| Roblox Studio        | 実行環境・ゲーム内動作検証             |
| Luau (`--!strict`)   | 型安全性を意識したスクリプト開発       |
| Rojo                 | ファイルベースの開発・Studioとの同期   |
| Rokit                | 開発ツールの管理                       |
| Luau Language Server | 型チェック・エディター支援             |
| StyLua               | コードフォーマット                     |
| Selene               | 静的解析（Lint）                       |
| Git / GitHub         | バージョン管理・ブランチ・Pull Request |

## Architecture

```mermaid
flowchart TD
    Demo[EnemyDemo] --> Controller[EnemyController]
    Controller --> Brain[EnemyBrain]
    Brain --> FSM[StateMachine]
    Controller --> Cooldown[AttackCooldown]
    Controller --> Damage[DamageService]
    Controller --> Config[EnemyConfig]
    Brain --> Config
    Controller --> Humanoid[Roblox Humanoid / Movement]
    Damage --> Humanoid
```

| Module            | Responsibility                                               |
| ----------------- | ------------------------------------------------------------ |
| `StateMachine`    | 状態と許可された遷移を管理                                   |
| `EnemyBrain`      | HPとターゲットまでの距離から行動状態を決定                   |
| `EnemyController` | ターゲット検索、移動、攻撃直前の再検証、戦闘処理の呼び出し   |
| `EnemyConfig`     | HP、移動速度、検知距離、攻撃距離、攻撃力、攻撃間隔などの設定 |
| `AttackCooldown`  | 攻撃の可否と次回判定に必要な時刻を管理                       |
| `DamageService`   | ダメージ量の検証と適用、実際に減少したHPを返す               |

### Enemy State Machine

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Chase
    Idle --> Attack
    Chase --> Idle
    Chase --> Attack
    Attack --> Idle
    Attack --> Chase
    Idle --> Dead
    Chase --> Dead
    Attack --> Dead
    Dead --> [*]
```

行動判断とRoblox APIによる実際の移動・攻撃を分離しています。
`Dead` は遷移先を持たない終端状態です。

### Combat Flow

```mermaid
flowchart TD
    A[Attack state] --> B{Target alive and in range?}
    B -- No --> E[Skip attack]
    B -- Yes --> C{Cooldown ready?}
    C -- No --> E
    C -- Yes --> D[DamageService.applyDamage]
    D --> F{Protected by ForceField?}
    F -- Yes --> G[No damage]
    F -- No --> H[Apply capped damage]
```

攻撃間隔の判定には時刻を引数として渡し、AIの更新ループを停止させない設計を採用しています。
実行時はサーバー側の `time()`、テスト時は任意の時刻を使用するため、実時間の経過を待たずに境界値を検証できます。
ForceFieldで攻撃が防がれた場合も、攻撃試行としてクールダウンを消費します。

### Project Structure

```text
src/
  Shared/
  Server/
    Core/
      StateMachine.luau
    Enemy/
      EnemyConfig.luau
      EnemyBrain.luau
      EnemyController.luau
    Combat/
      AttackCooldown.luau
      DamageService.luau
    EnemyDemo.server.luau
  Client/
tests/
  helpers/
    Assert.luau
  unit/
    StateMachine.spec.luau
    EnemyBrain.spec.luau
    AttackCooldown.spec.luau
    DamageService.spec.luau
  TestRunner.server.luau
docs/
  architecture.md
  design-decisions.md
  specs/
    state-machine.md
```

主要なファイルのみを記載しています。

## Engineering Principles

| Principle                                      | Application                                                      |
| ---------------------------------------------- | ---------------------------------------------------------------- |
| Type Safety                                    | `--!strict`、Optional型、nilチェック、引数・戻り値の型定義       |
| Readability                                    | 関数名・変数名から目的や役割が伝わる自己説明的なコード           |
| Separation of Concerns / Single Responsibility | 行動判断・操作・攻撃間隔・ダメージ処理の分離                     |
| Server Authority                               | ターゲット検知、攻撃可否、ダメージ適用をサーバー側で実行         |
| Reusability                                    | 敵AIに依存しないStateMachine、AttackCooldown、DamageService      |
| Testability                                    | ロジックの分離、外部からの時刻入力、独立したテストフィクスチャ   |
| Defensive Programming                          | 不正な状態定義、負数、無限大、NaNなどの入力を検証                |
| Performance Awareness                          | 攻撃判定でAI更新をブロックしない設計。負荷計測と最適化は今後実施 |

## Systems & Roadmap

| System              | Scope                                                     | Status      |
| ------------------- | --------------------------------------------------------- | ----------- |
| State Machine       | FSM / Transition Validation                               | Implemented |
| Enemy AI            | State-based Behavior / Target Detection / Direct Movement | Implemented |
| Combat              | Cooldown / Distance Check / Damage / ForceField           | Implemented |
| Test Infrastructure | Test Runner / Assertions / Automated Tests                | Implemented |
| Line of Sight       | Raycast-based Visibility / Obstacle Check                 | Planned     |
| Pathfinding         | Obstacle-aware Navigation                                 | Planned     |
| Networking          | Multiplayer Validation / Remote Security                  | Planned     |
| Performance         | Profiling / Load Testing                                  | Planned     |
| CI                  | Automated Quality Checks                                  | Planned     |
| Inventory           | Item Management                                           | Planned     |
| Skill               | Skill Execution / Cooldown Integration                    | Planned     |
| Data Persistence    | Save / Load                                               | Planned     |
| Object Pool         | Resource Management                                       | Planned     |
| UI Management       | Event-driven UI                                           | Planned     |
| Stage Management    | Stage Lifecycle                                           | Planned     |

### Current Limitations

- 敵の移動は直接追跡（`Humanoid:MoveTo()`）を使用しており、障害物回避は未実装です。
- 攻撃判定は距離ベースです。Raycastによる視界判定や、アニメーションと同期したヒット判定は未実装です。
- マルチプレイヤーでの負荷・通信・ネットワーク所有権に関する検証は今後の課題です。
- 現在はゲームシステムの技術デモであり、完成したゲーム作品ではありません。

## Testing & Quality Assurance

### Automated Test Results

Verified: 2026-12-14 / Roblox Studio (Server)

| Test Suite     | Passed | Failed |  Total |
| -------------- | -----: | -----: | -----: |
| StateMachine   |     14 |      0 |     14 |
| EnemyBrain     |     10 |      0 |     10 |
| AttackCooldown |     11 |      0 |     11 |
| DamageService  |      5 |      0 |      5 |
| **Total**      | **40** |  **0** | **40** |

```text
[TestRunner] Total: 40 | Passed: 40 | Failed: 0 | Load failed: 0
```

主な検証内容は、状態遷移の妥当性、インスタンス間の独立性、
検知距離・攻撃距離の境界値、クールダウンの境界値と状態保持、
不正な数値の拒否、致死ダメージ、死亡済みの対象、ForceField保護です。

StateMachine・EnemyBrain・AttackCooldownのロジックテストに加え、
DamageServiceでは実際のRoblox Humanoidを用いたコンポーネントテストを行っています。

### Manual Integration Testing

| Scenario                                             | Result                        |
| ---------------------------------------------------- | ----------------------------- |
| Idle / Chase / Attackの切り替え                      | Verified                      |
| プレイヤーへの追跡・ダメージ・死亡                   | Verified                      |
| リスポーン時のForceFieldによる保護                   | Verified                      |
| 手動で追加したForceFieldの保護                       | Requires further verification |
| 攻撃間隔の実測、攻撃停止条件、複数プレイヤーでの検証 | Requires further verification |

自動テストの結果と実際のゲーム内動作を区別して記録しています。

### Smoke Test Results

Verified: 2026-12-13

| Test Case               | Result |
| ----------------------- | ------ |
| Rojo Build              | PASS   |
| Server Script Execution | PASS   |
| Client Script Execution | PASS   |
| Shared Module Loading   | PASS   |
| Rojo Live Sync          | PASS   |

## Development Workflow

1. Requirements Definition / System Design
2. Test Design
3. RED — 期待する理由でテストが失敗することを確認
4. GREEN — 仕様を満たす実装を作成し、テストを通過させる
5. REFACTOR — テスト結果を維持しながら可読性・保守性を改善
6. Static Analysis / Code Review / Integration Testing
7. Documentation / Pull Request / Merge

GitHub Flowを採用し、機能単位のブランチで実装・検証・レビューを進めます。
パフォーマンスの計測が必要な機能については、別途プロファイリングを実施する方針です。

## Documentation

- [Architecture](docs/architecture.md)
- [Design Decisions](docs/design-decisions.md)
- [State Machine Specification](docs/specs/state-machine.md)

## Getting Started

### Prerequisites

- Roblox Studio
- Rokit
- Rojo Studio Plugin
- Git

### Install Development Tools

リポジトリのルートディレクトリで実行します。

```sh
rokit install
```

### Build

```sh
rojo build default.project.json -o EngineeringLab.rbxl
```

生成した `EngineeringLab.rbxl` をRoblox Studioで開きます。

### Development / Live Sync

```sh
rojo serve default.project.json --port 34873
```

Rojo Studio Pluginから `localhost:34873` に接続します。
ブランチ切り替え時はPlayを停止し、RojoをDisconnectしてサーバーを停止してから切り替え、再接続する運用とします。

### Run Automated Tests

Roblox StudioでPlay（F5）を実行します。
Studioのサーバー側でTestRunnerが実行され、Outputウィンドウにテスト結果が表示されます。

### Run Enemy & Combat Demo

ビルドしたPlaceにテスト用モデルが含まれていない場合は、Studioで以下の構成を用意します。

1. `Workspace` に床（Anchored）と `SpawnLocation` を配置する。
2. R15などのHumanoidを持つRigを作り、`Workspace` 直下に `TestEnemy` という名前で配置する。
3. Rigに `Humanoid` と `HumanoidRootPart` が存在し、移動を妨げるAnchored設定がないことを確認する。
4. スポーン位置を敵から検知範囲外（例：70 studs）に配置する。
5. Play（F5）を開始し、敵に近づいて追跡と攻撃を確認する。

`EnemyDemo` はStudio内で実行され、`TestEnemy` を起動対象とします。
敵の `AIState` 属性とOutputウィンドウの `[EnemyAI]` / `[Combat]` ログで動作を確認できます。

### Code Quality Checks

```sh
stylua src tests
stylua --check src tests
selene src tests
git diff --check
```

Luau Language Serverによる型チェックも開発時に実施します。

## AI-Assisted Development

開発工程の一部ではAIを活用しています。

AIによるコード生成そのものを目的とするのではなく、設計の検討、実装の効率化、
コードレビュー、テストケースの洗い出し、原因の切り分けなどに活用しています。

生成されたコードについては、開発者自身が仕様との整合性、品質、安全性を確認し、
実行結果やテストに基づいて修正・検証します。
アルゴリズムの理解と設計判断を重視し、技術を継続的に習得していきます。

## Author

Roblox Game Developer / Programmer

業務アプリケーション開発・既存システムの保守改修・Webフロントエンド開発の経験を活かし、
Roblox / Luauによるゲームシステム開発に取り組んでいます。

Background:

- Business Application Development / System Maintenance
- Web / Frontend Development
- VBA / VB.NET / C#
- JavaScript / TypeScript
- Roblox / Luau
- 3D Modeling with Blender
