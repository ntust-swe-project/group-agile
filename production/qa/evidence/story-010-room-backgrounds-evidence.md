# Story 010 證據：六間房的側視背景

> **Story**：`production/epics/orbit-shift/story-010-room-backgrounds.md`（Issue #60）
> **Type**：Visual/Feel　**截圖日期**：2026-12-23　**引擎**：Godot 4.7.2，1920×1080 視窗

## 對照驗收條件

| 驗收條件 | 證據 |
| --- | --- |
| 六間房各有背景，遮住房名也認得出 | 02、04；`room_art_test.gd` 檢查每間房都有圖、比例正確 |
| 壓暗、低彩度，標示最清楚，灰階分得出 | 02（三種標示同時出現）、03（灰階）；`room_art_test.gd` 檢查 95% 的像素比最暗的標示色更暗，彩度低於最不鮮明的標示色的三分之一 |
| 房名保留；沒有圖的房間照畫底色 | 02；`test_room_without_a_background_still_draws` |
| 沒有 3D 節點 | 只有六張 `.webp`，用 `draw_texture_rect` 畫 |
| 只換背景，不改規則與數值 | 程式只改 `src/ui/station_view.gd` |
| ai-log、CREDITS、commit footer | `log-eden2289.md`、`CREDITS.md` |

## 過程與決定

| 步驟 | 結果 | 決定 |
| --- | --- | --- |
| 直接用原型的圖 | 機房反應爐的亮青色比 `FAULT` 的藍色虛線搶眼，花園的燈太亮 | 不直接用 |
| `tools/room_art/mute.py`：彩度減半、壓低高光 | 標示變成畫面上最鮮明的東西 | 採用 |

原圖放回去時，`room_art_test.gd` 會失敗（機房太彩、花園太亮）。

## 怎麼重現

用 `story-008-side-view-station-evidence.md` 的 `states_s08.gd`：模式 `A` 得到 04，`C` 得到 01（改版前的 main）。
02 是模式 `C` 再加上這段，放在設定 `_blocked_seconds` 之後；03 是 02 轉灰階。

```gdscript
var ar = root.get_node("Main/AutoRepair")
ar.set_process(false)
for room: StringName in [&"dorm", &"engine", &"garden"]:
	ar.build_points.add(ar.module_cost)
	ar.build(room)
```

## 已知限制

- 房間之間的門口仍是原本的灰色，和背景不太搭；這張只換房間背景，留給 S17。
- 截圖裡的狀態是直接擺出來的，還沒有人實際玩過這一版。

## 簽核

| 角色 | 簽核 | 誰 | 日期 |
| --- | --- | --- | --- |
| 美術／畫面負責人 | [x] 有條件同意 | eden2289（條件：和本機的原型差不多；尚未開這個版本的遊戲看過） | 2026-12-23 |

條件的比對（AI 做的）：六張圖和 `chore/52-playable-prototype` 用的是同一批原圖，構圖相同，只有彩度與高光調低。
