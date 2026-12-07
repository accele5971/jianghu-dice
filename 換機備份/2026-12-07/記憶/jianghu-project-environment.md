---
name: jianghu-project-environment
description: 江湖骰（武俠戰棋）專案的環境限制與驗證方式：Unity 路徑、智慧型應用程式控制、自動試玩指令
metadata:
  node_type: memory
  type: project
  originSessionId: 97acaff5-5b58-4055-8164-4b0b03c230fe
  modified: 2026-12-07T09:03:22.019Z
---

專案在 `D:\健保屬\G`，Unity 6.3 LTS 武俠回合制戰棋「江湖骰」。接手前先讀專案根目錄的 `交接.md` 與 `骨架.md`。

- Unity 編輯器在 `D:\Unity\6000.3.12f1\Editor\Unity.exe`（winget 裝在 D 槽，Unity Hub 不認得）。不要用 Hub 上的 6000.6.10f1 開專案，會升級專案。
- 這台電腦開著 Windows「智慧型應用程式控制」，自己編譯的未簽章 exe 與 .NET 組件不能執行；`dotnet build` 可以。使用者在 2026-11-26 明確說「不動」這個設定。
- 驗證方式：關掉編輯器後用 `-batchmode -executeMethod Jianghu.EditorTools.SmokeTest.Run` 跑自動試玩，看 `Tests~/shots/` 的截圖與 `result.txt`；跑完把編輯器開回來。
- `Tests~\ViewCheck` 的 `dotnet build` 固定有 2 個 UGUI 原始碼的錯誤，可忽略。
- 2026-11-30 下午起，應用程式控制連 Unity 自己的 `BeeBuildProgramCommon.dll`（未簽章）也擋，Unity 無法編譯腳本、自動試玩跑不起來（`editor.log`：應用程式控制原則已封鎖此檔案 0x800711C7）。使用者當天決定「先只靠編譯檢查往下做」。開工時先試跑一次自動試玩看恢復了沒；恢復的話先補跑累積的測試（細節在專案的 `交接.md`）。
- 2026-12-07 `/team` 第 1 輪健檢實測：自動試玩又能跑了（沒人動過設定，原因不明，只跑一次），`result.txt` 是 4 個 problem（熟練度起點、離開主地圖清場後回自由行動、難度、敵人逃跑），尚未修。不要再假設 Unity 被擋，開工先實測。
- 2026-12-07 新增 `設計/00-開發規劃.md`（七關里程碑 G0～G6、94 項去向；是提案，`計畫.md` 未回寫）。使用者當天說「不需要完全依照舊有文件，有任何更好的工具或想法都可以執行」。
- 第二階段的計畫表是專案根目錄的 `計畫.md`（使用者 2026-11-30 確認的第二版，十個系統、83 個工作項目），照它的順序做。

**Why:** 使用者常不在電腦前、無法即時操作，所以改動必須能自行驗證；應用程式控制是使用者決定保留的安全設定。

**How to apply:** 改完程式先做編譯檢查，再跑自動試玩看截圖；不要嘗試繞過應用程式控制。相關：[[jianghu-style-and-workflow]]
