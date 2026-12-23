# Story 012: 開始選單

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: Ready
> **Issue**: #62
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: —

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Sprint 目標「遊戲選單畫面」；PO 決定保留兩種模式、由選單選擇

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From PO 在 2026-12-23 Planning 的決定:*

- [ ] 開遊戲先進選單，不直接開始計時
- [ ] 選單有：開始遊戲（選模式）、離開
- [ ] 模式清單由資料決定；目前只有一個模式也能正常顯示，還沒做好的模式不顯示
- [ ] 每個模式有一句話說明玩法差異
- [ ] 遊戲中可以回到選單；結算畫面可以再玩一次或回選單，重新開始時狀態完全重置
- [ ] 鍵盤與滑鼠都能操作
- [ ] 有測試確認選單能進入遊戲、回到選單後能再開一局
- [ ] `godot --path .` 開起來第一個畫面就是選單

---

## Implementation Notes

- 可以先用現有的 main 版本當第一個模式，不用等 S11
- `run/main_scene` 改成選單時，`EPIC.md`「整合約定」與 `main_scene_load_test.gd` 要一起更新
- 語言選項由 S13 加上，先留位置

---

## Out of Scope

- 存檔、音量等設定頁
- 各模式的玩法內容

---

## Files

- `src/ui/start_menu.tscn`、`src/ui/start_menu.gd`、`src/ui/start_menu_backdrop.gd`
- `src/ui/mode_card.tscn`、`src/ui/mode_card.gd`、`src/ui/key_hint.gd`、`src/ui/menu_theme.tres`
- `src/ui/pause_menu.tscn`、`src/ui/pause_menu.gd`、`src/ui/scene_flow.gd`
- `src/core/game_modes.gd`、`assets/data/game_modes.json`
- `project.godot`、`src/main.tscn`、`src/ui/result_screen.gd`、`src/ui/result_screen.tscn`
- `assets/art/defence/`、`assets/art/keys/`、`assets/fonts/`、`CREDITS.md`
- `tests/integration/main/`、`tests/integration/menu/`、`tests/unit/core/game_modes_test.gd`

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: 選單、模式選擇、回選單的畫面截圖，保留於 `production/qa/evidence/`，並由負責人簽核

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/orbit-shift/story-013-language.md`, `production/epics/orbit-shift/story-014-colony-economy.md`, `production/epics/orbit-shift/story-017-formal-ui.md`
