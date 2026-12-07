---
name: jianghu-team-kit
description: 江湖骰專案 2026-12-07 裝了多 agent 協作包（/team 留言板、授權清單、無人值守防護、壓縮前留檔）；來源、路徑、尚未核定與尚未實跑的狀態
metadata:
  node_type: memory
  type: project
  originSessionId: 4c730d09-8ccb-4304-a5d1-4433134f4df2
  modified: 2026-12-07T09:03:22.261Z
---

2026-12-07 使用者要求在江湖骰（`D:\健保屬\G`）搭「多 agent 留言板＋主管拍板＋壓縮前留檔」。這套東西同一天已在 `D:\健保屬\IMA_AI` 做好並打成可攜包，所以是用那個包裝進來再改寫，不是重造。

- 可攜包：`E:\claude-work\package\claude-team-kit\`（`install.mjs`、`README.md`）。重裝或裝到別的專案用它。
- 裝進本專案的檔案：`.claude/board/`（`board.mjs`、`授權清單.md`、`team.config.json`）、`.claude/commands/team.md`、`.claude/hooks/`（`compact-archive.mjs`、`unattended-guard.sh`）、`.claude/settings.json` 三段 hook。
- 路徑：工作根目錄 `E:\claude-work\jianghu`（貼文 outbox、實測複本），留檔 `E:\claude-archive\transcript-archive\D------G\`。C 槽只剩約 16 GB，留檔與複本不要放 C 槽。
- `team.md` 與 `授權清單.md` 已改寫成江湖骰版本：角色 主管／程式／設計／健檢／審核／報告；同時只有 `程式` 一個 session 可以改 `Assets/`、`Tests~/`；流程 健檢 → 開工確認單 → 實作 → 審核 → 收尾。
- 授權：使用者 2026-12-07 核定全面放權，原話「這個是我自己的專案可以隨便做，給所有授權」。專案內的決定（設計缺口、計畫調整、提交與推送到 `origin`、刪除已進版控的東西、套件）主管都可拍板，但仍要寫依據、交審核複核、列進總結。不涵蓋：應用程式控制、權限與防護設定、換 Unity 版本、專案以外的事。這個放權只適用江湖骰；IMA_AI 的授權清單沒有改。
- 狀態（2026-12-07）：已跑完第 1 輪 `/team`（產出開發規劃；主管被審核提了五則異議，都屬「待裁示的事實或後果寫漏、把使用者開工的話掛成對確認單的回答、用一般訊息下決定沒同步更正待裁示」）；hook 只用模擬輸入在暫存副本上測過，還沒被真實的壓縮觸發過。
- 壓縮後若收到「【壓縮前留檔】」開頭的注入文字，那是 `compact-archive.mjs` 產生的提醒，照它派背景子代理蒸餾記憶。
- 無人值守旗標開了之後 agent 關不掉（只有使用者能在終端機關）。測試一律在暫存副本做，不要在真專案開旗標。
- 無人值守防護在本專案是選用的：使用者明說要開才開，不開時照 `交接.md` 每做完一個系統提交並推送。

**Why:** 使用者常不在電腦前，想讓 agent 在他上班時自己往下做，回來只審拍板與待裁示。

**How to apply:** 使用者說要開始協作時，在主管 session 用 `/team 主管`。使用者對拍板的評語要存成 feedback 記憶。相關：[[jianghu-project-environment]]、[[jianghu-style-and-workflow]]
