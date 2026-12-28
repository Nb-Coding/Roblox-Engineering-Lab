# System Architecture

> **Summary (English):** A server-side enemy AI. `EnemyBrain` decides the state,
> `EnemyController` gathers input and dispatches actions, and `NavigationSession` owns all
> movement of one actor. Long-running work is cancelled cooperatively and stale results are
> discarded. The client has no gameplay logic yet. The rest of this document is in Japanese.

対象：v0.2.0。実装済みの構成だけを記載する。

## 1. 全体像

| 領域 | 内容 |
|---|---|
| `src/Server` | 敵AI、戦闘、視界と記憶、移動 |
| `src/Shared` | `Config`（プロジェクト名と版） |
| `src/Client` | 起動ログのみ。ゲームの処理はない |

Remote通信はない。敵の位置と属性は、Robloxの標準の複製でクライアントに届く。

```mermaid
flowchart TD
    subgraph Server
        Controller[EnemyController]
        subgraph Decision[意思決定]
            Brain[EnemyBrain]
            FSM[StateMachine]
            Config[EnemyConfig]
        end
        subgraph Perception[認識]
            Sight[LineOfSight]
            Memory[TargetMemory]
        end
        subgraph Combat[戦闘]
            Cooldown[AttackCooldown]
            Damage[DamageService]
        end
        subgraph Navigation[移動]
            Session[NavigationSession]
            Coordinator[MovementCoordinator]
            Planner[PathPlanner]
            Follower[PathFollower]
            Cursor[WaypointCursor]
            Movement[HumanoidMovement]
        end
        Token[CancellationToken]
    end
    Client[Client]

    Controller --> Brain
    Brain --> FSM
    Brain --> Config
    Controller --> Config
    Controller --> Sight
    Controller --> Memory
    Controller --> Cooldown
    Controller --> Damage
    Controller --> Session
    Session --> Planner
    Session --> Coordinator
    Session --> Follower
    Session --> Movement
    Follower --> Cursor
    Coordinator --> Token
    Session --> Token
    Server -. 標準の複製 .-> Client
```

## 2. モジュールの責務

| モジュール | 責務 | yield |
|---|---|---|
| `EnemyController` | 対象の選択、記憶の更新、状態に応じた移動と攻撃、後始末 | `step`はしない |
| `EnemyBrain` | HP、対象までの距離、記憶の有無、時刻から状態を決定。攻撃の猶予を管理 | しない |
| `StateMachine` | 状態と許可された遷移の管理。遷移定義を検証して複製する | しない |
| `EnemyConfig` | 敵AIの調整値（凍結テーブル） | しない |
| `LineOfSight` | 2点間の遮蔽をRaycastで判定 | しない |
| `TargetMemory` | 最後の目撃位置と有効期限。入力を検証する | しない |
| `AttackCooldown` | 時刻を引数に取り、攻撃の可否を判定 | しない |
| `DamageService` | ダメージ量の検証と適用。ForceFieldを考慮し、減ったHPを返す | しない |
| `NavigationSession` | 目的地の受理、経路計算、移動の依頼、状態の管理 | 内部の別スレッドでする |
| `MovementCoordinator` | 移動を直列化する。実行中1件と保留1件 | 要求側は待たない |
| `PathPlanner` | `PathfindingService`による経路計算 | する |
| `PathFollower` | ウェイポイントを順に移動。移動の前後でキャンセルを確認 | 移動関数に依存 |
| `WaypointCursor` | 経路の現在位置 | しない |
| `HumanoidMovement` | 1地点への移動。到達、失敗、キャンセル、死亡、削除、8秒の期限で終了 | する |
| `CancellationToken` | 一方向のキャンセル状態 | しない |

## 3. 1回の更新（`EnemyController.step`）

更新間隔は0.1秒。`step`はyieldせず、時間のかかる処理は`NavigationSession`側で進む。

```mermaid
flowchart TD
    A[step] --> B{敵が有効か}
    B -- No --> X[破棄して Dead]
    B -- Yes --> C[視認できる対象を選ぶ]
    C --> D[記憶を更新する]
    D --> E[EnemyBrain が状態を決める]
    E --> F{状態}
    F -- Chase --> G[対象の現在位置を目的地にする]
    F -- Search --> H[最後の目撃位置を目的地にする]
    F -- Attack --> I[生存・距離・視界を再確認して攻撃]
    F -- Idle --> J[何もしない]
    F -- Dead --> X
```

状態が`Chase`や`Search`から変わると、前の目的の移動を`stop`する。

## 4. 移動の流れ

```mermaid
sequenceDiagram
    participant C as EnemyController
    participant S as NavigationSession
    participant P as PathPlanner
    participant M as MovementCoordinator
    participant H as HumanoidMovement

    C->>S: setDestination(position)
    Note over S: 4 studs以上かつ0.5秒以上で受理
    S-->>C: すぐに戻る
    S->>P: computePath（別スレッド）
    Note over S,M: 計算中は現在の移動を続ける
    P-->>S: waypoints
    S->>M: request(movement)
    M->>M: 実行中の移動をキャンセルし終了を待つ
    M->>H: moveToWaypoint（地点ごと）
    H-->>M: 到達 / 失敗 / キャンセル
```

- 計算中に届いた新しい目的地は、最新の1件だけを保持して次に計算する
- `stop`と`destroy`は、計算中の結果を破棄し、移動をキャンセルする
- 経路の失敗は1秒後に再試行する
- `Path`は、ウェイポイントを取り出した直後に破棄する

## 5. ライフサイクルと後始末

| 事象 | 動作 |
|---|---|
| 敵の死亡 | `Humanoid.Died`で`NavigationSession`を破棄。状態は`Dead`で固定 |
| 敵の削除 | `AncestryChanged`で破棄し、更新ループを終了 |
| 対象の死亡・消失 | 記憶を消して索敵しない |
| 移動の例外 | 調停役がログに出し、次の要求を受け付ける |
| `run`の例外 | `destroy`してから再送出する |

## 6. 前提と制約

- 1体の`Humanoid`を動かすのは、その敵の`NavigationSession`だけとする。外部から直接動かすと
  排他は保証できない
- キャンセルは協調的。移動側が確認して戻る必要があり、強制終了はしない
- 敵のネットワーク所有者はサーバーに固定する
- 敵1体ごとに、独立した状態と更新ループを持つ

## 7. テスト構成

| 場所 | 内容 | 実行 |
|---|---|---|
| `tests/unit` | 単体テストと結合テスト（137件） | Playで自動 |
| `tests/benchmarks` | 負荷計測 | 明示的に呼び出す |
| `tests/multiplayer` | サーバー1・クライアント2の検証 | 明示的に呼び出す |

## 8. 未実装

CI、Remote通信と要求の検証、データ永続化、Object Pool、UI、複数の敵の一括管理
（経路計算の同時実行数の制御など）。
