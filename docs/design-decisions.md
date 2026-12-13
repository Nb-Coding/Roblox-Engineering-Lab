# Architecture Decision Records

本ドキュメントでは、開発における技術選定および
設計上の意思決定を記録します。

## ADR-001: Luau Strict Mode

### Status

Proposed

### Context

動的型付けによる実装では、型の不整合が
実行時まで検出されない可能性がある。

システムの拡張に伴い、意図しない値の受け渡しや
リファクタリング時の不具合が発生する可能性がある。

### Decision

新規モジュールでは --!strict を原則使用し、
必要に応じて型定義をShared領域に配置する。

### Alternatives

- Default type checking
- Strict type checking

### Consequences

Benefits:

- 型の不整合を早期に発見できる
- インターフェースが明確になる
- リファクタリングを支援できる

Trade-offs:

- 型定義の記述量が増える
- Roblox APIの型に対する理解が必要になる

---

## ADR-002: Server Authoritative Architecture

### Status

Proposed

### Context

クライアント側の処理は改変される可能性があり、
クライアントから送られる情報は信頼できない。

### Decision

ゲーム結果に影響する処理は
サーバー側で検証および確定する。

### Alternatives

- Client-authoritative architecture
- Server-authoritative architecture

### Consequences

Benefits:

- 不正操作への耐性を高められる
- ゲーム状態の整合性を維持しやすい

Trade-offs:

- 通信遅延への対策が必要になる
- サーバー負荷を考慮する必要がある

---

## ADR-003: Finite State Machine for Enemy AI

### Status

Proposed

### Context

敵AIに複数の行動を追加すると、
条件分岐が複雑になる可能性がある。

### Decision

敵AIの初期実装にはFSM
（Finite State Machine）を採用する。

### Alternatives

- Conditional Branching
- Finite State Machine
- Behavior Tree
- Utility AI

### Consequences

Benefits:

- 状態と遷移条件を明確にできる
- 状態ごとのテストを行いやすい
- デバッグ時に現在の状態を確認しやすい

Trade-offs:

- 状態の増加に伴い遷移管理が複雑になる
- 複雑な意思決定には別の手法が適する場合がある

---

## ADR-004: Rojo and Git-based Workflow

### Status

Proposed

### Context

コードの変更履歴、レビュー、
外部エディタでの開発環境を管理したい。

### Decision

RojoとGitを利用してLuauのソースコードを管理する。

### Consequences

Benefits:

- 変更履歴を追跡できる
- コードレビューを行いやすい
- ソースコードとドキュメントを一元管理できる

Trade-offs:

- 初期環境構築が必要になる
- Studio内の変更との同期管理が必要になる

---

## ADR Template

### Status

Proposed / Accepted / Rejected / Superseded

### Context

### Decision

### Alternatives

### Consequences

### Verification
