# Cross-platform backup script for Windows PowerShell (3x-ui)

param(
  [string]$PRIVATE_KEY_PATH,
  [string]$USER,
  [string]$INSTANCE_IP,
  [string]$BACKUP_PATH
)

$ErrorActionPreference = "Stop"

if (-not $PRIVATE_KEY_PATH) { $PRIVATE_KEY_PATH = $env:PRIVATE_KEY_PATH }
if (-not $USER) { $USER = $env:USER }
if (-not $INSTANCE_IP) { $INSTANCE_IP = $env:INSTANCE_IP }
if (-not $BACKUP_PATH) { $BACKUP_PATH = $env:BACKUP_PATH }

if (-not $PRIVATE_KEY_PATH -or -not $USER -or -not $INSTANCE_IP -or -not $BACKUP_PATH) {
  Write-Error "Error: Required parameters not set"
  exit 1
}

$sshPath = (Get-Command ssh -ErrorAction SilentlyContinue).Source
if (-not $sshPath) {
  $sshPath = "C:\Windows\System32\OpenSSH\ssh.exe"
  if (-not (Test-Path $sshPath)) {
    Write-Error "ssh.exe not found"
    exit 1
  }
}

$scpPath = (Get-Command scp -ErrorAction SilentlyContinue).Source
if (-not $scpPath) {
  $scpPath = "C:\Windows\System32\OpenSSH\scp.exe"
}

$sshCommon = @("-i", $PRIVATE_KEY_PATH, "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=NUL")
$sshTarget = "$USER@${INSTANCE_IP}"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$yearDir = Join-Path $BACKUP_PATH (Get-Date -Format "yyyy")
$dated = Join-Path $yearDir "xui.backup.$timestamp"
$incoming = Join-Path $BACKUP_PATH "incoming.$timestamp"
$currentPath = Join-Path $BACKUP_PATH "current"
$remoteScript = "/tmp/xui-snapshot.$timestamp.$PID.sh"

New-Item -ItemType Directory -Force -Path $yearDir | Out-Null
Write-Host "Starting 3x-ui backup at $timestamp into $BACKUP_PATH"

& $scpPath @sshCommon (Join-Path $scriptDir "snapshot.sh") "${sshTarget}:$remoteScript"
if ($LASTEXITCODE -ne 0) { Write-Host "Error: cannot reach the instance; previous backup left as is"; exit 1 }

$result = & $sshPath @sshCommon $sshTarget "bash $remoteScript" | Select-Object -Last 1
if ($LASTEXITCODE -ne 0 -or -not $result) { Write-Host "Error: snapshot failed on the instance; previous backup left as is"; exit 1 }
if ($result -eq "NO_XUI") {
  Write-Host "No 3x-ui data on the instance; nothing to back up"
  exit 0
}
$remoteDir, $expected = $result -split " "

& $scpPath @sshCommon -r "${sshTarget}:$remoteDir" $incoming
& $sshPath @sshCommon $sshTarget "rm -rf '$remoteDir' $remoteScript"

$db = Join-Path $incoming "db/x-ui.db"
$actual = ""
if (Test-Path $db) {
  # Not Get-FileHash: Windows PowerShell started from pwsh cannot find it.
  $bytes = [IO.File]::ReadAllBytes((Resolve-Path $db).ProviderPath)
  $actual = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes)).Replace("-", "")
}
if ($actual -ne $expected) {
  if (Test-Path $incoming) { Remove-Item -Recurse -Force $incoming }
  Write-Host "Error: downloaded backup does not match the server; previous backup left as is"
  exit 1
}

Copy-Item -Path $incoming -Destination $dated -Recurse
if (Test-Path $currentPath) { Remove-Item -Recurse -Force $currentPath }
Move-Item -Path $incoming -Destination $currentPath
Write-Host "Backup verified: $dated"
