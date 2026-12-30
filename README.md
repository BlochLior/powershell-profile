# PowerShell Developer Profile

A Windows PowerShell profile with a two-line prompt, an optional compact layout, command timing, optional Git status, and developer shortcuts. It supports Windows PowerShell 5.1 and PowerShell 7 in the Windows console and Windows Terminal.

## Quick start

### 1. Clone the repository and choose a shell

Use Git to clone the repository.

```powershell
git clone https://github.com/BlochLior/powershell-profile.git
```

Start a trial session with `powershell.exe -NoProfile` for Windows PowerShell 5.1 or `pwsh.exe -NoProfile` for PowerShell 7. Use the edition you want to configure. PowerShell 7 can be installed alongside 5.1. [Install PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/install-powershell-on-windows)

Check the effective execution policy in that shell with `Get-ExecutionPolicy`. If a personal Windows machine reports `Restricted`, scripts and profiles cannot run. To allow local scripts and require a trusted signature on downloaded scripts by default, set the policy for your account and check it again. Follow your administrator's policy on managed machines.

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
Get-ExecutionPolicy
```

### 2. Try the profile

In the trial session, replace the example with the checkout's full path. Point `$PROFILE` at a disposable path before loading the repo so the trial skips your personal `private.ps1`.

```powershell
$repoProfile = 'C:\path to\powershell-profile\Microsoft.PowerShell_Profile.ps1'
$PROFILE = Join-Path ([System.IO.Path]::GetTempPath()) "powershell-profile-trial-$([guid]::NewGuid())\profile.ps1"
. $repoProfile
(Get-Command update-tools).Definition
```

The last command displays the path to `scripts\Update-Tools.ps1`. Close the trial session when you're done.

### 3. Load it on startup

Open a fresh shell in the edition and host you use regularly. `$PROFILE` is the current-user profile for that host. Use `$PROFILE.CurrentUserAllHosts` if you want all hosts in that edition to load the same line. Windows PowerShell 5.1 and PowerShell 7 use separate profile folders. [PowerShell profile paths](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_profiles)

```powershell
$profilePath = $PROFILE
if (-not (Test-Path -LiteralPath $profilePath)) {
    New-Item -ItemType File -Path $profilePath -Force | Out-Null
}
notepad $profilePath
```

Keep the existing contents and add this line once, using your checkout path.

```powershell
. 'C:\path to\powershell-profile\Microsoft.PowerShell_Profile.ps1'
```

Save the file and open a new shell. Check `(Get-Command update-tools).Definition` again. To remove the repo profile, delete just the line you added. If startup fails, open the same edition with `-NoProfile` and edit the profile from there.

## Features and optional tools

| Feature | What to install or configure |
| --- | --- |
| Git status in the prompt | Install Git. In the shell you use, run `Install-Module posh-git -Scope CurrentUser`. |
| Icons in PowerShell file listings | Install `Terminal-Icons` with `Install-Module Terminal-Icons -Scope CurrentUser`. Select a [Nerd Font](https://www.nerdfonts.com/) in your terminal for file icons. The prompt also uses Unicode box characters and an arrow. |
| eza listings | Install [eza](https://github.com/eza-community/eza) for `l`, `ll`, `la`, `lt`, and `llt`. These shortcuts use `--icons`, so select a [Nerd Font](https://www.nerdfonts.com/) in your terminal to render their icons. `ls` remains the built-in `Get-ChildItem` alias and returns PowerShell file and directory objects with or without eza. |
| Node version switching | Install [fnm](https://github.com/Schniz/fnm) and put it on `PATH`. A successful hook enables Node version selection on `cd`. `cdw` and `cdu` change directories directly and keep the current Node version. Run `fnm use --silent-if-unchanged` afterward if you want to select a version for that directory. The rest of the profile loads if fnm is unavailable or initialization fails. |
| Completion and history predictions | With PSReadLine in an interactive console, `Tab` opens menu completion. History predictions require PSReadLine **2.1.0 or later** and a terminal with virtual terminal support. The `F2` toggle between inline and list views requires **2.2.0 or later**. Windows PowerShell 5.1 ships with PSReadLine 2.0.0; follow the [PSReadLine installation instructions](https://learn.microsoft.com/powershell/module/psreadline/about/about_psreadline#long-description) to update it, then open a new shell. |
| Fuzzy selection and history | Install [fzf](https://github.com/junegunn/fzf) and [PSFzf](https://github.com/kelleyma49/PSFzf). The profile assigns `Ctrl+t` and `Ctrl+r` to PSFzf, replacing any earlier bindings on those chords. |
| Navigation and profile editing | `cdw` and `cdu` use `~\dev\work` and `~\dev\university`. `psprofile` and `bashrc` open your profile. Add `-Private` to open your private settings. |
| Java switching | `setjdk 17` or `setjdk 21` requires only the selected Temurin JDK in its default Scoop path. The command sets `JAVA_HOME` and puts the selected JDK's `bin` directory first on the current session's `PATH`. |
| Project commands | Run the opt-in `scripts/Manage-Project.ps1` with npm and a project that has `client/package.json`. |
| Tool updates | `update-tools` runs updates through the available Scoop, WinGet, and Chocolatey commands. |

### Profile editing and private settings

`private.ps1` lives in the same directory as `$PROFILE` for the shell you are using. The repo loads it before reading prompt settings and defining its own commands. It can add personal commands and set variables such as `$ProfilePromptLayout`. The repo replaces private commands with the same names as its own, including `cdw`, `cdu`, `bashrc`, `psprofile`, `setjdk`, and `prompt`. PowerShell 7 and Windows PowerShell 5.1 have separate files. This command prints the path for the current shell.

```powershell
Join-Path (Split-Path -Parent $PROFILE) 'private.ps1'
```

Once the repo profile has loaded, use `bashrc -Private` or `psprofile -Private` to open that file. Either command creates it if needed. Without `-Private`, they open the current host's profile, falling back to your existing all-hosts profile (`$PROFILE.CurrentUserAllHosts`) when the host-specific file is absent. They look for the Cursor CLI, then the VS Code CLI, then Notepad. Keep `private.ps1` alongside your personal profile, outside the repo checkout.

### Prompt layout

The default is `TwoLine`. Try the compact layout in your current session with `Set-PromptLayout OneLine`. Run `Set-PromptLayout TwoLine` to switch back.

To start new sessions in compact mode, put this assignment in `private.ps1`. You can also put it above the line that loads this repo in your personal profile.

```powershell
$ProfilePromptLayout = 'OneLine'
```

Remove the assignment or set it to `TwoLine` to restore the default on startup. The compact prompt shows an `HH:mm` clock, a one-character environment marker, a short path, Git status when available, and a green or red input arrow. Very long lines can wrap. With posh-git loaded, you can limit long branch names in either layout by setting `$GitPromptSettings.BranchNameLimit = 16` after the repo profile loads.

### Project commands

`Manage-Project` moved from the startup profile to `scripts/Manage-Project.ps1`. Run the script without arguments for help. Set `-ProjectRoot` to the directory containing `client`, and use `-OpenBrowser` with `runclient` to open `http://localhost:3000` in your default browser.

```powershell
& 'C:\path to\powershell-profile\scripts\Manage-Project.ps1' runclient -ProjectRoot 'C:\dev\my-project' -OpenBrowser
& 'C:\path to\powershell-profile\scripts\Manage-Project.ps1' testclient -ProjectRoot 'C:\dev\my-project'
```

These actions run `npm start` and `npm test` from `client`. With fnm initialized, it selects Node using your fnm settings before npm runs. This can switch your session's active Node version. The script restores your working directory and the `BROWSER` and `CI` environment variables when it finishes. The server actions are templates for project-specific commands.

To keep the `Manage-Project` command name, add an alias to your personal profile using your checkout path.

```powershell
Set-Alias -Name Manage-Project -Value 'C:\path to\powershell-profile\scripts\Manage-Project.ps1'
```

### Tool update options and results

- `update-tools -CleanupScoop` removes old Scoop versions after Scoop completes its update without a detected failure or skip.
- `update-tools -IncludePSModules` also updates modules installed through PowerShellGet. An empty inventory reports that there is nothing to update. An inventory error fails the step, and recoverable update errors let later modules run while still reporting failure.

The script reports the outcome of each step and continues to the remaining managers after a failure. `$LASTEXITCODE` is `1` if any requested step fails or is incomplete, including when Scoop reports a running app or missing manifest and when Chocolatey stops for a pending reboot. It is `0` when the steps complete or there are no applicable updates. Chocolatey can report a successful update that still requires a reboot.

## Linux CLI quick reference

Run the examples from the repository root. The built-in and ripgrep recipes were checked in Windows PowerShell 5.1 and PowerShell 7.7.0. For exact versions and optional-tool coverage, see the [P0 verification status](docs/plans/linux-cli-in-progress.md#p0-verification-status).

The built-in `ls`, `cat`, `sort`, and `tee` aliases take PowerShell parameters, so GNU flags such as `ls -la` and `sort -n` fail. `sort -u` runs but removes duplicates without regard to case. For example, use `Get-ChildItem -Force` for an all-files listing. The optional executables below use their own flags.

### List and find files

```powershell
Get-ChildItem -LiteralPath .
Get-ChildItem -LiteralPath . -Force
Get-ChildItem -LiteralPath . | Select-Object Name, Length, LastWriteTime

$scripts = Get-ChildItem -LiteralPath . -Recurse -File -Filter '*.ps1' |
    Where-Object { $_.Extension -eq '.ps1' }
$scripts
```

`ls` returns the same file and directory objects as `Get-ChildItem`. Dot-prefixed names and entries with only the Windows System attribute are visible by default. `-Force` also includes items with the Hidden attribute. Add it to the recursive command when hidden subtrees such as `.git` are in scope. Use `-Directory` in place of `-File` and omit the extension filters to find directories.

The exact extension check excludes names such as `.ps1xml` that the Windows PowerShell 5.1 provider filter can admit. `-eq` keeps `.PS1` files. Use `-ceq` to match the case-sensitive behavior of GNU `find -name '*.ps1'`.

- For a long listing with hidden entries, use `eza.exe -la` or `la` with the profile loaded. eza listings are terminal text. Use `Get-ChildItem` when the next step needs file properties.
- To find script paths with [fd](https://github.com/sharkdp/fd#readme), use `fd.exe -t f -e ps1 . .`. Its extension filter is case-insensitive. For a case-sensitive filename pattern, use `fd.exe -t f -s '\.ps1$' .`. By default, fd skips dot-prefixed and Windows-hidden entries and respects `.gitignore` in a Git checkout. Add `-H` to include hidden paths or `-I` to bypass ignore rules.

### Search text

```powershell
$file = '.\README.md'
Select-String -LiteralPath $file -Pattern 'PowerShell' -SimpleMatch -CaseSensitive -Encoding UTF8 |
    Select-Object Path, LineNumber, Line

$scripts | Select-String -Pattern 'function' -SimpleMatch -List -Encoding UTF8 |
    Select-Object -ExpandProperty Path
```

`Select-String` returns `MatchInfo` objects, including line numbers (`grep -n`). Matching is case-insensitive by default (`grep -i`). `-SimpleMatch` treats the pattern literally (`grep -F`), `-NotMatch` selects nonmatching lines (`grep -v`), and `-List` yields the first match in each file. The second example projects its path for a `grep -l`-style list. Use `-ErrorAction Stop` in a script that needs to distinguish a failed search from an empty result. [Select-String reference](https://learn.microsoft.com/powershell/module/microsoft.powershell.utility/select-string?view=powershell-5.1)

With [ripgrep](https://github.com/BurntSushi/ripgrep) installed, `rg.exe` offers `-n`, `-i`, `-F`, `-v`, and `-l` directly. `--` ends its options, which lets you pass patterns that begin with `-`.

```powershell
rg.exe -n -i -F -- 'PowerShell' $file
rg.exe -n -F -g '*.ps1' -- 'function' .
'needle', 'other' | rg.exe -F -- 'needle' -
```

The last `-` reads the ASCII example from stdin. Pass a filename directly for UTF-8 file searches. PowerShell's `$OutputEncoding` controls text sent to native stdin, and the Windows PowerShell 5.1 default can lose non-ASCII characters.

Recursive `rg` scans respect `.gitignore` in a Git checkout, skip hidden paths, and check for binary data. Use `--hidden` to include hidden paths and `--no-ignore` to bypass ignore rules. The `-g` glob is case-sensitive even with `-i`, and an inclusion glob can override hidden and ignore filters. An explicit filename bypasses those path filters. A binary diagnostic can follow matches already written to stdout. Read `$LASTEXITCODE` immediately after a search when scripting. These searches return `0` for a match, `1` for no match, or `2` for an error. [ripgrep guide](https://github.com/BurntSushi/ripgrep/blob/master/GUIDE.md) · [Exit status](https://manpages.debian.org/unstable/ripgrep/rg.1.en.html#EXIT_STATUS)

Keep file and match objects in PowerShell pipelines until you need text. Expand `FullName` for paths or `Line` for match text. Reserve `Format-*` for the final display stage. Use `-LiteralPath` for exact filenames, including names that contain brackets.

### Read or follow a text file

```powershell
Get-Content -LiteralPath $file -Encoding UTF8
Get-Content -LiteralPath $file -Encoding UTF8 -TotalCount 10
Get-Content -LiteralPath $file -Encoding UTF8 -Tail 10
```

These are the equivalents of `cat`, `head -n 10`, and `tail -n 10` for UTF-8 text. For LF or CRLF files, the commands emit one string per line without the line ending, including blank lines and a final line without a newline. `-Encoding UTF8` makes decoding explicit in both editions. Use `Select-Object -First 10` or `-Last 10` when the input is already in a pipeline. To follow an existing UTF-8 log, run `Get-Content -LiteralPath '.\app.log' -Encoding UTF8 -Tail 10 -Wait` with your log path. Press Ctrl+C to stop. [Get-Content reference](https://learn.microsoft.com/powershell/module/microsoft.powershell.management/get-content?view=powershell-5.1)

For exact GNU flag, byte-stream, or log rotation behavior, run the whole pipeline inside an installed WSL distribution using Linux paths. `find.exe`, `sort.exe`, and `where.exe` on Windows have their own syntax. [WSL interoperability](https://learn.microsoft.com/windows/wsl/filesystems#run-linux-tools-from-a-windows-command-line)

## Troubleshooting

- If scripts are blocked, run `Get-ExecutionPolicy -List` to see which scope controls the effective policy. If `RemoteSigned` blocks a trusted script from a downloaded ZIP, review the file before using `Unblock-File -LiteralPath` on it. [Execution policies](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies)
- If WinGet installed Miniconda, a WinGet upgrade can relocate the installation and break its shell hook. To exclude it from `winget upgrade --all`, use `winget pin add --id Anaconda.Miniconda3 --exact`. Update Conda in place with `conda update -n base conda`. [WinGet pins](https://learn.microsoft.com/windows/package-manager/winget/pinning)

### Why do file icons show as boxes in my IDE terminal?

Windows Terminal and an IDE's integrated terminal use their own font settings. If `l` shows boxes in the IDE, set `terminal.integrated.fontFamily` in VS Code or Cursor to the exact name of an installed Nerd Font, such as `Cascadia Code NF`. Open a fresh IDE terminal and run `l` again. For Windows Terminal, set the font under the affected profile's **Appearance → Font face**. [VS Code terminal fonts](https://code.visualstudio.com/docs/terminal/appearance) · [Windows Terminal Nerd Font setup](https://learn.microsoft.com/windows/terminal/tutorials/powerline-setup)
