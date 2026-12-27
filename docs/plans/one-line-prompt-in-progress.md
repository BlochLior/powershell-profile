# Optional one-line PowerShell prompt

Status: draft ready for plan-loop review. Baseline: `d6e7b32` on `main`.

Add an opt-in prompt layout that puts the prompt information and input arrow on the same line. Keep the current two-line layout as the default. This is the next planning candidate in the [profile improvement plan](profile-improvements-in-progress.md).

## What currently renders

The profile captures the previous command's success before running its own commands. It writes a header with the time, active Conda or virtual environment, path, and duration if the command took at least one second. It writes posh-git's status on the header line when posh-git is loaded. The returned prompt string starts a second line with the input arrow, whose color reflects success or failure. [Current prompt](../../Microsoft.PowerShell_Profile.ps1#L124-L168)

The two-line layout currently looks like this after a slow command inside a Git checkout. A blank row precedes the header (Profile:160). The header ends with a space, and posh-git's status starts with its own separator space, so two spaces precede `[` (posh-git 1.1.0 `GitPrompt.ps1`:217-220).

```text
╭─ [10:12:09] (venv) ~\dev\project ⏳ 1.2s  [main]
╰─ ❯
```

The proposed compact layout for an active `uni` environment looks like this:

```text
[10:12] (u) …\dev\project [main] ›
```

## Owner decisions

- Use a short 24-hour clock in `HH:mm` format. Omit execution duration from the compact layout.
- Shorten long paths. Keep enough of the end of the path to identify the current directory. The plan-loop will settle the truncation rule and width budget.
- Show the active Conda environment as one recognizable letter in parentheses. Uniqueness is unnecessary. A draft rule uses the first letter of the name, such as `(u)` for `uni` and `(b)` for `base`. Apply the same rule to a virtual environment when Conda is absent.
- Use a small arrow at the input position. Its color reflects the preceding command's success or failure. Retain the existing green and red colors.
- Support a personal preference for new sessions and a command that switches layouts in the current session. The current two-line layout remains the default.

## Proposed implementation scope

- Share collection of the information that both layouts use. Change the formatting in `Microsoft.PowerShell_Profile.ps1` and keep the two-line default visually identical.
- In compact mode, place the small arrow and the beginning of command input immediately after the visible prompt fields. Add no blank row, and start a new row only when earlier output left the cursor mid-row. Shorten the path with the fixed rule under Design.
- Keep the current posh-git output handling. The prompt should return one string in either layout, and Git status should render once with posh-git ANSI enabled or disabled. Check outside Git and without posh-git as well.
- Use the previous command status captured at the start of `prompt`. It covers native failures and PowerShell command failures. Keep Conda ahead of a virtual environment when both are present, and omit the environment marker when neither is active.
- Read a personal preference at startup. The session command overrides that preference for the current session. A new session reads the saved preference again. Document the interface and how to return to the default in `README.md`.

## Design

Claude proposed these rules in turn 1 for the points this plan left to the plan-loop: the path rule, the arrow glyph, the marker fallback, and the configuration interface.

### Compact line

- Write `[HH:mm]` in gray, the environment marker in yellow when one is active, and the shortened path in cyan. Separate them with single spaces and leave no trailing space. Then call `Write-VcsStatus | Write-Host -NoNewline` as the profile does now. Return `" ›"` in the existing green or red, followed by a reset and a space, as the only value.
- This gives one space before the Git status and one before the arrow in every case. By default, posh-git's status starts with its `PathStatusSeparator` space (`GitPrompt.ps1`:217-220, `PoshGitTypes.ps1`:237 and 290), and it writes nothing outside Git. With ANSI disabled, it writes to the host and returns an empty string (`GitPrompt.ps1`:151-171). The prompt cannot use the returned value to detect Git status.
- Before the fields, write a line break only when the cursor is not in column 0. Otherwise the prompt joins the output of a native command that lacks a final newline. The two-line layout avoids this with its leading blank row (Profile:160). If `$Host.UI.RawUI.CursorPosition` cannot be read, add no line break.
- Use `›` (U+203A) for the arrow. The profile must stay UTF-8 with BOM for `…` and `›` to decode in 5.1, as the profile improvement plan requires for scripts with non-ASCII text.

### Path shortening

- Start from the path that the two-line layout displays (Profile:141). That home replacement does not check for a path boundary. Its fix stays with Round 2 of the profile improvement plan, so the default layout is unchanged here.
- Use a fixed budget of 30 characters. Show a path that fits unchanged. Otherwise, show `…\` followed by as many trailing components as fit in the budget, counting the prefix. Always keep the whole final component, even when it alone exceeds the budget. Never cut a component.
- Split on `\` and ignore empty segments. Then drive roots, home, registry paths, and UNC locations need no special case, including a UNC location that `Get-Location` reports with a `Microsoft.PowerShell.Core\FileSystem::` prefix.
- Do not size the path to the terminal. The path comes before the Git status, and with ANSI disabled, posh-git gives the prompt no text to measure. The window can also change size after the prompt is drawn. When the line is wider than the terminal, let it wrap. Input continues after the arrow on the wrapped row.
- Do not shorten the Git status. posh-git's `$GitPromptSettings.BranchNameLimit` shortens a long branch name in both layouts (default `0`, suffix `...`; `PoshGitTypes.ps1`:294-295, `GitPrompt.ps1`:290-292). Mention it in the README.

| Displayed path | Compact path |
| --- | --- |
| `C:\` | `C:\` |
| `~` | `~` |
| `~\dev\work\example-web-app\src` (30) | unchanged |
| `~\dev\work\example-web-app\src\api` (34) | `…\work\example-web-app\src\api` |
| `HKCU:\Software\Microsoft\Windows\CurrentVersion` | `…\Windows\CurrentVersion` |
| `Microsoft.PowerShell.Core\FileSystem::\\server\share\team\project` | `…\server\share\team\project` |
| `~\dev\an-unusually-long-final-directory-name` | `…\an-unusually-long-final-directory-name` |

### Environment marker

- Keep the name sources and Conda's precedence (Profile:152-158). When `CONDA_DEFAULT_ENV` contains `\` or `/`, use its leaf. Conda stores the full prefix for an environment outside an `envs` folder (installed Miniconda `conda\activate.py`:748-751), so the first letter would otherwise be the drive letter. The two-line layout keeps the full value.
- Show the name's first letter or digit, in its original case, in parentheses. If the name has neither, use its first character. Examples: `uni` gives `(u)`, `base` gives `(b)`, `D:\conda-envs\py311` gives `(p)`, and a `VIRTUAL_ENV` ending in `.venv` gives `(v)`.

### Preference and session command

- Read `$ProfilePromptLayout` once at startup. Accept `TwoLine` and `OneLine`, without regard to case. An unset or empty value means `TwoLine`. Any other value writes one warning and uses `TwoLine`.
- Document setting it in `$PROFILE` above the dot-source line. `private.ps1` also works, because the profile loads it first (Profile:6-9). Both files are per edition, like the rest of the setup (README:39, 67).
- Add `Set-PromptLayout -Layout TwoLine|OneLine` with `ValidateSet`, which completes the two values and rejects others. It changes only the current session. It updates the layout value that `prompt` reads at every render and writes no file. A new session reads `$ProfilePromptLayout` again. `prompt` treats any value other than `OneLine` as `TwoLine`.
- A persistent user environment variable would cover both editions at once. Processes started before a change would keep the old value, and it is harder to find and undo. A settings file stays with Round 3 of the profile improvement plan.
- In the README, cover the setting, the session command, and how to return to the default: remove the line or set `TwoLine`, and run `Set-PromptLayout TwoLine` for the current session. Update README:3, which names only the two-line prompt.

## Acceptance checks

- In PowerShell 7 and Windows PowerShell 5.1, compare the default startup prompt with the current rendering and check that the one-line option only changes the expected fields and line breaks.
- Test with and without an active Conda or virtual environment, including a Conda environment activated by path and a `.venv` virtual environment. Check the one-letter marker, the `HH:mm` clock, and the absence of duration after a slow command. Check both arrow colors after successful and failing PowerShell and native commands.
- Verify both layouts with posh-git present and absent, inside and outside Git, and with its ANSI setting on and off. Check both the branch display and the location of the typing cursor.
- Check the path examples under Design, a UNC location, and a long Git branch in narrow and wide terminals. Verify the shortened path and the wrapping behavior when the prompt is wider than the terminal.
- In compact mode, run a native command whose output has no final newline, such as `cmd /c "<nul set /p =done"`. Check that the prompt starts on its own row, and that it adds no blank row after ordinary output. Check that the edited profile still starts with the UTF-8 BOM (`EF BB BF`).
- Verify the personal preference on startup, the session switch in both directions, and the saved preference on restart. Use disposable profile paths for file-based smoke tests so local hooks stay out of the test.

## Questions for Lior

None open for the first review. The truncation rule and the configuration interface are design work for the plan-loop.

## Plan review log

- Codex, initial draft. Read the current prompt and the merged backlog. Recorded the layout options and checks for the previously fixed Git prompt behavior.
- Codex, owner decisions. Recorded the shorter path, one-letter environment marker, `HH:mm` clock, small status arrow, and omission of duration. Lior chose both a saved preference and a session switch.

### Turn 1 · claude

Method: I read the plan, the profile, the README, the profile improvement plan, Lior's 5.1 profile files, and the installed sources for posh-git 1.1.0 and Miniconda (`Conda.psm1`, `conda\activate.py`). This repository has no `AGENTS.md`, and the user-level Codex `AGENTS.md` has no rules for plans. Shell tools were denied this turn, so nothing ran. I computed the path examples by hand. The claim that `Get-Location` reports UNC paths with a provider prefix is from memory, and the rule handles either form.

| Finding | Evidence | Outcome |
| --- | --- | --- |
| The current-rendering example showed one space before `[main]`. The header's trailing space plus posh-git's leading separator give two, and a blank row comes first. This example is the reference for "visually identical". | Profile:160-163. posh-git `GitPrompt.ps1`:217-220, `PoshGitTypes.ps1`:237 and 290. | Example and description corrected. |
| The plan delegated the path rule, glyph, marker fallback, and configuration interface but did not settle them, so it could not be implemented. | The former "Design points for the plan-loop" section | Added the Design section, with examples. |
| Sizing the path to the terminal cannot account for Git status when posh-git's ANSI mode is off, because posh-git writes straight to the host and returns nothing. | `GitPrompt.ps1`:151-171, 899-911 | Chose a fixed 30-character budget. A wide line wraps. |
| Compact spacing needs no Git check, because posh-git supplies the separator only when it writes status. A check on the return value would fail with ANSI disabled. | Same lines as above | Specified the field order and spacing. |
| Without the leading blank row, the compact prompt would join output that lacks a final newline. | Profile:160 has the only line break before the header. | Added a conditional new row to the scope, the design, and the acceptance checks. |
| The first-letter rule gives the drive letter for a Conda environment activated by path, and `.venv` starts with no letter. | Miniconda `activate.py`:748-751 returns the full prefix outside `envs`. Profile:156 takes the virtual environment's leaf. | Added the leaf rule and the letter-or-digit rule. Acceptance covers both cases. |
| The new `…` and `›` glyphs depend on the BOM in 5.1. | The encoding row of the profile improvement plan | Added a BOM check to the acceptance checks. |
| posh-git already offers a limit for long branch names. | `PoshGitTypes.ps1`:294-295, `GitPrompt.ps1`:290-292 | The profile does not shorten Git status. The README mentions the setting. |

Checked with no change needed: `$?` is captured first (Profile:125), Conda takes precedence over a virtual environment (Profile:153-158), the posh-git output is piped to `Write-Host` (Profile:163), the link range L124-L168 covers `prompt`, and baseline `d6e7b32` matches `main`. Conda's prompt wrapper (`Conda.psm1`:273-287) does not affect this prompt. The Conda hook in the 5.1 `profile.ps1` runs before this profile defines `prompt`, which then replaces the wrapper.

### Code review · Codex author response 1

Checked both findings against review snapshot `5c68253` and the settled design. Both findings are supported; the fixes preserve the rendering rules and configuration interface.

| Finding | Change | Verification this turn |
| --- | --- | --- |
| R1 · Cursor line breaks were hidden by the smoke assertion | Extracted `Get-PromptCursorColumn`, leaving error handling in `prompt`. Removed leading-newline stripping from the assertion. Added exact expectations for column 4 (one newline), column 0 (no newline), and an unreadable cursor (no newline). Reset the cursor stand-in after each profile reload. | Reviewed the diff and confirmed the profile still starts with `EF BB BF`. Runtime verification is pending the runner decision below. |
| R2 · Smoke fixtures leaked into the caller | The script now launches the current PowerShell executable with `-NoProfile -NonInteractive -File` and an internal `-FixtureProcess` switch before setting fixture environment variables or loading the profile. The launcher checks that the caller's environment, global prompt layout, and loaded modules are unchanged, then propagates the child's exit code. | Reviewed the launch order and assertions. Runtime verification is pending the runner decision below. |

Attempted the only permitted route: `loop-tests.cmd client tests/Prompt.Smoke.ps1`. It exited 1 with npm `ENOENT` for this checkout's nonexistent `client/package.json`; it did not run the smoke script. Inspection of `loop_tests.py` confirms that it supports only a Django server suite and an npm client suite. No PowerShell tests ran outside the wrapper, and no passing result is claimed for the revised script. The earlier 16-check results reported by Lior predate these changes.

#### Test-runner question · resolved

The first response requested permission to run this fixture-only script directly in both editions because the referee's server/client wrapper cannot run it. Lior subsequently authorized direct execution for this review and supplied the results recorded below. No test-runner permission question remains open.

### Code review · Codex author response 2

Rechecked the unchanged fixes against review snapshot `c2b6ef8`. Only this verification record changed this turn; the profile, smoke script, and README are unchanged.

Lior reported that the full smoke script passed **20 checks in PowerShell 7**, including the launcher and caller-state assertion. He also reported that **all 19 fixtures passed in memory in Windows PowerShell 5.1**, where direct file execution hit `AuthorizationManager`. These are owner-reported results, not executions repeated successfully by this review agent. The in-memory 5.1 result covers the fixtures, not the launcher's file execution.

With Lior's direct-test authorization, this turn attempted both commands:

- `pwsh.exe -NoLogo -NoProfile -NonInteractive -File .\tests\Prompt.Smoke.ps1` exited 1 because this runner could not access the PowerShell 7 executable. No smoke checks ran.
- `powershell.exe -NoLogo -NoProfile -NonInteractive -File .\tests\Prompt.Smoke.ps1` exited 1 with `SecurityError` / `UnauthorizedAccess`: running scripts is disabled. The smoke script and its launcher did not execute. No execution-policy change was made.

Both the profile and the smoke script, including the launcher, parsed without errors under Windows PowerShell **5.1.26100.10248**. This is a syntax check, not a successful launcher execution. The 5.1 launcher's runtime behavior remains unverified in this runner; the limit is recorded without reopening the resolved permission question.

| Finding | Resolution and evidence |
| --- | --- |
| R1 · Cursor line breaks were hidden by the smoke assertion | Fixed. The assertion keeps leading newlines and checks column 4, column 0, and an unreadable cursor exactly. Lior's passing PowerShell 7 suite and 5.1 in-memory fixtures cover these three cases. The profile and test script also passed this turn's 5.1 syntax check. |
| R2 · Smoke fixtures leaked into the caller | Fixed. The launcher starts a separate process before applying fixtures, checks the caller's environment, global layout, and modules afterward, and propagates the child's exit code. Lior's 20-check PowerShell 7 pass includes that launcher assertion. The 5.1 script parsed successfully, but file-execution restrictions prevented verifying its launcher here. |

Both findings return to Claude as fixed with the verification limits above. No additional owner decision is requested.
