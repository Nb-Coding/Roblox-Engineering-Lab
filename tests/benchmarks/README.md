# Enemy AI ベンチマーク

`EnemyBenchmark.luau` は `ModuleScript` です。呼び出さない限り何も実行されません。
`TestRunner` は `tests/unit` だけを実行するため、テストでも起動しません。

## 手順

1. **Roblox Player（ゲーム）を終了する**（タスクに残ったプロセスも含む）。他の重いアプリを閉じ、電源を接続する
2. `rojo serve default.project.json --port 34873` を起動して Studio を接続する
3. Play を開始し、Output に `[TestRunner] Total` が出るまで待つ
4. 別の PowerShell でPCの状態の記録を始める

   ```powershell
   powershell -File tests/benchmarks/watch-host.ps1 -Seconds 355 -OutFile docs/benchmark-data/<日付>-host.csv
   ```

5. Command Bar をサーバー側に切り替えて実行し、**すぐに Studio を前面にして、終わるまで操作しない**

```lua
local B = require(game.ServerScriptService.EngineeringLabTests.benchmarks.EnemyBenchmark)

task.spawn(function()
    for round = 1, 3 do
        for _, count in { 0, 50 } do -- 全条件なら { 0, 1, 10, 25, 50 }
            local r = B.run({ npcCount = count })
            print(round, count, game:GetService("HttpService"):JSONEncode(r))
        end
    end
end)
```

6. 出力された全実行のJSONを、除外するものも含めて `docs/benchmark-data/<日付>.jsonl` に保存する
7. 実行ごとに frame P95 と `damage` を確認する。NPCがいる条件で `damage` が0なら、その回は
   攻撃の負荷を測れていないので原因を調べる

記録時間は6実行で約355秒です。実行数を増やす場合は `-Seconds` も増やしてください。

`run` は1回ずつ順番に呼んでください。同じ場所を使うため、並行して呼ぶと結果が壊れます。

| オプション | 既定値 | 意味 |
|---|---|---|
| `npcCount` | 必須 | NPC数 |
| `warmupSeconds` | 5 | 計測前の待ち時間 |
| `measureSeconds` | 30 | 計測時間 |
| `aiEnabled` | `true` | `false` はAIなしでNPCだけを置く（比較用） |
| `synchronized` | `false` | `true` は全NPCの更新を同じフレームで開始する |

## 計測環境の中身

- 140×140 studs の床と壁8枚。座標 `(-5000, 500, -5000)` に生成し、終了後に破棄する
- R15 NPC を10体ごとの列に6 studs間隔で配置する
- 模擬の対象5体が、固定の円軌道を毎秒8 studsで周回する（プレイヤーではない）
- NPCの更新開始は0.1秒の中に分散させる

## 値の読み方

- `frame`：`Heartbeat` の間隔（ms）。60Hzの上限があるため、余裕の大きさは分からない
- `heartbeat` / `physics`：`Stats.HeartbeatTimeMs` / `Stats.PhysicsStepTimeMs`
- `step` / `aiFrame`：`EnemyController.step` の1回分 / 1フレーム内の合計（ms）
- `path`：経路計算の所要時間（ms）。**待ち時間を含み、CPU時間ではない**
- `damage`：計測中に模擬対象5体が受けたダメージの合計。対象のHPは `1e6`
- フレーム間隔のP95が25msを超えただけでは除外しない。外部干渉（別のゲームの実行など）を
  確認できた場合だけ除外し、値は残して、事実と理由を記録する
- `watch-host.ps1` の列：`studioForeground`、`robloxPlayerRunning`、Studio とそれ以外の
  CPU使用率。条件を満たさない区間がないかを確認する
- Studio の Play の値であり、専用サーバーの性能ではない
