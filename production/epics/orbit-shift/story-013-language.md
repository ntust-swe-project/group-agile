# Story 013: 介面支援中文與英文切換

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: Complete
> **Issue**: #63
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-25

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Proposal #57（PO 判定：收）

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From Issue #57:*

- [x] 預設繁體中文，選單與遊戲中都能切換英文；切換後不用重開局，並記住選擇
- [x] 中文字型內建，不靠玩家電腦的字型；來源與授權寫進 `CREDITS.md`
- [x] 人名維持英文（Ava、Ben、Cleo）
- [x] 有測試檢查每一句顯示文字都有對應翻譯
- [x] 只改顯示文字，不改規則與數值
- [x] 兩種語言都沒有文字被切掉或超出面板

---

## Implementation Notes

- 原型在 `chore/52-playable-prototype`，只拿這張需要的部分，從最新 main 開 `feat/` branch；不要 merge 整個原型 branch，它也還沒有 S05 的程式；參考 `src/ui/language.gd`、`tests/unit/core/translation_test.gd`、`tools/font/subset.py`
- 新增中文字後要重跑字型子集

---

## Out of Scope

- 第三種語言
- 重新設計版面（S17）

---

## Files

- `src/ui/language.gd`（autoload `Language`）、`src/ui/language_button.gd`、`project.godot`
- `assets/i18n/zh_TW.po`、`assets/fonts/`、`tools/font/subset.py`、`CREDITS.md`
- `src/ui/start_menu.tscn`、`src/ui/pause_menu.tscn`（切換按鈕）
- `src/ui/` 其他畫面與 `src/core/station_ops.gd`（文字過 `tr()`）
- `tests/unit/core/translation_test.gd`、`tests/integration/main/language_test.gd`

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: 兩種語言的畫面截圖，保留於 `production/qa/evidence/`，並由負責人簽核

**Status**: [x] `production/qa/evidence/story-013-language-evidence.md`

---

## Dependencies

- Depends on: `production/epics/orbit-shift/story-011-simple-mode.md`, `production/epics/orbit-shift/story-012-start-menu.md`
- Unlocks: `production/epics/orbit-shift/story-017-formal-ui.md`

## Completion Notes
**Completed**: 2026-12-25
**Criteria**: 6/6
**Deviations**: 開場說明面板高度 590 改成 630，英文才不會超出面板；另改了 `src/CLAUDE.md`、`EPIC.md`（寫下顯示文字的規則）與兩個既有測試檔。anitaaa17 在 Windows 試玩後，修了暫停選單漏翻的一句（CRLF），用詞改成「殖民者」。
**Test Evidence**: `production/qa/evidence/story-013-language-evidence.md`；全套 391/391（LF 與 CRLF 取出各跑一次）
**Reviewed by**: self, no independent review；等 PR review
