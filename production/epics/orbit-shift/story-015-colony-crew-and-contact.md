# Story 015: 經營模式：船員狀態、失聯與太陽風暴

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: Ready
> **Issue**: #65
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: —

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Proposal #56 的後半（PO 判定：收）

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From Issue #56（VISION §3.1、§7、§8）:*

- [ ] 船員會餓、有心情與特質，做久了會變熟練；畫面看得出心情高低的原因
- [ ] 指定的天數可以從候選人選新船員加入；沒有床位時不能加
- [ ] 與地球的通訊會下降，失聯超過設定時間就輸，事前有明確警告
- [ ] 太陽風暴會預告，並影響太陽能與天線
- [ ] 多的零件可以補船體
- [ ] 結算畫面說得出為什麼輸或贏
- [ ] 簡單模式不受影響
- [ ] 數值都在資料檔；規則有自動測試
- [ ] AI 提出、VISION 找不到出處的機制在 ai-log 標 `INV`，和《缺氧》相近的標 `DUP`
- [ ] `godot --path .` 開起來就玩得到，並由作者以外的人實際玩過前 3 天

---

## Implementation Notes

- 原型在 `chore/52-playable-prototype`，只拿這張需要的部分，從最新 main 開 `feat/` branch；不要 merge 整個原型 branch，它也還沒有 S05 的程式；參考 `src/core/crew.gd`、`src/ui/crew_panel.gd`、`src/core/colony_report.gd`

---

## Out of Scope

- 叛徒或敵對機制（VISION §6）
- 隕石砲塔（S16）

---

## Files

- `src/core/crew.gd`、`src/core/colony_report.gd`
- `src/ui/crew_panel.gd`、`src/ui/result_screen.gd`
- `assets/data/colony.json`
- `tests/unit/core/crew_test.gd`

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/core/` 自動測試通過；另附遊玩截圖於 `production/qa/evidence/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/orbit-shift/story-014-colony-economy.md`
- Unlocks: `production/epics/orbit-shift/story-017-formal-ui.md`
