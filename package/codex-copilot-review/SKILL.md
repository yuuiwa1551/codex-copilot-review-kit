---
name: codex-copilot-review
description: Run a reusable cross-repo code review workflow where Codex prepares a handoff, Copilot CLI reviews the diff with Claude Opus 4.6 in Simplified Chinese, and Codex can optionally continue fixing accepted issues afterward. Use for requests to review the current change with Opus, run a Chinese review, auto-review after push, continue fixing code based on the latest review, or push-review-follow-up in one flow.
---

# Codex Copilot Review

Use this skill from any git repository. Do not expect the repository to contain custom scripts or `package.json` commands.

## Global locations

The reusable workflow lives here:

- Skill root: `<CODEX_HOME>\skills\codex-copilot-review`
- Script directory: `<CODEX_HOME>\skills\codex-copilot-review\scripts`
- Location reference: `<CODEX_HOME>\skills\codex-copilot-review\references\locations.md`
- Global command entry: `codex-review` or `codex-copilot-review`

The Copilot reviewer assets are installed here and are also bundled with this skill:

- Copilot agent: `<USERPROFILE>\.copilot\agents\opus-review.agent.md`
- Copilot skill: `<USERPROFILE>\.copilot\skills\diff-review\SKILL.md`

The runtime output for the active repository always goes under:

- `<repo>\.codex-workflows\copilot-review\`

The workflow also auto-adds `/.codex-workflows/` to `<repo>\.git\info\exclude`, so these runtime files stop appearing in `git status`.

That output folder contains:

- `copilot-review-handoff.md`
- `reports\copilot-review-*.md`
- `codex-review-followup.md`
- `followups\codex-review-response-*.md`

## Routing

Map natural-language requests to these scripts:

1. Review the latest change in Chinese.

Use:

`pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\update-copilot-review-handoff.ps1 -BaseRef HEAD~1`

Then:

`pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\start-copilot-review.ps1 -Inline -CopilotCommand copilot`

2. Push and auto-review the current branch.

Use:

`pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\push-with-copilot-review.ps1 -CopilotCommand copilot`

3. Continue fixing code based on the latest review.

Use:

`pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\start-codex-review-followup.ps1 -Inline -CodexCommand codex`

4. Push, review, and let Codex continue automatically.

Use:

`pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File <CODEX_HOME>\skills\codex-copilot-review\scripts\push-with-copilot-review.ps1 -CopilotCommand copilot -AutoCodexFollowup -CodexCommand codex`

5. Call the whole workflow through a single command entry.

Use:

`codex-review "push review and follow up"`

or:

`codex-review -Mode push-review-followup`

## Defaults

When the user does not specify extra parameters:

1. For "current change" style review requests, use `-BaseRef HEAD~1`.
2. For push-and-review requests, let the handoff script auto-detect the default base branch.
3. Infer `Summary` from the active task in one sentence.
4. Infer `ReviewFocus` from the highest-risk regression area.
5. If validation is unknown, use `No extra validation ran in this round.`

## Execution rules

1. Always run inside the target git repository.
2. Always let Copilot review only the generated handoff diff range.
3. Keep the final Copilot review report in Simplified Chinese.
4. Keep the final Codex follow-up summary in Simplified Chinese.
5. Report the generated handoff, review, or follow-up file path back to the user.
6. If the Copilot assets are missing from `~/.copilot`, the bundled scripts will restore them automatically from this skill.
