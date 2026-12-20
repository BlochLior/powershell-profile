# PowerShell profile improvement plan

Status: draft for review. Repository baseline: `5e70b30` on `main`.

Make the profile easy to try on a fresh Windows machine, reliable for daily use, and quick to start. Keep the prompt, shortcuts, and developer utilities that give this repository its purpose. Measure startup and prompt performance before deciding where to optimize.

## Proposed scope

- Target Windows. Windows PowerShell 5.1 is the edition Lior uses today: the Windows Terminal default profile runs it, and its `$PROFILE` dot-sources this checkout. Whether 5.1 stays supported next to PowerShell 7 is question 1 for Lior. Until it is answered, no change may break 5.1, and behavior changes are tested there as well as in `pwsh`. Establish the minimum PowerShell 7 version through testing. Defer macOS and Linux until someone needs them.
- Keep the repo checkout and dot-source entry point. Make the basic profile usable without extra packages. Let users add icons, Git status, Node activation, and personal shortcuts as needed.
- Preserve familiar commands where they work. Document deliberate changes to command names, update behavior, and settings. Keep personal settings and the existing `private.ps1` hook out of version control.

## Initial audit

The runtime checks used `pwsh` 7.7.0 in child shells with `-NoProfile` and a disposable profile path. The checks simulated package managers, browser launch, npm, and JDK paths where relevant. Both scripts parsed under `pwsh` and Windows PowerShell 5.1. A 5.1 startup attempt hit an authorization error in this environment, so 5.1 startup remains unverified. The likely cause is the script execution policy, which blocks scripts by default on Windows clients in 5.1. Check with `Get-ExecutionPolicy -List`, then retry in a child process started with `-ExecutionPolicy Bypass`. Interactive rendering and performance measurements are still open.

| Priority | Status | Finding and evidence | Proposed outcome |
| --- | --- | --- | --- |
| P0 | Reproduced | A simulated Scoop update exited `23`. The updater still ran cleanup, ran later steps, printed that updates finished, and returned `$? = $true`. [Update-Tools.ps1:5](../../scripts/Update-Tools.ps1#L5-L40) | Report each manager's outcome and expose failure to callers. Make cleanup explicit and skip it when the related update fails. An exit code alone is not enough for Scoop: `scoop update *` prints a message and still exits `0` when it skips an app that is running or has no manifest (Scoop's `libexec/scoop-update.ps1`, lines 298-310 and 483). |
| P0 | Reproduced | With an `eza` stand-in, `ll` used eza, but `ls` still resolved to the built-in `Get-ChildItem` alias on this Windows shell. [Profile:95](../../Microsoft.PowerShell_Profile.ps1#L95-L105) | Question 2 for Lior. The code and [README.md:13](../../README.md#L13) both intend `ls` to run eza, so keeping the built-in alias changes the intended behavior. Recommended: keep `ls` as the PowerShell default, delete the unreachable `ls` function, and correct the README. The alternative is to remove the `ls` alias when eza is present. |
| P0 | Reproduced | PSReadLine prediction emitted an error with redirected output even though PSReadLine was installed. [Profile:18](../../Microsoft.PowerShell_Profile.ps1#L18-L34) | Gate interactive setup on supported host capabilities and skip unavailable options cleanly. Check that `Set-PSReadLineOption` has each parameter before using it. The current guard accepts any installed version, but the PSReadLine 2.0.0 that ships with 5.1 has no prediction options, so lines 21-23 should also fail in a fresh 5.1 console. |
| P0 | Confirmed by inspection, display unverified | With posh-git loaded, `prompt` calls `Write-VcsStatus` as a bare statement and then returns the arrow line. In a terminal with ANSI support, posh-git 1.1.0 returns the status as a string and does not write it to the host (its `GitPrompt.ps1`, lines 114-148 and 899-911). `prompt` therefore outputs two strings. The console host is expected to show only the last one, which would hide the Git status. [Profile:144](../../Microsoft.PowerShell_Profile.ps1#L144-L151) | Check in a real terminal inside a Git repository. If the status is missing, write it explicitly, for example `Write-Host (Write-VcsStatus) -NoNewline`. Do this before judging prompt performance. |
| P0 | Confirmed by inspection | The README tells users to create a missing profile with `New-Item -Type File -Force $PROFILE`. With `-Force`, the same command empties a profile that already exists. [README.md:22](../../README.md#L22) | Wrap the command in `if (-not (Test-Path $PROFILE)) { ... }`. Keep `-Force` inside it, because a fresh machine may not have the parent folder. |
| P0 | Reproduced | After a simulated missing client directory, `Manage-Project` still called Chrome and/or npm. It also left `BROWSER` and `CI` changed. Calling it without arguments raised a mandatory-parameter error in a noninteractive shell. [Profile:154](../../Microsoft.PowerShell_Profile.ps1#L154-L207) | Validate the target before invoking tools. Make help work without arguments. If the template stays executable, restore the caller's location and environment on both success and failure. |
| P1 | Reproduced | With only the requested Java 21 path present, `setjdk 21` left `JAVA_HOME` unchanged because the function requires both Java versions. [Profile:63](../../Microsoft.PowerShell_Profile.ps1#L63-L93) | Validate only the requested JDK, including its `bin` directory. Preserve the rest of `PATH` and keep repeated switching idempotent. |
| P1 | Confirmed by inspection | The README calls optional tools required, treats a Nerd Font as mandatory, and omits several shipped commands and feature prerequisites. Server-side entries in `Manage-Project` are templates with commented-out commands. [README.md:5](../../README.md#L5-L40) · [Profile:154](../../Microsoft.PowerShell_Profile.ps1#L154-L207) | Offer a short quick start and a command/dependency reference. Explain what users get immediately and what needs configuration. |
| P1 | Reproduced | Windows PowerShell 5.1 decoded the updater's BOM-less UTF-8 checkmark as several characters. Both scripts still parsed. [Update-Tools.ps1:40](../../scripts/Update-Tools.ps1#L40) | The profile already has a UTF-8 BOM, added in `caa49d9`. While 5.1 may be in use, save every `.ps1` with non-ASCII text as UTF-8 with BOM, and check the BOM in the smoke tests because editors can drop it. Provide plain prompt output for terminals without glyph support. |
| P1 | Confirmed by inspection | Without optional tools, every shell start prints four warnings: fnm, posh-git, Terminal-Icons, and eza. [Profile:15](../../Microsoft.PowerShell_Profile.ps1#L15) · [Profile:42](../../Microsoft.PowerShell_Profile.ps1#L42) · [Profile:104](../../Microsoft.PowerShell_Profile.ps1#L104) | Start quietly when an optional tool is missing. Point to the README table instead, and later to the Round 3 diagnostic command. |
| P1 | Confirmed by inspection | `private.ps1` loads before everything else, so the profile overwrites any private `cdw`, `cdu`, `prompt`, or `Manage-Project`. It is found through `$PROFILE`, so it also loads in a `-NoProfile` trial or benchmark that dot-sources the profile. [Profile:6](../../Microsoft.PowerShell_Profile.ps1#L6-L9) | Document that private files can add names but cannot override the profile's own. Decide on a change of order together with the Round 3 settings. Tests and benchmarks must point `$PROFILE` at a disposable path first. |
| P1 | Investigate | Startup runs `fnm`, scans for and imports modules, and probes `Set-PsFzfOption`. Prompt rendering checks history, gets the location and time, and queries posh-git when loaded. [Profile:11](../../Microsoft.PowerShell_Profile.ps1#L11-L52) · [Profile:107](../../Microsoft.PowerShell_Profile.ps1#L107-L151) | Measure each cost. Check that the fnm hook initializes reliably and that reloading the profile has no duplicate effects, including repeated `PATH` entries. Check whether the `--use-on-cd` hook runs only for `cd`. If so, `cdw`, `cdu`, and `Manage-Project`, which call `Set-Location` directly, do not switch the Node version. |

The updater alias resolved to its script from outside the repository. Preserve that `$PSScriptRoot` behavior during any reorganization.

## Round 1 · Quick start and baseline

**First PR.** Keep it to items 1-3 plus three small fixes that affect a first launch: the PSReadLine guard, the missing-tool warnings, and the posh-git status if the terminal check confirms it. The baseline in item 4 does not need to hold this PR up. It can be measured at any time from a separate checkout of `5e70b30`.

1. Record the supported PowerShell editions and hosts from Lior's answer to question 1. Start with the interactive Windows console or Windows Terminal and test VS Code separately before promising it. Explain which host's `$PROFILE` to edit and when `$PROFILE.CurrentUserAllHosts` makes sense.
2. Rewrite the README around the first successful launch. Begin with what a fresh Windows machine lacks: Git, and PowerShell 7 if the trial uses `pwsh`. "Open PowerShell" on such a machine opens 5.1, which has its own `$PROFILE`. Explain the execution policy, including that 5.1 blocks scripts by default and that files from a downloaded ZIP may need `Unblock-File`. Then include clone, a manual trial from `pwsh -NoProfile`, a correctly quoted dot-source line, safe creation of a missing profile, verification, and how to remove the line. Verify with `Get-Command update-tools`, which shows the script path without running it. Do not use `update-tools` itself, because it starts real updates, or `Manage-Project`, because Round 2 may move it. Show where to keep existing profile content and how to recover with `-NoProfile` if startup breaks.
3. Add a feature/requirement table for `fnm`, `posh-git`, `Terminal-Icons`, `PSFzf`/`fzf`, eza, prompt glyphs, navigation, JDK switching, editor shortcuts, project templates, and updates. Explain `Tab`, `F2`, and how the optional fzf bindings interact with the user's other keybindings. Retain the Conda/Winget troubleshooting note and check it when revising the updater docs.
4. Capture the performance baseline described in Round 4 from commit `5e70b30`, before any Round 4 change. Commit the measuring script and the results, with the shell version, host, feature set, and Git fixture, so later rounds can repeat the run.

**Acceptance.** On Windows with PowerShell 7, a new user can follow the README through a trial without optional dependencies and without errors or warnings, then enable one feature with its documented prerequisites. Lior's existing 5.1 setup still starts without new errors. If 5.1 stays supported, repeat the README trial there. Verify the recipe with a disposable profile, a checkout path containing spaces, and a current directory outside the checkout.

## Round 2 · Reliability

- Make optional integrations fail independently. Test a missing tool, a present tool that fails, and a redirected or noninteractive host. For `fnm`, check the exit result and output before evaluating the hook. For PSReadLine, test prediction and shortcuts in a real supported terminal as well as a redirected session.
- Settle the `ls` behavior and JDK fix from the audit. Cover absent eza, a single installed JDK, and switching twice. Verify that prompt home abbreviation respects a path boundary and that plain rendering works with success/failure, long-command timing, Git, Conda, and virtualenv state.
- Fix or move `Manage-Project`, following Lior's answer to question 3. A documented example may be enough. `runserver`, `testserver`, and `migrate` do nothing today except change directory, so restoring the caller's location would leave them with no effect until real commands are configured. If it remains a live command, use a configured root, resolve each project directory before running anything, make browser launch optional, and restore process state on early failures and success.
- Keep `update-tools` callable under its current name. Compare a manager selector, a preview of intended actions, and explicit Scoop cleanup. Capture native exit codes at each command and test manager-specific results, including a no-updates result, a real failure, a Scoop run that skips an app but exits `0`, a Chocolatey run without administrator rights or with a pending reboot, and no managers installed. Preserve `-IncludePSModules` as opt-in and define how module errors affect the final result.
- Add small Windows smoke checks for the regressions fixed in this round. Use prepared paths and stand-ins for tools so tests never update real packages. Evaluate a parse and PSScriptAnalyzer check in CI once the support matrix is clear.

**Acceptance.** A dependency-free profile starts without visible errors in a supported clean shell. Each reproduced P0 issue has a regression check or an explicit manual verification. Updating one manager reports the correct status and runs only the selected actions.

## Round 3 · First-run experience and configuration

- Start with one optional settings file and a checked-in example if the README trial shows that source edits are the main friction. Candidate settings are editor, directory shortcuts, JDK roots, prompt icons, and optional integrations. Prefer a data-only `.psd1` if simple values suffice. Keep existing local/private loading behavior until there is a documented migration.
- Add an on-demand diagnostic command that reports PowerShell edition, host, dependency availability, feature state, and short remediation hints. Keep routine startup quiet and keep personal paths out of any shareable diagnostic output by default.
- Revisit automation after trying the manual guide. If setup is still easy to get wrong, prototype an installer that previews the change, creates a backup, and manages one marked dot-source block. Test installing twice and uninstalling against a profile with existing content and user edits. Keep package installs a separate decision.

**Acceptance.** A newcomer can enable a feature without editing tracked source files. Existing users can upgrade with their private hooks and shortcuts intact. Any installer can be run twice without duplicate entries and can remove its own block without losing profile edits.

## Round 4 · Measured performance

1. Measure process-to-ready time for `pwsh -NoProfile`, the profile with core behavior only, and the full setup. Measure 5.1 the same way while it is the daily shell. The profile has no switch for core behavior, so hide the optional tools by setting `PATH` and `PSModulePath` inside the child session before dot-sourcing. PowerShell adds the user module folder back at startup, so setting `PSModulePath` in the parent is not enough. Point `$PROFILE` at a disposable path so `private.ps1` does not affect the timing. Record first launch separately from a series of 20–30 repeated launches, with median and p95 for the repeated series. Time profile loading within a fresh `-NoProfile` process as a second measure to separate process launch from profile work. Include a real terminal check for first-prompt experience.
2. Time repeated prompt renders directly outside Git, in a small repository, and in a repository representative of daily use. Keep the working directory and feature set constant between versions. Use the same fixtures before and after each change.
3. Profile fnm initialization, module discovery/imports, PSFzf discovery, and posh-git prompt work first. Try one change at a time. Consider deferring optional formatting modules or reducing repeated detection only if those paths dominate. Verify that a deferred integration is ready at first use and that Git information stays fresh after changing directory or branch.
4. Keep changes that improve measured latency beyond normal run-to-run variation and pass the reliability checks. Record absolute timings and any tradeoff in first-use latency. Set a specific budget after seeing the baseline.

## Feature backlog

| Idea | Value | When to promote it |
| --- | --- | --- |
| Plain or fast prompt preset | Supports basic terminals and helps isolate prompt latency. | Promote if ASCII fallback or a reduced Git prompt solves an observed problem. |
| Package-manager selection and preview | Makes routine updates easier to inspect and safer to run. | Fold into the updater changes if the preview can describe each manager's behavior accurately. |
| Named directory shortcuts and editor setting | Replaces hard-coded machine paths and the Cursor dependency with user settings. | Promote with the first settings file. Verify an unset path or unavailable editor gives an actionable message. |
| Project command examples | Provides a starting point for Django/npm workflows with less setup. | Prefer a documented example first. Add a project registry only after multiple real projects need it. |
| License, concise contribution notes, and CI status | Clarifies reuse terms and how to validate a change. | Ask the owner to choose a license if they intend to share the project. Add contributor notes when the checks are usable. |

## Review focus

Recheck the findings against [the README](../../README.md), [the profile](../../Microsoft.PowerShell_Profile.ps1), and [the updater](../../scripts/Update-Tools.ps1). Challenge the proposed support scope, priorities, and sequencing. Use read-only checks or disposable shells with stubs where your review environment permits. Keep the audit's evidence labels and mark claims that still need verification. Review can change this plan only. Use the runner's review log for material findings and its owner questions section for decisions about support or scope.

Check whether support scope, the README quick start, and a reproducible performance baseline belong in one first PR. Recommend the smallest useful scope with a clear verification path. Identify regressions that affect the quick start and need to move earlier. Keep optional features in the backlog until their benefit is clear.

## PowerShell references

- [PowerShell profile paths and host scope](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_profiles)
- [Command precedence](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_command_precedence)
- [Character encoding and Windows PowerShell](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding)
- [Execution policies](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies)

## Questions for Lior

Question 1 blocks the first PR. Questions 2 and 3 are needed before Round 2.

1. **Should Windows PowerShell 5.1 stay supported?** It is your current daily shell, and commit `caa49d9` changed the profile's encoding to make it work for you.
   - **Support both 5.1 and 7 (recommended).** Your setup keeps working. Every change is tested twice, and the code cannot use syntax that exists only in 7.
   - **Support 7 only.** There is less to test, but you would need to install PowerShell 7, move your profile and modules to it, and change your terminal default before these changes land.
2. **What should `ls` do when eza is installed?** The profile defines an eza version, but the built-in alias wins, so it never runs.
   - **Keep the built-in `ls` (recommended).** Nothing changes in daily use, and `ls` keeps returning objects that scripts and pipelines can use. `l`, `ll`, `la`, `lt`, and `llt` stay on eza.
   - **Make `ls` run eza.** This matches the README, but `ls` then returns text, so `ls | Where-Object Length -gt 1MB` and similar commands stop working.
3. **Should `Manage-Project` stay a live command?** It points to a placeholder folder, and its three server commands only change directory.
   - **Move it to a documented example (recommended).** The profile gets smaller and cannot run `npm` in the wrong folder.
   - **Keep it live.** It then needs a configured project root, path checks, and restored environment variables.

## Plan review log

### Turn 1 · claude

Method: I read the plan, the three tracked files, the Git history, and the installed posh-git, PSReadLine, PSFzf, and Scoop sources. This turn could not run PowerShell or search the web, so nothing was executed. The rows marked "Reproduced" match the code, but I did not repeat those runs. This repository has no `AGENTS.md`, in the working tree or in history, so there were no repository plan rules to apply.

| Finding | Evidence | Outcome |
| --- | --- | --- |
| The plan treated 5.1 as a possible later target, but it is the owner's daily shell. | Windows Terminal's default profile is `powershell.exe`. The `$PROFILE` under `Documents\WindowsPowerShell` dot-sources this checkout, and the modules are installed there. `caa49d9` added the BOM. | Scope, Round 1, and Round 4 changed. Question 1 added. |
| The Git status may never show in the prompt. | Profile:146-151. posh-git 1.1.0 `GitPrompt.ps1`:114-148 and 899-911. That the host shows only the last string is from memory. | Audit row added, with a terminal check before any fix. |
| The README's profile creation command can empty an existing profile. | README.md:22 | Audit row added. Round 1 already asked for safe creation. |
| The PSReadLine guard checks only that a version exists. | Profile:19. The 2.0.0 `PSReadLine.format.ps1xml` lists the module's options, and none are prediction options. | Audit row extended. |
| Four startup warnings contradict the "usable without extra packages" goal, and no round owned them. | Profile:15, 42, 104 | Audit row added. Moved into the first PR. |
| `private.ps1` cannot override profile commands, and it leaks into trials and benchmarks. | Profile:6-9 runs before 56-57, 108, and 158. | Audit row added. Round 4 method changed. |
| The plan made `ls` permanently the built-in command without saying that this reverses the code's intent. | Profile:97, README.md:13 | Question 2 added. |
| Exit codes alone do not detect a partial Scoop update. | Scoop `libexec/scoop-update.ps1`:298-310, 483 | Audit row and Round 2 tests extended. |
| Restoring the location would leave three `Manage-Project` commands with no effect. | Profile:169-173, 180-183, 189-192 | Round 2 note and question 3 added. |
| The quick start missed Git, PowerShell 7, and the execution policy. | README.md:20-27. The policy defaults are from memory, so check them against the linked reference. | Round 1 item 2 extended. |
| The baseline does not need to be in the first PR, and "core only" had no way to be measured. | `5e70b30` can be checked out later. The profile has no feature switch. That PowerShell re-adds the user module folder is from memory. | First PR defined. Round 4 method added. |
| The fnm hook may not run for `cdw`, `cdu`, or `Manage-Project`. | Profile:13, 56-57, 175. The hook's behavior is from memory, because fnm was not available to inspect. | Added to the "Investigate" row. |

Checked against the code with no change needed: the `setjdk` finding (Profile:74), the `Manage-Project` finding (Profile:160, 175-187), the updater's unconditional cleanup and final message (Update-Tools.ps1:14-15, 40), and the `$PSScriptRoot` alias (Profile:61).
