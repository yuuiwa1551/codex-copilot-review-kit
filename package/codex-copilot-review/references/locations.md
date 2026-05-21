# Codex Copilot Review Locations

- Skill root: `<CODEX_HOME>\skills\codex-copilot-review`
- Script root: `<CODEX_HOME>\skills\codex-copilot-review\scripts`
- Single-command entry on PATH: `codex-review`, `codex-copilot-review`
- Bundled Copilot assets: `<CODEX_HOME>\skills\codex-copilot-review\assets\copilot`
- Installed Copilot agent: `<USERPROFILE>\.copilot\agents\opus-review.agent.md`
- Installed Copilot skill: `<USERPROFILE>\.copilot\skills\diff-review\SKILL.md`

Per-repository runtime outputs:

- Handoff: `<repo>\.codex-workflows\copilot-review\copilot-review-handoff.md`
- Review reports: `<repo>\.codex-workflows\copilot-review\reports\copilot-review-*.md`
- Codex follow-up task: `<repo>\.codex-workflows\copilot-review\codex-review-followup.md`
- Codex follow-up responses: `<repo>\.codex-workflows\copilot-review\followups\codex-review-response-*.md`

Recommended direct commands:

- Review latest change:
  `pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\update-copilot-review-handoff.ps1 -BaseRef HEAD~1`
  `pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\start-copilot-review.ps1 -Inline -CopilotCommand copilot`

- Push and auto-review:
  `pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\push-with-copilot-review.ps1 -CopilotCommand copilot`

- Follow up with Codex:
  `pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\start-codex-review-followup.ps1 -Inline -CodexCommand codex`

- Single-command routing:
  `codex-review "review current change"`
  `codex-review "review with 4.7opus then follow up with 5.5"`
  `codex-review "push review"`
  `codex-review "push review followup"`
  `codex-review "use 5.5 for cr"`
  `codex-review "codex use mini to fix"`
  `codex-review -Mode review-followup`
  `codex-review -Mode followup`

Model defaults:

- Copilot review defaults to `gpt-5.4`.
- Codex follow-up omits `-m` unless a Codex/follow-up model is explicitly requested.
