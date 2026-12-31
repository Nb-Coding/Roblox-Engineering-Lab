[English](README.md) | **日本語**

# Roblox Engineering Lab

Roblox / Luauの技術ポートフォリオです。サーバー側で動く敵AIと、検証を通したクライアントから
サーバーへのスキル要求を、型を付けた小さくテストしやすいモジュールで構築し、動作・性能・限界を
計測して記録しています。

![Luau](https://img.shields.io/badge/Language-Luau%20--!strict-00A2FF)
![Rojo](https://img.shields.io/badge/Workflow-Rojo-7957D5)
![Version](https://img.shields.io/badge/Version-v0.3.0-blue)
![Tests](https://img.shields.io/badge/Tests-192%2F192%20%28Studio%29-brightgreen)

完成したゲームではなく、ゲームシステムの技術デモです。

## 概要

| 分野 | 内容 |
|---|---|
| 敵AI | 有限状態機械（`Idle` / `Chase` / `Attack` / `Search` / `Dead`）、視界判定、目標記憶、経路探索 |
| 非同期処理 | 協調的キャンセル、Latest Wins方式の移動調停、古い結果の破棄 |
| 戦闘 | サーバー側での攻撃直前の再検証、クールダウン、ForceField対応 |
| 通信 | 通信頻度制限、入力検証、サーバー側でのプレイヤー識別と状態の後始末 |
| スキル | サーバーが実行とクールダウンを管理する回復スキル（Studio限定のデモ） |
| テスト容易性 | 時刻、対象、経路計算、移動の依存性注入 |
| 品質 | 自動テスト192件、StyLua、Selene、Luau strictの型チェック |
| 性能 | NPC 50体までの負荷計測（生データあり） |
| マルチプレイヤー | Studioのサーバー1・クライアント2でのスクリプト検証 |

テストと計測の結果は、Roblox Studioで実行して手作業で記録したものです。CIは未導入です。

## 技術的な見どころ

敵AIの実装で実際に起きる問題と、本プロジェクトでの対処です。

| 問題 | 対処 | コード |
|---|---|---|
| 移動中に新しい目的地が届く | 協調的にキャンセルし、後始末を待ってから最新の要求だけを開始。`task.cancel`は使わない | [`MovementCoordinator`](src/Server/Navigation/MovementCoordinator.luau) |
| 遅い経路計算が、不要になってから完了する | 要求IDとTokenで、古い結果が状態を変えないようにする | [`NavigationSession`](src/Server/Navigation/NavigationSession.luau) |
| `MoveToFinished:Wait()`が戻らないことがある | 毎フレーム確認し、タイムアウト・死亡・削除・キャンセルで終了。接続は必ず解除 | [`HumanoidMovement`](src/Server/Navigation/HumanoidMovement.luau) |
| 距離の近い2人の間で対象が入れ替わり続ける | 別の対象が3 studs以上近い場合だけ切り替える | [`EnemyController`](src/Server/Enemy/EnemyController.luau) |
| 攻撃距離付近で`Attack`と`Chase`が振動する | 範囲外が連続0.6秒で追跡へ。7 studsを超えたら即時 | [`EnemyBrain`](src/Server/Enemy/EnemyBrain.luau) |
| 対象が壁の裏に隠れる | 最後に見た位置だけを最大5秒索敵する | [`TargetMemory`](src/Server/Spatial/TargetMemory.luau) |

対象選択と攻撃距離の改善は、同じ条件で変更前後の状態遷移回数と対象切り替え回数を比較しました
（[設計上の意思決定](docs/design-decisions.md)）。

## システム構成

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

### 敵の状態遷移

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Chase : 対象を視認
    Idle --> Attack : 6 studs以内
    Chase --> Attack : 6 studs以内
    Attack --> Chase : 7 studs超、または範囲外が0.6秒
    Chase --> Search : 視界を喪失
    Attack --> Search : 視界を喪失
    Search --> Chase : 再発見
    Search --> Attack : 6 studs以内で再発見
    Search --> Idle : 到達または記憶の期限切れ
    Chase --> Idle : 対象の消失
    Attack --> Idle : 対象の消失
    Idle --> Dead
    Chase --> Dead
    Attack --> Dead
    Search --> Dead
    Dead --> [*]
```

各モジュールの責務、処理の流れ、ライフサイクルは[アーキテクチャ](docs/architecture.md)を参照してください。

## 通信セキュリティと回復スキル

クライアントが送るのは「使いたいスキル」だけです。実行の可否と回復量はサーバーが決めます。

```mermaid
sequenceDiagram
    participant C as Client（SkillDemo）
    participant B as RemoteEventBinding
    participant H as SecureRemoteHandler
    participant S as SkillService

    C->>B: FireServer("Heal")
    Note over B: playerはエンジンが渡す
    B->>H: handleRequest(player.UserId, ...)
    Note over H: 1. 通信頻度制限<br/>2. 引数はちょうど1個<br/>3. 1〜32バイトの文字列
    alt 検証に失敗
        Note over H: 破棄し、何も実行しない
    else すべて通過
        H->>S: tryUseSkill(userId, skillId)
        Note over S: 既知のスキル、生存、クールダウン
        S->>S: HPを20回復（MaxHealthまで）
    end
    Note over C,S: 応答は返さない。HPは標準の複製でクライアントに届く
```

| モジュール | 責務 |
|---|---|
| [`RateLimiter`](src/Server/Network/RateLimiter.luau) | トークンバケット。デモはプレイヤーごとに連続2回まで、毎秒1回分を補充 |
| [`RequestValidator`](src/Server/Network/RequestValidator.luau) | 型、範囲、サイズ、有限値の検証 |
| [`RemoteRegistry`](src/Server/Network/RemoteRegistry.luau) | RemoteEventの作成と再利用。不正な名前、重複、衝突を拒否 |
| [`SecureRemoteHandler`](src/Server/Network/SecureRemoteHandler.luau) | 頻度制限、引数の個数、入力検証、実行。例外を捕捉 |
| [`RemoteEventBinding`](src/Server/Network/RemoteEventBinding.luau) | Remoteごとに1つの処理を接続し、退出時にプレイヤーの状態を解放 |
| [`SkillService`](src/Server/Skill/SkillService.luau) | `Heal`：HPを20回復（`MaxHealth`まで）、クールダウン3秒、生存中のみ |

通信頻度制限を最初に確認するため、拒否される要求もトークンを消費します。

**Studioの2クライアントで確認：** 回復スキルの操作と、不正なデータ型、余分な引数、未定義の
スキルでは回復しないこと。

**詳細未記録：** 実際のRemote通信でのレート制限の結果。制限の動作は自動テストで確認しています。

これらはアプリケーションレベルの対策です。RobloxエンジンやOSなど、プラットフォーム側の脆弱性や
RCE（リモートコード実行）を防ぐものではありません。脅威モデルと限界は
[セキュリティアーキテクチャ](docs/security.ja.md)を参照してください。

## テスト

Roblox Studioのサーバーで192件すべて合格しました。

| スイート | 件数 | スイート | 件数 |
|---|---:|---|---:|
| EnemyController | 20 | RequestValidator | 11 |
| EnemyBrain | 18 | PathFollower | 8 |
| StateMachine | 14 | HumanoidMovement | 8 |
| RateLimiter | 12 | SkillService | 8 |
| AttackCooldown | 11 | WaypointCursor | 7 |
| MovementCoordinator | 10 | RemoteRegistry | 6 |
| NavigationSession | 10 | DamageService | 5 |
| TargetMemory | 10 | LineOfSight | 5 |
| SecureRemoteHandler | 10 | SkillNetwork（結合） | 5 |
| NavigationCancellation（結合） | 4 | RemoteEventBinding | 3 |
| CancellationToken | 4 | PathPlanner | 3 |
| | | **合計** | **192** |

```text
[TestRunner] Total: 192 | Passed: 192 | Failed: 0 | Load failed: 0
```

ロジックだけのテストと、実際のHumanoidや`PathfindingService`を使うテストがあります。

## 性能

R15のNPC 50体と模擬の対象5体。30秒×3回の中央値です。
v0.2.0で計測した値で、v0.3.0では再計測していません。

| 項目 | 0体 | 50体 |
|---|---:|---:|
| サーバーのフレーム間隔 P95 | 18.04 ms | 18.10 ms |
| AIの`step`時間（1フレーム合計、平均） | - | 0.40 ms |
| AIの`step`時間（1フレーム合計、P95） | - | 1.24 ms |
| 経路計算（30秒あたり） | 0 | 2325 |

数値は次の条件とあわせて読んでください。

- PC 1台のRoblox Studio Playで計測（Intel Core Ultra 7 255U、31.5GB）。**専用サーバーではありません**
- 対象はスクリプトで動く模擬モデルで、プレイヤーではありません。別クライアントと通信遅延はありません
- フレーム間隔は約60Hzで頭打ちのため、余裕の大きさは分かりません
- 経路計算のCPU時間は単独では測っていません
- 同じPCで別のゲームを実行していた回は、この値から除外し、理由とともに生データに残しています
- 1回の実行で、追跡中のNPCが3秒間停止しました。原因は未特定です

詳細と生データ：[性能の基準値](docs/performance-baseline.md)

## マルチプレイヤー検証

v0.2.0で実施した敵AIの検証です。Studioのサーバー1・クライアント2で、実際のプレイヤー
キャラクターとR15の敵を使いました。
検知、対象切り替え、キャンセル、遮蔽、サーバー側ダメージ、ForceField、死亡・復活・退出、
敵の削除、複数の敵、状態同期の10項目を確認し、ゲーム本体の不具合は見つかりませんでした。

- 全体実行：66件中63件合格。不合格の3件は検証スクリプト側の原因（ログの集計と位置の取得時刻）
- 該当項目の再検証：23件中23件合格。敵の停止から2秒後の、サーバーとクライアントの位置の差は
  最大0.005 studs。移動中のクライアントは、サーバーの経路を約0.2〜0.26秒遅れて追う

**未確認：** キーボードやタッチで操作するプレイヤー、見た目の滑らかさ、通信遅延を加えた状態、
公開サーバー、3人以上。

詳細：[マルチプレイヤー動作検証](docs/multiplayer-validation.md)

## 既知の制約

- 視界判定はルートパーツ間の1本のRaycastで、他の敵も遮蔽物になります。NPC 50体の計測では、
  見失った場面の多くが他のNPCによるものでした
- 索敵は5秒のため、回り込みが長いと最後の目撃位置に届かない場合があります
- 経路計算が遅いと、追跡中の敵の進み方が遅くなります
- 歩いて到達できない対象への特別な対応はありません
- キャンセルは協調的なため、戻らない移動処理があると調停役が停止します
- 攻撃アニメーションや、アニメーションと同期したヒット判定はありません
- スキルは`Heal`のみで、デモはStudioでだけ動きます
- 拒否した要求には応答を返さず、`SkillService`より前で止まった要求はログにも出しません
- 通信頻度制限とクールダウンの状態は退出時に削除するため、入り直すとリセットされます
- 「サーバー権威」は、AIとダメージ処理をサーバーで実行するという意味です。Robloxの
  Server Authority（`AuthorityMode`）機能は使っていません

## 今後の予定（未実装）

CI、Object Pool、インベントリ、データ永続化、UI管理、ステージ管理。

## セットアップ

必要なもの：Roblox Studio、[Rokit](https://github.com/rojo-rbx/rokit)、Git、Rojo Studioプラグイン。
**プラグインの版は`rokit.toml`のRojo（7.7.1）とそろえてください**。不一致だと同期されない場合があります。

```sh
rokit install
rojo build default.project.json -o EngineeringLab.rbxl   # 同名のファイルは上書きされます
rojo serve default.project.json --port 34873             # 起動後にプラグインから接続
```

**テスト：** Playを実行すると、`TestRunner`がStudioのサーバーで動き、Outputに結果を表示します。

**デモ：** ビルドしたPlaceにはモデルがありません。Anchoredの床、`SpawnLocation`、`Workspace`直下に
`TestEnemy`という名前のR15のRig（Anchoredなし）を配置し、スポーンを60 studsより離して、
Playしてから近づきます。敵の状態は`AIState`属性で確認できます。

**回復デモ：** Playを実行し、サーバー側でキャラクターのHPを減らしてから`H`キーを押します。
結果と前後のHPがサーバーのOutputに表示されます。

**ベンチマークとマルチプレイヤー検証：** [tests/benchmarks](tests/benchmarks/README.md)、
[tests/multiplayer](tests/multiplayer/README.md)。どちらも通常のPlayでは実行されません。

**品質チェック：**

```sh
stylua --check src tests
selene src tests
git diff --check
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json \
  --definitions=@roblox=<globalTypes.d.luauのパス> src tests
```

型チェックには既知のエラーが1件あります。`TestRunner`がテストモジュールを動的に読み込むためです
（`Unknown require: unsupported path`）。

## ディレクトリ構成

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
  Client/         Main（起動処理）, SkillDemo（回復の入力）
tests/
  unit/           自動テスト
  benchmarks/     負荷計測
  multiplayer/    サーバーとクライアントの検証
docs/             設計、意思決定、計測の報告
```

## ドキュメント

- [アーキテクチャ](docs/architecture.md)
- [設計上の意思決定](docs/design-decisions.md)
- [セキュリティアーキテクチャ](docs/security.ja.md)（[English](docs/security.md)）
- [性能の基準値](docs/performance-baseline.md)
- [マルチプレイヤー動作検証](docs/multiplayer-validation.md)
- [変更履歴](CHANGELOG.md)

## 開発の進め方

設計、テスト設計、RED、GREEN、REFACTOR、静的解析とレビュー、結合確認、ドキュメント、
Pull Request。機能単位のブランチを使うGitHub Flowです。

## AI-Assisted Development

開発工程の一部ではAIを活用しています。

AIによるコード生成そのものを目的とするのではなく、設計の検討、実装の効率化、
コードレビュー、テストケースの洗い出し、原因の切り分けなどに活用しています。

生成されたコードについては、開発者自身が仕様との整合性、品質、安全性を確認し、
実行結果やテストに基づいて修正・検証します。
アルゴリズムの理解と設計判断を重視し、技術を継続的に習得していきます。

## 開発者

Robloxのゲーム開発者 / プログラマー。業務アプリケーション開発、既存システムの保守改修、
Webフロントエンド開発の経験があります。

- VBA / VB.NET / C#
- JavaScript / TypeScript
- Roblox / Luau
- Blenderによる3Dモデリング
