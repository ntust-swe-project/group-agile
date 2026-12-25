# Story 011 證據：簡單模式

> **Story**：`production/epics/orbit-shift/story-011-simple-mode.md`（Issue #61）
> **Type**：Logic　**截圖日期**：2026-12-23　**引擎**：Godot 4.7.2，1920×1080 視窗

## 對照驗收條件

測試檔：`station_ops_test.gd`（單元）、`ops_panel_test.gd` 與 `simple_mode_test.gd`（整合，跑真的主場景）。

| 驗收條件 | 證據 |
| --- | --- |
| 左鍵設優先房間，不能直接指揮個人 | 02；`test_priority_room_beats_the_kind_order`、`test_no_order_names_a_colonist` |
| 三個有冷卻與代價的站務指令 | 02、04；`test_order_needs_its_cooldown_before_it_works_again`、`test_overtime_repairs_faster_and_tires_faster`、`test_sealed_room_takes_no_damage_and_no_new_worker_until_it_opens` |
| 房間出事會失去功能，畫面說得出影響 | 02（房名下方的字，例如 `Walking -40%`）；`test_every_room_says_what_is_lost_and_the_percentage_is_right` |
| 三人各有專長，可開關「依專長工作」 | 02；`test_specialist_repairs_own_kind_faster`、`test_work_by_specialty_changes_who_repairs_and_the_outcome_of_the_first_three_days` |
| 暫停與 1x／2x／4x，暫停時可下指令 | 03；`test_orders_priority_and_modules_work_in_a_pause` |
| 每 2 天三選一升級，有等級上限 | 05；`test_maxed_upgrades_are_not_offered` |
| S05 的自動修復模組繼續可用 | 02；`test_module_repair_restores_what_the_room_does` 等 4 個 |
| 提示音可靜音 | `test_sound_plays_and_can_be_muted_by_key_and_by_button` |
| 第 1～3 天每天至少一次有意義的選擇 | `simple_mode_test.gd` 的第 1、2、3 天各一個測試，用 3 個種子 |
| 數值在資料檔，規則有自動測試 | `assets/data/station_ops.json`；見下方測試結果 |
| 作者以外的人玩過前 3 天 | **還沒有**，見下方「試玩」 |

## 測試結果

單元 314、整合 54，共 368 個，0 失敗（2026-12-25，已合併最新 main `c65a30f`）。

## 決定有沒有用：整局模擬

`tools/balance/simulate.gd`，每種玩法 12 局（種子 601～612，調數值時沒用過）。

| 玩法 | 撐到第 30 天 | 剩下的完整度 | 失敗那天 |
| --- | --- | --- | --- |
| 什麼都不做 | 0 / 12 | — | 第 9～24 天 |
| 只蓋模組 | 0 / 12 | — | 第 16～24 天 |
| 只下指令、不蓋模組 | 12 / 12 | 28～52 | — |
| 每 10 秒才看一次 | 12 / 12 | 1～28 | — |
| 指令與模組都用 | 12 / 12 | 33～54 | — |

- 不做決定會輸，做決定會贏，代表玩家的決定有影響。
- 三種會下指令的玩法全贏，**可能太簡單**。模擬的玩家知道所有規則，真人試玩兩輪都在第 21 天輸，見下方「試玩」，所以模擬不能代表真人的難度。
- 什麼都不做時有 3 局在第 9 天全員累垮，比完整度歸零早很多。

原本的數值（專長 1.75 倍、Better tools +25%、Hull plating -15%）調低成 1.5 倍、+15%、-10%。

## 和開始選單（S12）的銜接

| 試接時的問題 | 處理 |
| --- | --- |
| Menu 按鈕和音效按鈕重疊 | Menu 改窄，變速與音效往左移；重疊測試加入 Menu 按鈕 |
| 關掉選單會解除玩家自己按的暫停 | `pause_menu.gd` 還原打開前的狀態 |
| 只用鍵盤無法開始，也選不了升級 | 開場與升級的按鈕可以用方向鍵和 Enter |
| 結束的瞬間按空白鍵會跳過結算 | 結算畫面前 0.6 秒不收按鍵與滑鼠按下 |

## 開 PR 前的 code review

照 Retro 決議 4，2026-12-24 由 AI 跑 `/code-review`（high），找到 3 個問題，都修了。新測試在修正前的程式上會失敗，修正後通過。

| 問題 | 處理 | 測試 |
| --- | --- | --- |
| 升級畫面跳出的瞬間，按空白鍵或點房間會誤選升級，而且不能反悔 | 前 0.6 秒不收按鍵與滑鼠按下 | `test_input_as_the_upgrade_choice_opens_does_not_choose` |
| 已經在封閉房間裡的人不修新的故障，和遊戲說明不符 | 只擋外面的人 | `test_colonist_waiting_in_a_sealed_room_repairs_what_breaks_there` |
| 結束的瞬間點滑鼠會跳過結算 | 原本只擋按鍵，現在也擋滑鼠 | `test_click_as_the_run_ends_does_not_skip_the_result_and_the_next_click_works` |

封閉規則改了，所以上面的模擬是修正後重跑的。試玩用的 `chore/61-simple-mode-playtest` 還沒有這些修正。

## 試玩

| 誰 | 日期 | 玩到第幾天 | 看不懂或覺得無聊的地方 | 難度 |
| --- | --- | --- | --- | --- |
| anitaaa17（第 1 輪） | 留言於 2026-12-25 | 第 21 天輸，C（39） | 不緊張，看不出快輸了 | 覺得很簡單，但輸了 |
| anitaaa17（第 2 輪，蓋滿模組） | 留言於 2026-12-25 | 第 21 天輸，C（39） | 蓋滿模組後更不知道要做什麼 | 覺得很簡單，但輸了 |

- 原文與 7 個小改動、3 個大方向：[#61 留言](https://github.com/ntust-swe-project/group-agile/issues/61#issuecomment-8044607938)。對方確認前 3 天的驗收條件沒問題。
- PO 決定先合，平衡與這些建議之後另開提案或 story：[#61 留言](https://github.com/ntust-swe-project/group-agile/issues/61#issuecomment-8060824396)。
- 試玩的是 `591f909`，不含上面 code review 的 3 個修正；修正後的版本還沒有人試玩。

## 已知限制

- 截圖的狀態是直接擺出來的，不是玩出來的；06 的 Repairs 數字也是擺的。
- 提示音不夠有警告感（試玩意見），這張不改。
- 介面是英文，中文留給 S13。
