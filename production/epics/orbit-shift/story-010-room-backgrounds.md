# Story 010: 六間房的側視背景

> **Epic**: Orbit Shift（軌道值班）MVP
> **Status**: In Progress
> **Issue**: #60
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: S
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: —

## Context

**GDD**: `design/game-brief.md`
**Requirement**: Proposal #52（PO 判定：收）；非 brief MVP 項目，由 PO 依提案新增

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.7.2 | **Risk**: HIGH
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From Issue #52（VISION §3.4、§5、§6）:*

- [ ] 六間房各有一張 2.5D 側視背景，遮住房名也認得出是哪一間：宿舍有床、艦橋有主螢幕、機房有反應爐、倉庫有貨架、實驗室有儀器、花園有植物
- [ ] 背景壓暗、低彩度；殖民者、疲勞條與 `BREACH`／`FAULT`／`AUTO` 標示仍是畫面上最清楚的東西，灰階截圖也分得出標示
- [ ] 房名保留；沒有背景圖的房間仍畫得出原本的底色，不報錯
- [ ] 遊戲內沒有 3D 節點或 3D 相機；3D 原始檔不進 repo
- [ ] 只換房間背景：不改遊戲規則與數值，不帶入 #53、#54、#56、#57、#58、#59 的內容
- [ ] AI 生成的圖記 ai-log，在 `CREDITS.md` 列出來源，相關 commit 加 `Assisted-by: <工具>:<模型>`
- [ ] `godot --path .` 開起來看得到六間房的背景

---

## Implementation Notes

- 原型在 `chore/52-playable-prototype`（commit `c4c37c9`）：`assets/art/rooms/` 與 `src/ui/station_view.gd` 的 `ROOM_ART`。該 commit 混有其他提案的功能，請從最新 main 開 `feat/` branch，只取背景圖需要的部分，不要 merge 整個原型 branch
- 房間顏色的規則見 `EPIC.md`「房間狀態標示」；原型的機房反應爐太彩、花園燈光太亮，要調低彩度與高光

---

## Out of Scope

- 優先房間、站務指令、升級、音效、經營、中文介面、隕石砲塔、擴建（各自的提案另行判定）
- 選單畫面與整體 UI 改版

---

## Files

- `assets/art/rooms/`
- `src/ui/station_view.gd`
- `CREDITS.md`

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Visual/Feel: 改版前後、有危機標示時、灰階三種截圖，保留於 `production/qa/evidence/`，並由負責人簽核；簽核前要實際開遊戲看過

**Status**: [ ] `production/qa/evidence/story-010-room-backgrounds-evidence.md`（待簽核）

---

## Dependencies

- Depends on: `production/epics/orbit-shift/story-008-side-view-station.md`, `production/epics/orbit-shift/story-009-prerendered-colonists.md`
- Unlocks: `production/epics/orbit-shift/story-017-formal-ui.md`
