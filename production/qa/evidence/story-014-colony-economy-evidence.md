# Story 014 證據：經營模式的資源與蓋機器

> **Story**：`production/epics/orbit-shift/story-014-colony-economy.md`（Issue #64）
> **Type**：Logic　**截圖日期**：2026-12-25　**引擎**：Godot 4.7.2，1920×1080 視窗

## 對照驗收條件

測試檔：`power_grid_test.gd`、`colony_config_test.gd`、`station_integrity_repair_test.gd`（單元）、
`colony_rules_test.gd` 與 `colony_mode_test.gd`（整合，跑真的 `src/colony.tscn`）。

| 驗收條件 | 證據 |
| --- | --- |
| 從選單進入；簡單模式不變 | 01；`test_simple_mode_has_no_colony_and_its_own_curve`；下方「簡單模式有沒有變」 |
| 自己的危機曲線檔 | `assets/data/crisis_curve_colony.tres`；`test_shipped_colony_curve_is_its_own_file` |
| 四種資源互相牽動 | 04；`test_meal_turns_food_into_waste`、`test_recycler_turns_waste_into_parts_with_crew_work`、`test_burner_turns_waste_into_power` |
| 每房 2 個機器位；蓋之前看得到費用、耗電、副作用 | 02、03；`test_build_list_shows_cost_power_and_side_effect_of_every_machine`、`test_shipped_texts_match_the_shipped_numbers` |
| 機器要電也要人力；一張優先清單決定 | 04；`test_short_power_goes_by_the_priority_list`、`test_machine_that_nobody_empties_waits_for_the_crew` |
| 機器越多故障越多；房間出事機器停擺 | `test_more_machines_cause_more_faults`、`test_machine_in_a_broken_room_uses_no_power_and_makes_no_progress` |
| 自動化用服務手臂 | 04；`test_arm_repairs_a_fault_in_its_room_while_the_crew_sleeps`、`test_colony_scene_uses_service_arms_instead_of_repair_modules` |
| 隨時看得到存量與增減 | 02、04 上方四格；`test_stock_tiles_show_amount_and_change_of_all_four` |
| 第 1～3 天有事可做、有目標提示 | 02、04、07（中文）；`test_every_one_of_the_first_three_days_builds_something_by_following_the_goal`（3 個種子） |
| 數值在資料檔，規則有自動測試 | `assets/data/colony.json`；見下方測試結果 |
| 作者以外的人玩過前 3 天 | **還沒有**，見下方「試玩」 |

## 測試結果

單元 350、整合 113，共 463 個，0 失敗（main `507bf03` 加上這張與下方 code review 的修正）。

故意改壞 13 條規則（用餐、供電順序、手臂分工、開場平靜時間、危機叫人、房間停擺、補船體門檻、磨損、
燃燒爐保留量、飢餓、疲勞上限、修宿舍不睡著、封艙），每一條都有測試失敗。「房間停擺」原本抓不到，補了測試才抓到。

## 簡單模式有沒有變

同一支 `tools/balance/simulate.gd`、同樣的種子 701～704，在 main `7f0ba87` 和這個 branch 各跑一次
（`idle`、`good`、`casual` 各 4 局）：12 局的輸出逐字相同。

## 決定有沒有用：整局模擬

`tools/balance/simulate_colony.gd`，每種玩法 12 局（種子 7001～7012，調數值時沒用過）。

| 玩法 | 撐到第 30 天 | 剩下的完整度 | 失敗那天 |
| --- | --- | --- | --- |
| 什麼都不蓋 | 0 / 12 | — | 第 12～18 天 |
| 照目標提示蓋 4 台 | 12 / 12 | 39～82 | — |
| 蓋滿 11 台 | 12 / 12 | 8～42 | — |
| 蓋滿，但每 10 秒才看一次 | 5 / 12 | 8～14 | 第 24～29 天 |

- 照提示蓋比蓋滿安全：多蓋的機器會分走人力、增加故障，也用掉可以補船體的零件。
- 模擬的玩家知道所有規則，真人的難度要等試玩。

模擬找到、已修正的問題：

| 問題 | 處理 |
| --- | --- |
| 有 2 局在第 5、6 天全員累垮：修宿舍的人快修好時累倒、進度歸零，之後沒人能睡也沒人能修 | 經營模式中，修宿舍的人會修完才去睡 |
| 第 1 天的磨損故障可能打斷開場的平靜時間 | 先排故障，再把時間往後移 |
| 最後一個目標要玩家蓋 8 台，但蓋滿更容易輸 | 目標改成提醒零件可以補船體；磨損由每 8 台一次改成每 12 台一次 |

## 開 PR 前的 code review

照 Retro 決議 4，2026-12-25 由 AI 跑 `/code-review`（high），找到 3 個問題，都修了。

| 問題 | 處理 | 驗證 |
| --- | --- | --- |
| 機器的開關面板開著時，右鍵封艙沒反應，只會關掉面板 | 只有正在擺機器時才攔下右鍵 | `test_right_click_seals_a_room_while_switches_are_open_but_not_while_placing` |
| 宿舍同時有兩個危機時，累壞的人修完第一個就去睡，之後沒人能睡也沒人能修，全員累垮 | 宿舍還有沒人修的危機就接著修 | `test_worn_out_colonist_repairs_both_crises_of_the_dorm_before_sleeping` |
| 機器畫得比原圖暗，因為 shader 多乘了一次貼圖顏色 | 拿掉那次相乘 | 08；種植櫃的平均顏色由 (89, 110, 79) 變成 (133, 153, 121) |

兩個新測試在修正前的程式上會失敗。修正後重跑上面的 48 局模擬，結果和表格相同；簡單模式抽 2 局和修正前逐字相同。

## 試玩

| 誰 | 日期 | 玩到第幾天 | 看不懂或覺得無聊的地方 | 難度 |
| --- | --- | --- | --- | --- |
| TODO(人填) | | | | |

## 已知限制

- 02～05、07 是修 shader 之前拍的，機器比現在暗；現在的樣子看 08（機器由腳本直接擺放）。
- 02～05 是用腳本送出滑鼠與鍵盤輸入玩出來的，部分機器由腳本直接擺放；06 的結束是直接觸發的，所以完整度不是 0。
- 補船體來自 #56，不在這張的驗收條件裡；沒有它，蓋機器對撐過 30 天幾乎沒有幫助。
