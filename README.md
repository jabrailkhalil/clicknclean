# Click’n’Clean

[![Windows checks](https://github.com/jabrailkhalil/clicknclean/actions/workflows/windows.yml/badge.svg)](https://github.com/jabrailkhalil/clicknclean/actions/workflows/windows.yml)

**Review Windows caches, choose what to remove, and check the result.**

[Русский](README.ru.md) · [Project](https://github.com/jabrailkhalil/clicknclean) · [cliknwin](https://github.com/jabrailkhalil/clicknwin) · [Code and artwork](THIRD_PARTY.md)

Click’n’Clean brings the cleanup page from cliknwin into a single Windows executable. It uses the same WPF controls, cache rules, file checks and review dialogs. Run it on its own, without the main suite, a background service or a separate installer.

<p align="center">
  <img src="docs/cleanup.png" width="650" alt="Click’n’Clean showing two selected cache categories. Downloads and crash dumps are unchecked.">
</p>

*The screenshot uses a small test profile. The categories and sizes on your PC will depend on the files found.*

## Windows download

For [v0.1.0](https://github.com/jabrailkhalil/clicknclean/releases/tag/v0.1.0), download `ClickNClean-windows-x64.zip` and `ClickNClean-windows-x64.zip.sha256`. Compare the output of `Get-FileHash .\ClickNClean-windows-x64.zip -Algorithm SHA256` with the checksum in the second file. If they match, extract the archive and open `clicknclean.exe`.

The Windows preview workflow uses a temporary self-signed Authenticode certificate. Windows may show an unknown publisher warning. **Do not install the certificate or add it to a trust store.** A self-signed signature does not establish a trusted publisher.

## Build and run

Use 64-bit Windows 10 or 11, Windows PowerShell 5.1 and .NET Framework 4.8. The build calls the C# compiler supplied with .NET Framework. It works offline and needs no NuGet packages, Visual Studio or neighboring checkout.

From the repository root, run these commands in PowerShell.

```powershell
.\Source\build.ps1
.\bin\clicknclean.exe
```

You can copy `clicknclean.exe` to another supported Windows PC. The executable contains its interface, translations, icon and animation. Windows supplies the system tools it uses.

## First cleanup

1. **Open the app and wait for the scan.** It starts read-only. Close any app whose cache is in use, then press **F5** to rescan.
2. **Inspect the list.** The list icon on a row opens the file paths and sizes. Its filter only changes the view. For busy files, the Windows Restart Manager can identify some of the apps holding them.
3. **Choose categories.** **Recommended** adds common caches. **Main cache** toggles ordinary categories. Both leave manual selections unchanged. Use the curved arrow to clear every check mark, including saved choices.
4. **Review the checked rows before clicking Clean up.** Selected cache files are permanently deleted. Downloads, the Recycle Bin and extracted NVIDIA packages have separate review steps.
5. **Read the report.** Click’n’Clean scans again and lists what was removed, skipped or still in use. **Report** retains up to 40 entries in memory until you close the app. You can filter the text or copy it.

Press **Stop** or **Esc** during a cache job to request cancellation. An operation already in progress may finish. Files removed earlier in the job stay removed.

**Find additional caches** is optional. It checks for cache directories in local app profiles. Review each extra category and select it manually. Only files older than seven days are eligible. The app forgets those selections on the next scan.

## What gets counted

| Group | Examples | Limits |
| --- | --- | --- |
| App caches | Chromium and Firefox profiles, Teams, Discord, VS Code, Steam, selected Store apps | Known cache directories and file types. A running app can make a category unavailable. |
| Temporary files | User Temp, selected installer leftovers, Windows app TempState | Both creation and modification dates must pass the age check. The temporary file rules use seven days. |
| Graphics | DirectX, NVIDIA, AMD and Intel shader caches | Files older than a day. Games may rebuild shaders at the next launch. |
| Manual selection | npm, pip, NuGet, pnpm 11 metadata, crash dumps, archived error reports, Adobe media intermediates | May require a later download, regeneration or extra troubleshooting. Review before selecting. |
| Downloads | Completed files at the top level of the Windows Downloads folder | The review initially checks files older than 30 days. Change the selection before moving them to the Recycle Bin. Nested folders and partial downloads are skipped. |
| Recycle Bin | Your deleted items across all drives | Permanent. The app checks item identifiers and totals again before the Windows confirmation. If both personal categories are chosen, it empties the bin first. |
| System files | Windows Disk Cleanup handlers, Windows Update and Edge update downloads | Administrator access required. Disk Cleanup reports completion separately and does not provide per-category byte totals. |

The **Available** count includes eligible ordinary and manual caches. Personal files and Windows Disk Cleanup estimates are separate. Reported bytes reflect file sizes, so the change in free disk space can differ. The optional **RAM** action asks Windows to trim the working sets of selected applications. It frees no disk space and may briefly slow the next access.

### How the checks work

- [Cache rules](Source/Shared/CacheSweep.cs) and [additional locations](Source/Shared/ExtraCaches.cs) describe the exact targets. The cleaner does not accept arbitrary target folders or command-line cleanup requests.
- [Personal folder exclusions](Source/Shared/CacheExclusions.cs) protect redirected Downloads, Documents, Desktop and media folders when they overlap a cache location. The cleaner checks these boundaries again at cleanup time.
- [Snapshot checks](Source/Shared/CleanupFile.cs) compare the file identity, volume, timestamps, size and resolved path before deletion. Linked, offline, protected, replaced and locked files are skipped. A newly created file must wait for another scan.
- [Personal files](Source/Shared/PersonalCleanup.cs) use Windows shell operations. A failed transfer to the Recycle Bin is never retried as a permanent file deletion.
- [Recycle Bin review](Source/Shared/BinSnapshot.cs) compares an in-memory snapshot of the items across drives. If the contents change before the final check, rescan. Windows empties the entire bin at confirmation time, so avoid sending more files there while that prompt is open.
- [NVIDIA detection](Source/Shared/NvidiaCleanup.cs) looks for an eligible extracted Game Ready Driver package matching the active version. The package and metadata must be older than 14 days. After approval, [verification](Source/Shared/NvidiaVerification.cs) checks the NVIDIA publisher and compares the extracted files against the installer using Windows `tar.exe`. The app keeps the installer, metadata, NVIDIA App update and installed driver. Rollback through NVIDIA App may still require internet access.
- [Windows Disk Cleanup](Source/Shared/WindowsCleanup.cs) uses a temporary profile limited to selected built-in categories. Review the warnings, especially for old updates and crash information. When Windows requests elevation, Click’n’Clean opens a fresh scanner and waits for another user action.

## Preferences and privacy

Click’n’Clean follows the Windows display language by default. The globe offers English, Russian, Simplified Chinese, German, French and Spanish. The sun or moon changes the theme.

The app stores language, theme and eligible category preferences under `%LOCALAPPDATA%\ClicknClean`. Downloads, the Recycle Bin and extracted NVIDIA packages must be selected each time. File inventories and session reports stay in memory. Review paths and process names before sharing a report or screenshot.

## Verify the build

```powershell
.\Source\test.ps1
```

The [test suite](Source/Checks) uses newly created fixtures, including a simulated driver package. It exercises file replacement, hard links, locks, age limits, cancellation, refused personal-file operations, selection controls, the report and actual cleanup of disposable files. The WPF test briefly opens a sample window, checks six languages and both themes, and writes screenshots under `bin\test-images`. Use `-SkipUI` for the engine checks alone. Tests do not run a real driver installer, empty your Recycle Bin or invoke Windows Disk Cleanup.

## Maintain the shared source

The files under [Source/Shared](Source/Shared) are included for standalone builds. To refresh them, use a local checkout of [cliknwin](https://github.com/jabrailkhalil/clicknwin). Replace the example path with the location of its `Source` directory.

```powershell
.\Source\sync.ps1 -From 'C:\src\clicknwin\Source'
.\Source\sync.ps1 -From 'C:\src\clicknwin\Source' -Check
.\Source\test.ps1
```

The [sync script](Source/sync.ps1) reads a fixed set of files, extracts the shared helpers, adapts the page to the standalone window and keeps only relevant translations. It stops if expected source boundaries change. The `-Check` mode detects drift without writing. Review the diff before publishing. The standalone shell, build scripts and translation overrides live directly in [Source](Source).

Source and artwork credits are in [THIRD_PARTY.md](THIRD_PARTY.md). For an issue, include the Windows version, language, category name and what you expected. Omit private paths and file names.
