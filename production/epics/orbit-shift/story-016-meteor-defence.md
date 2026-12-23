# Story 016: 經營模式：隕石來襲時操作砲塔

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: Ready
> **Issue**: #66
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: —

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Proposal #58（PO 判定：收）

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From Issue #58（VISION §3.4、§8）:*

- [ ] 隕石群有預告，來襲時切到船體外，玩家用滑鼠瞄準射擊，一次約 20 秒
- [ ] 漏掉的大隕石在砸中的房間造成破洞，小的刮傷船體
- [ ] 多餘電力越多，砲塔充能越快；零件可換衝擊波
- [ ] 可以開自動射擊，效果比自己打差，但仍有機會贏
- [ ] 玩家只操作砲塔，殖民者仍是間接控制
- [ ] 第 3 天有第一波，難度能讓新手學會操作
- [ ] 簡單模式不受影響
- [ ] 數值都在資料檔；規則有自動測試
- [ ] AI 提出、VISION 找不到出處的機制在 ai-log 標 `INV`，和《缺氧》相近的標 `DUP`
- [ ] `godot --path .` 開起來就玩得到，並由作者以外的人實際玩過前 3 天

---

## Implementation Notes

- 原型在 `chore/52-playable-prototype`，只拿這張需要的部分，從最新 main 開 `feat/` branch；不要 merge 整個原型 branch，它也還沒有 S05 的程式；參考 `src/core/meteor_defence.gd`、`src/ui/defence_*.gd`、`assets/data/defence.json`
- 原型模擬裡自動射擊只比一般準度低約 8 個百分點，自己打的好處要再明顯一點

---

## Out of Scope

- 其他小遊戲
- 砲塔升級樹

---

## Files

- `src/core/meteor_defence.gd`
- `src/ui/defence_view.gd`、`src/ui/defence_stage.gd`、`src/ui/defence_hud.gd`
- `assets/data/defence.json`
- `tests/unit/core/meteor_defence_test.gd`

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
