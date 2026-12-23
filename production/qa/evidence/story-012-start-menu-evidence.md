# Story 012 證據：開始選單

> **Story**：`production/epics/orbit-shift/story-012-start-menu.md`（Issue #62）
> **Type**：UI　**截圖日期**：2026-12-23　**引擎**：Godot 4.7.2，1920×1080 視窗

## 設計決定

| 項目 | 決定 | 誰 |
| --- | --- | --- |
| 版面 | 三種設計稿（太空站外景、艦橋螢幕、船員角色）選「太空站外景」 | PO |
| 按鍵提示 | 不用文字，改用鍵帽圖示：L 形、裡面寫 ENTER 的 Enter 鍵，方向鍵與 Esc 同一套 | PO |
| 遊戲中回選單 | 先暫停再問一次，因為沒有存檔，回選單這局就結束 | AI 提出 |

## 對照驗收條件

| 驗收條件 | 證據 |
| --- | --- |
| 開遊戲先進選單，不直接開始計時 | 01；`main_scene_load_test.gd` |
| 選單有開始遊戲（選模式）、離開 | 01 |
| 模式清單由資料決定，沒做好的不顯示 | `assets/data/game_modes.json`；01（一個模式）、02（兩個模式的版面，經營模式為模擬資料）；`game_modes_test.gd` |
| 每個模式一句話說明 | 01、02 |
| 遊戲中回選單；結算可再玩一次或回選單，狀態完全重置 | 03、04；`start_menu_flow_test.gd` |
| 鍵盤與滑鼠都能操作 | 用真實輸入事件跑過，見下方 |
| 有測試確認選單、遊戲、選單、再一局 | `test_menu_to_run_and_back_starts_a_fresh_run` |
| `godot --path .` 第一個畫面是選單 | 01 是開 `run/main_scene` 拍的 |

## 怎麼重現

- 測試：`tests/integration/menu/`、`tests/unit/core/game_modes_test.gd`。
- 實際操作：臨時腳本對執行中的遊戲送鍵盤與滑鼠事件，依序為：↓、↑ 換選項；Enter 開始；Esc 暫停、再按繼續；滑鼠點 Menu、Back to menu、模式卡；結算畫面按 Enter 再玩一次、↓ 加 Enter 回選單；選單按 Esc 離開。每一步的場景、暫停狀態與天數都符合預期。

## 已知限制

- 文字是英文，和遊戲其他畫面一致；中文與語言按鈕由 story 013 加上，選單右上角留給它。
- 結算畫面只加按鈕，外觀統一由 story 017 處理。
- 截圖用軟體繪圖（OpenGL）拍；遊戲預設是 Forward+。

## 簽核

| 角色 | 簽核 | 誰 | 日期 |
| --- | --- | --- | --- |
| 畫面負責人（PO） | [x] Approved | yichieh-chen（看過截圖後同意；尚未在自己的電腦試玩） | 2026-12-23 |
