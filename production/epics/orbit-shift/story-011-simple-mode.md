# Story 011: 簡單模式：優先房間、站務指令與升級

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: Complete
> **Issue**: #61
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-25

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Proposal #53、#54（PO 判定：收）

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From Issue #53、#54（VISION §3.1～§3.4）:*

- [x] 左鍵點房間設為優先，有空的殖民者先去那裡；玩家仍不能直接指揮個人
- [x] 三個有冷卻與代價的站務指令：加班、休息、封閉房間
- [x] 房間出事會失去功能（例如機房壞了大家走得慢），畫面說得出影響是什麼
- [x] 三名殖民者各有專長，可開關「依專長工作」
- [x] 暫停與 1x／2x／4x；暫停時仍可下指令
- [x] 每隔幾天暫停一次，從 3 個隨機升級選 1 個；每種有等級上限，沒有科技樹與前置條件
- [x] S05 的自動修復模組在這個模式繼續可用，不被移除
- [x] 提示音可靜音
- [x] 遊戲第 1～3 天，每天玩家至少有一次有意義的選擇（指令、優先房間、升級或蓋模組）
- [x] 數值都在資料檔；規則有自動測試
- [x] `godot --path .` 開起來就玩得到，並由作者以外的人實際玩過前 3 天（anitaaa17，兩輪，[試玩留言](https://github.com/ntust-swe-project/group-agile/issues/61#issuecomment-8044607938)）

---

## Implementation Notes

- 原型在 `chore/52-playable-prototype`，只拿這張需要的部分，從最新 main 開 `feat/` branch；不要 merge 整個原型 branch，它也還沒有 S05 的程式；參考版本 `ed58135`（`src/core/station_ops.gd`、`assets/data/station_ops.json`）
- 模式的數值獨立成一份資料檔，之後經營模式調數值時不影響這裡
- 升級、建造點數（S05）和 #47「模組太便宜」有重疊，調平衡時一起看；#47 仍待 PO 判定

---

## Out of Scope

- 經營模式的資源、機器與隕石砲塔
- 開始選單、中文介面

---

## Files

- `src/core/station_ops.gd`、`src/ui/ops_panel.gd`
- `assets/data/station_ops.json`
- `tests/unit/core/station_ops_test.gd`、`tests/integration/main/ops_panel_test.gd`、`tests/integration/main/simple_mode_test.gd`
- `assets/art/portraits/`、`assets/audio/`、`tools/sfx/make_sfx.py`、`tools/balance/simulate.gd`
- 接上既有系統的修改：`src/core/`（colonist、mover、station、task_board、task_picker、crisis_director）、`src/ui/`（station_view、markers、面板、result_screen、pause_menu）

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/core/` 自動測試通過；另附遊玩截圖於 `production/qa/evidence/`

**Status**: [x] `tests/unit/core/station_ops_test.gd`、`tests/integration/main/`；`production/qa/evidence/story-011-simple-mode-evidence.md`

---

## Dependencies

- Depends on: `production/epics/orbit-shift/story-005-automation.md`, `production/epics/orbit-shift/story-009-prerendered-colonists.md`
- Unlocks: `production/epics/orbit-shift/story-013-language.md`, `production/epics/orbit-shift/story-014-colony-economy.md`, `production/epics/orbit-shift/story-017-formal-ui.md`

## Completion Notes
**Completed**: 2026-12-25
**Criteria**: 11/11
**Deviations**: 試玩兩輪都在第 21 天輸，玩起來卻覺得簡單、看不出快輸了；PO 在 #61 決定先合，平衡之後處理。試玩的版本不含 code review 的 3 個修正。
**Test Evidence**: `production/qa/evidence/story-011-simple-mode-evidence.md`；全套 368/368
**Reviewed by**: AI `/code-review`（3 個問題已修）；尚無組員 review，等 PR
