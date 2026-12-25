# Story 014: 經營模式：資源與蓋機器

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: In Progress
> **Issue**: #64
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-25

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Proposal #56 的前半（PO 判定：收）

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From Issue #56（VISION §3.2、§3.3、§8）:*

- [x] 從選單進入經營模式；簡單模式的行為與數值不變
- [x] 經營模式用自己的危機曲線檔，不改共用的 `assets/data/crisis_curve.tres`（原型的 `ef046c4` 直接改了它，照抄會讓簡單模式變難）
- [x] 電力、食物、零件、廢棄物四種資源互相牽動：吃食物產生廢棄物，廢棄物可回收成零件或燒掉換電
- [x] 每間房 2 個機器位，零件可蓋機器；蓋之前看得到費用、耗電與副作用
- [x] 機器要電也要人力；一張優先清單決定先做哪種工作
- [x] 機器越多，故障越多；房間出事時裡面的機器停擺
- [x] 自動化用服務手臂，不使用 S05 的自動修復模組
- [x] 隨時看得到四種資源的存量與增減
- [x] 第 1～3 天有事可做：至少蓋得起一台機器，並有一個明確的目標提示
- [x] 數值都在資料檔；規則有自動測試
- [ ] AI 提出、VISION 找不到出處的機制在 ai-log 標 `INV`，和《缺氧》相近的標 `DUP`
- [ ] `godot --path .` 開起來就玩得到，並由作者以外的人實際玩過前 3 天

---

## Implementation Notes

- 原型在 `chore/52-playable-prototype`，只拿這張需要的部分，從最新 main 開 `feat/` branch；不要 merge 整個原型 branch，它也還沒有 S05 的程式；參考 `src/core/colony.gd`、`power_grid.gd`、`machine.gd`、`assets/data/colony.json`
- 已試過：原型拿掉 `Colony` 節點後，簡單模式的指令與優先順序仍能跑。用「有沒有 `Colony`」區分模式可行
- 範圍大，超過半天做得完的量時先開小 PR 定資料格式，或請 PO 再拆

---

## Out of Scope

- 心情、特質、新人、失聯與太陽風暴（S15）
- 隕石砲塔（S16）
- 擴建房間與點名派人（#59，待判定）

---

## Files

- `src/core/colony.gd`、`src/core/power_grid.gd`、`src/core/machine.gd`
- `src/ui/build_panel.gd`、`src/ui/resource_bar.gd`、`src/ui/machine_layer.gd`
- `assets/data/colony.json`
- `tests/unit/core/`

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/core/` 自動測試通過；另附遊玩截圖於 `production/qa/evidence/`

**Status**: `production/qa/evidence/story-014-colony-economy-evidence.md`；缺作者以外的人試玩

---

## Dependencies

- Depends on: `production/epics/orbit-shift/story-011-simple-mode.md`, `production/epics/orbit-shift/story-012-start-menu.md`
- Unlocks: `production/epics/orbit-shift/story-015-colony-crew-and-contact.md`, `production/epics/orbit-shift/story-016-meteor-defence.md`, `production/epics/orbit-shift/story-017-formal-ui.md`
