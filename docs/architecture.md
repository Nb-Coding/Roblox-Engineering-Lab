# System Architecture

## 1. Purpose

本ドキュメントでは、Roblox Engineering Labにおける
システム構成および共通設計方針を定義します。

現時点では初期設計であり、実装・検証結果に応じて
継続的に更新します。

## 2. Architecture Overview

システムを以下の3つの領域に分離します。

- Server
- Client
- Shared

### Architecture Diagram

```mermaid
flowchart TD
    Player[Player]
    Client[Client Controller]
    Remote[RemoteEvent / RemoteFunction]
    Server[Server Service]
    Logic[Game Logic]
    Data[Data Persistence]
    Shared[Shared Types / Config]

    Player --> Client
    Client -->|Request| Remote
    Remote --> Server
    Server -->|Response| Remote
    Remote --> Client
    Server --> Logic
    Server --> Data
    Shared -.-> Client
    Shared -.-> Server
```

## 3. Server Responsibilities

- ゲームの進行管理
- 戦闘およびダメージ計算
- 敵AIの制御
- プレイヤー状態の管理
- クライアントからの要求の検証
- データの保存および読み込み

ゲームの結果に影響する重要な処理は
原則としてサーバー側で管理します。

## 4. Client Responsibilities

- プレイヤー入力
- UI制御
- カメラ制御
- サウンド
- 視覚的なエフェクト
- サーバーから受信した状態の表示

クライアントから送信された情報は
信頼できる情報として扱いません。

## 5. Shared Responsibilities

- 型定義
- 共通定数
- 公開可能な設定値
- 共通ユーティリティ
- 通信インターフェースの定義

機密情報やサーバー専用ロジックは
Shared領域に配置しません。

## 6. Module Design

各モジュールは責務を明確にし、
不要な依存関係を避けます。

- Service: システム全体の制御
- Controller: クライアント側の制御
- StateMachine: 状態および遷移の管理
- Config: 設定値の管理
- Types: 型定義
- Utility: 汎用処理

## 7. Coding Standards

- 新規Luauモジュールでは --!strict を原則使用
- 明確な命名規則
- マジックナンバーの排除
- 循環依存の回避
- 不要なグローバル変数の禁止
- イベント接続の適切な解放
- エラー処理および境界値の考慮

## 8. Security

- Server-side Validation
- Remote Request Validation
- Rate Limiting
- Cooldown Validation
- Ownership Validation

重要な値やゲーム結果を
クライアント側の申告のみで確定しません。

## 9. Performance

- 不要なフレーム単位の処理を削減
- インスタンス生成・破棄の頻度を考慮
- 経路探索の実行頻度を管理
- ネットワーク通信量を考慮
- Roblox Studioの計測ツールによる検証

最適化は推測ではなく、計測結果をもとに行います。

## 10. Testing Strategy

- Unit Testing
- Integration Testing
- Multiplayer Testing
- Edge Case Testing
- Performance Testing
- Security Testing

## 11. Future Improvements

- Automated Testing
- CI/CD
- Dependency Injection
- Object Pooling
- Profiling and Benchmarking
