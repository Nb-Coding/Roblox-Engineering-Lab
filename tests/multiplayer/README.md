# マルチプレイヤー検証

サーバー1つとクライアント2つで、敵AIをシナリオ実行します。通常のPlayや単体テストでは起動しません。

## 手順

1. Rojoを同期する（**プラグインとサーバーの版をそろえる**。不一致だと同期されない）
2. 編集モードの Command Bar で実行する（プラグイン権限が必要）

```lua
print(require(game.ServerScriptService.EngineeringLabTests.multiplayer.Launcher).run())
```

   集計と位置同期だけを確認する場合は `run("final-check")`（約2分）

3. テスト用のウィンドウが3つ開く。約5分間、操作せずに待つ
4. 終了すると、各項目の合否がJSONで返る。一時スクリプトは自動で削除される。場所は保存しない

| ファイル | 役割 |
|---|---|
| `Launcher.luau` | テストの起動と後片付け |
| `Scenarios.luau` | サーバー側のシナリオと判定 |
| `ClientProbe.client.luau` | クライアント側の移動、状態の記録、退出 |

`ModuleScript`を書き換えた後にCommand Barから再実行する場合は、古い読み込み結果が使われるため、
Studioを開き直すか、`Launcher`を複製して`require`してください。
