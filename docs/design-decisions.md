# Architecture Decision Records

> **Summary (English):** The main decisions are strict Luau, server-side combat, an FSM for
> enemy behavior, cooperative cancellation, "latest wins" movement coordination, path
> computation kept apart from movement, injected dependencies, a target switch threshold,
> an attack exit grace period, clients sending intent only, token bucket rate limiting,
> ordered request checks and per-player state cleanup. Each record lists its trade-offs. Written in Japanese.

技術選定と設計上の判断を記録する。

## ADR-001: Luau Strict Mode

**Status:** Accepted

**Context:** 型の不整合が実行時まで分からないと、モジュールが増えるほど変更が危険になる。

**Decision:** すべてのLuauファイルで`--!strict`を使う。

**Consequences:** インターフェースが明確になる。動的な読み込み（`TestRunner`）は型を解決できず、
型チェックに既知のエラーが1件残る。

## ADR-002: サーバー側で判定する

**Status:** Accepted

**Context:** クライアントの処理は改変できる。

**Decision:** 敵の意思決定、移動、ダメージをサーバーで実行する。敵のネットワーク所有者もサーバーにする。

**Consequences:** クライアントがHPを書き換えてもサーバーには反映されない（マルチプレイヤー検証で確認）。
移動中のクライアント表示は約0.2〜0.26秒遅れる。Robloxの`AuthorityMode`機能は使っていない。

## ADR-003: 敵AIにFSMを使う

**Status:** Accepted

**Alternatives:** 条件分岐、Behavior Tree、Utility AI。

**Decision:** 5状態のFSM。状態の決定（`EnemyBrain`）と実行（`EnemyController`）を分ける。

**Consequences:** 状態ごとにテストできる。行動が増えると遷移が複雑になる。

## ADR-004: RojoとGitで管理する

**Status:** Accepted

**Consequences:** 差分をレビューできる。StudioのプラグインとRojo本体の版がそろわないと同期されない。

## ADR-005: 協調的キャンセル

**Status:** Accepted

**Context:** `task.cancel`は処理の途中で止めるため、イベント接続などの後始末が保証できない。

**Decision:** 一方向の`CancellationToken`を作り、処理側には確認用の関数だけを渡す。
`PathFollower`と`HumanoidMovement`はTokenに依存しない。

**Consequences:** 後始末を書いた処理は必ず実行される。確認しない処理は止められない。

## ADR-006: 移動の調停はLatest Wins

**Status:** Accepted

**Alternatives:** 要求を順に全部実行する、実行中は新しい要求を断る。

**Decision:** 実行中1件と保留1件。新しい要求は実行中をキャンセルし、保留を置き換える。

**Consequences:** 同じHumanoidの移動が重ならない。古い要求は実行されないことがあるため、
資源は処理の中で確保する必要がある。

## ADR-007: 経路計算と移動を分ける

**Status:** Accepted

**Context:** 目的地が変わるたびに計算を打ち切ると、計算が遅い場合に移動が一度も始まらない。

**Decision:** 計算中は現在の移動を続ける。新しい目的地は最新の1件を次に計算する。
打ち切るのは`stop`と`destroy`だけ。4 studs以上かつ0.5秒以上で受理し、失敗は1秒後に再試行する。

**Consequences:** 移動は途切れにくい。経路は少し古い目的地に向かう。計算が遅いと進み方が落ちる
（1秒の遅延を加えた単発の確認で観察）。

## ADR-008: 依存性注入

**Status:** Accepted

**Context:** プレイヤー、時刻、経路計算に直接依存すると、競合や境界値を再現できない。

**Decision:** `EnemyController`は対象・時刻・移動、`NavigationSession`は経路計算・位置・移動・時刻を
関数として受け取る。省略すると本番の実装を使う。

**Consequences:** 実時間を待たずに境界値を検証できる。引数と型の定義が増える。

## ADR-009: 最後の目撃位置だけを索敵する

**Status:** Accepted

**Decision:** 見えない対象の現在位置は使わない。記憶は5秒で失効し、到達したら消す。
対象が死亡・消失した場合は索敵しない。

**Consequences:** 隠れれば逃げられる。長い回り込みは5秒で打ち切られる。

## ADR-010: 対象の切り替えにしきい値を設ける

**Status:** Accepted

**Context:** 距離がほぼ同じ2人がいると、最寄りが入れ替わるたびに対象と経路が変わる。

**Decision:** 現在の対象が有効な間は、別の対象が3 studs以上近い場合だけ切り替える。

**Verification:** 同じ条件（10秒間、0.5秒ごとに最寄りが交代）で、対象の切り替えは19回から0回。

## ADR-011: 攻撃状態の猶予時間

**Status:** Accepted（距離のヒステリシス案は不採用）

**Context:** 対象が6 studs付近を往復すると`Attack`と`Chase`が繰り返される。

**Alternatives:** 開始5.5 studs・維持6 studsの距離のヒステリシス。5.5〜6 studsで近づけない対象が
攻撃されなくなるため不採用。

**Decision:** 開始は6 studsのまま。範囲外が連続0.6秒で`Chase`。7 studsを超えたら即時。
対象が変わったら猶予を引き継がない。ダメージは6 studs以内だけ。

**Verification:** 実NPCでの往復の条件で、状態遷移は21回から1回。範囲外が0.6秒以上続く往復では
振動が残る。猶予中は追わないため、往復条件のダメージは80から70に減った。

## ADR-012: 計測と検証をゲーム本体から分ける

**Status:** Accepted

**Decision:** ベンチマークとマルチプレイヤー検証は`tests/`の下に置き、明示的に呼んだ場合だけ実行する。
結果は、除外した実行を含めて保存する。

**Consequences:** 本体コードを変えずに検証できる。自動実行（CI）はまだない。

## ADR-013: クライアントは操作の要求だけを送る

**Status:** Accepted

**Context:** クライアントの処理は改変できるため、送られた回復量やHPは信用できない。

**Decision:** クライアントはスキルIDだけを送る。回復量、クールダウン、生存の確認はサーバーの
`SkillService`が持つ。ここでの「サーバー主導」は、Robloxの`AuthorityMode`機能ではない。

**Consequences:** 回復量をクライアントから指定できない。クライアント側の予測はなく、結果はHPの
複製で分かる。

## ADR-014: トークンバケットで通信頻度を制限する

**Status:** Accepted

**Decision:** プレイヤーごとに、容量と補充速度を持つトークンバケットを使う。時刻は引数で渡す。
回復デモは容量2、毎秒1回分。スキルのクールダウン（3秒）とは別に持つ。

**Consequences:** 短い連続操作を許しつつ、継続する大量の要求を抑える。実時間を待たずにテストできる。
ネットワークやエンジンの受信自体は止められない。実際のRemote通信での結果は詳細未記録。

## ADR-015: 要求の検証は決まった順で行う

**Status:** Accepted

**Decision:** 頻度制限、引数の個数（ちょうど1個）、入力の検証、実行の順に処理する。
検証と実行の例外は捕捉し、理由を戻り値にする。

**Consequences:** 不正な要求も制限の対象になり、そのトークンを消費する。クライアントには理由を
返さない。`ValidationError`と`ExecutionError`は、戻り値を使わない現状ではログに残らない。

## ADR-016: プレイヤーの識別と状態はサーバーで管理する

**Status:** Accepted

**Decision:** `OnServerEvent`が渡すプレイヤーの`UserId`を使い、クライアントが送る値で識別しない。
1つのRemoteへの二重の接続はエラーにする。退出時にプレイヤーごとの状態を削除する。

**Consequences:** 他人になりすました要求ができず、退出後の状態が残らない。入り直すと通信頻度制限と
クールダウンはリセットされる。
