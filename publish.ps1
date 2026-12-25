# Publishes a new version, so phones offer it as an update. Example:
# powershell -ExecutionPolicy Bypass -File publish.ps1 1.2.0
param([Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$godot = "$env:USERPROFILE\Documents\Godot_v4.4.1-stable_mono_win64\Godot_v4.4.1-stable_mono_win64\Godot_v4.4.1-stable_mono_win64_console.exe"
$apk = "$PSScriptRoot\TerningenDrafts.apk"
$repo = [regex]::Match([IO.File]::ReadAllText("$PSScriptRoot\script\updater.gd"), 'REPO = "(.+?)"').Groups[1].Value
if (-not $repo) { throw 'Set REPO in script/updater.gd first.' }

function Edit-Setting($file, $pattern, $replacement) {
	$path = "$PSScriptRoot\$file"
	$text = [IO.File]::ReadAllText($path)
	if ($text -notmatch $pattern) { throw "Could not find the version in $file" }
	[IO.File]::WriteAllText($path, ($text -replace $pattern, $replacement))
}
Edit-Setting 'project.godot' 'config/version=".*?"' "config/version=`"$Version`""
$code = [int][regex]::Match([IO.File]::ReadAllText("$PSScriptRoot\export_presets.cfg"), 'version/code=(\d+)').Groups[1].Value
Edit-Setting 'export_presets.cfg' 'version/code=\d+' "version/code=$($code + 1)"

Write-Host 'Building the app...'
if (Test-Path $apk) { Remove-Item $apk }
& $godot --headless --path $PSScriptRoot --export-debug Android $apk | Out-Null
if (-not (Test-Path $apk)) { throw 'The export failed. Try exporting from Godot to see why.' }

git add -A
git commit -m "Version $Version"
if ($LASTEXITCODE -ne 0) { throw 'Could not commit.' }
git push -u origin main
if ($LASTEXITCODE -ne 0) { throw 'Could not upload the code to GitHub.' }

Write-Host "`nLast step: drag TerningenDrafts.apk onto the page that opens, wait for it to upload, then press Publish release."
Start-Process "https://github.com/$repo/releases/new?tag=v$Version&title=Version%20$Version"
Start-Process explorer.exe "/select,`"$apk`""
