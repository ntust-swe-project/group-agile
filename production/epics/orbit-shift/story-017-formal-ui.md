# Story 017: 正式 UI：統一兩種模式的版面

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: Ready
> **Issue**: #67
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: —

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Sprint 目標「UI 正式設計版」；PO 同意放寬 brief 的 wireframe 限制

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From PO 在 2026-12-23 Planning 的決定:*

- [ ] 先有一份版面設計稿給 PO 看過再動工
- [ ] 兩種模式共用同一套面板、按鈕、字型與顏色；選單、遊戲中、升級與結算畫面都套用
- [ ] 上方狀態列與船員面板在兩種模式用同一種版型，經營模式只是多顯示資源
- [ ] 內文字級在 1920×1080 至少 24 px（story 007 的標準）；做不到的地方由 PO 同意並寫下原因
- [ ] 危機標示仍照 `EPIC.md`「房間狀態標示」，灰階看得出
- [ ] 按鈕有一般、滑過、按下、停用四種狀態
- [ ] 中英文都沒有文字被切掉
- [ ] 只改畫面，不改規則與數值

---

## Implementation Notes

- 樣式集中在一個 Theme 或 UI 工具檔，參考原型的 `src/ui/ui_kit.gd`
- 兩版的比較截圖重點：簡單版狀態列太空、經營版字太小

---

## Out of Scope

- 新的玩法
- 音樂

---

## Files

- `src/ui/`
- `design/` 下的設計稿

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: 兩種模式每個畫面的改版前後截圖與灰階畫面截圖，保留於 `production/qa/evidence/`，並由負責人簽核

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/orbit-shift/story-010-room-backgrounds.md`, `production/epics/orbit-shift/story-011-simple-mode.md`, `production/epics/orbit-shift/story-012-start-menu.md`, `production/epics/orbit-shift/story-013-language.md`, `production/epics/orbit-shift/story-014-colony-economy.md`, `production/epics/orbit-shift/story-015-colony-crew-and-contact.md`, `production/epics/orbit-shift/story-016-meteor-defence.md`
- Unlocks: None
