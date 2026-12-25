# Story 013 證據：中文與英文切換

> **Story**：`production/epics/orbit-shift/story-013-language.md`（Issue #63）
> **Type**：UI　**截圖日期**：2026-12-25　**引擎**：Godot 4.7.2，1920×1080 視窗
> **底**：`main` 的 `7f0ba87`（S11 已 merge），全套測試 391/391 通過

每個畫面各拍中文（`-zh`）與英文（`-en`）一張，放在 `story-013-language/`。

## 對照驗收條件

測試檔：`translation_test.gd`（單元，查翻譯表）、`language_test.gd`（整合，跑真的選單與主場景）。

| 驗收條件 | 證據 |
| --- | --- |
| 預設繁體中文 | `test_first_start_is_chinese_and_the_choice_is_remembered`；清空設定後直接開遊戲，第一個畫面是中文 |
| 選單與遊戲中都能切換 | 01（右上角）、03 與 04（「選單」按鈕下方）；`test_menu_button_changes_the_whole_menu_and_back`、`test_button_works_over_the_pause_menu` |
| 切換後不用重開局 | `test_button_in_the_game_changes_the_screen_and_the_run_goes_on`、`test_open_upgrade_choice_is_translated_and_keeps_the_selected_card` |
| 記住選擇 | 同第一列的測試；切成英文後關掉再開，仍是英文 |
| 中文字型內建 | `assets/fonts/noto_sans_tc_subset.woff2`；`test_the_font_has_every_character` |
| 來源與授權寫進 `CREDITS.md` | Story 013 那一條；從列出的來源重跑 `tools/font/subset.py`，得到相同的字形 |
| 人名維持英文 | 03；`test_people_keep_their_names` |
| 有測試檢查每一句都有翻譯 | `translation_test.gd` 掃資料檔、程式與場景；`test_no_english_is_left_on_any_chinese_screen` 掃 11 種畫面 |
| 只改顯示文字，不改規則與數值 | `assets/data/`、`data/` 沒有變更；S11 原本的測試仍通過 |
| 沒有文字被切掉或超出面板 | 01～06；`test_no_text_leaves_its_panel_or_the_screen`、`test_panels_overlap_neither_each_other_nor_the_station`，兩種語言各跑一次 |

## 測試會不會真的擋下錯誤

故意改壞再跑，每一種都有測試失敗：

| 改壞什麼 | 失敗的測試 |
| --- | --- |
| 從翻譯表刪掉「Mag boots」 | `test_every_text_in_the_data_files_is_translated` |
| 拿掉一句的 `tr()` | `test_every_text_that_is_put_together_or_drawn_goes_through_tr`、`test_no_english_is_left_on_any_chinese_screen` |
| 用了字型沒有的字 | `test_the_font_has_every_character` |
| 把「封艙」換成很長的句子 | `test_no_text_leaves_its_panel_or_the_screen` |
| 場景裡的一句字中間換行（Windows 取出成 CRLF 就對不到翻譯） | `test_every_text_in_the_scenes_is_translated` |

## 決定

| 項目 | 決定 | 誰 |
| --- | --- | --- |
| 切換按鈕 | 按鈕顯示另一種語言的名稱；遊戲中固定在「選單」按鈕下方，按一下就換 | AI 提出 |
| 用詞 | 沿用原型 #52 的用詞：breach 破洞、fault 故障、seal 封艙；integrity 用「完整度」 | AI 提出 |
| 船員改稱「殖民者」 | 和 game brief、story、報告一致 | anitaaa17（PR #78 review） |
| 遊戲名稱 | 維持 ORBIT SHIFT | 沿用原型 |
| 自動測試 | 一律跑英文，不讀也不寫玩家的設定檔 | 沿用原型 |

## 已知限制

- 結算畫面沒有切換按鈕，回選單後可以切換。
- 人物頭上的狀態代號（W、Z 等）與人名縮寫不翻譯，和提案 #57 一致。
- 截圖用軟體繪圖（OpenGL）拍；遊戲預設是 Forward+。

## 簽核

| 角色 | 簽核 | 誰 | 日期 |
| --- | --- | --- | --- |
| 畫面負責人（PO） | [x] 接受翻譯結果，之後有問題再補修正；同意由 AI 代為逐項驗收 | yichieh-chen | 2026-12-25 |
| 試玩（作者以外） | [x] 在 Windows 用滑鼠試玩：切換、記住選擇、版面、人名都通過；暫停選單漏翻一句與兩個用詞已照 review 修改 | anitaaa17 | 2026-12-25 |
