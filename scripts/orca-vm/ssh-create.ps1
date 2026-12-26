#requires -Version 5
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Write-Log {
  param([string]$Message)
  [Console]::Error.WriteLine($Message)
}

function Get-Setting {
  param(
    [string]$EnvName,
    [string]$StateName,
    $State,
    [string]$Fallback = ''
  )

  $value = [Environment]::GetEnvironmentVariable($EnvName)
  if (-not [string]::IsNullOrWhiteSpace($value)) {
    return $value.Trim()
  }
  if ($null -ne $State) {
    $property = $State.PSObject.Properties[$StateName]
    if ($null -ne $property -and $null -ne $property.Value) {
      $stateValue = [string]$property.Value
      if (-not [string]::IsNullOrWhiteSpace($stateValue)) {
        return $stateValue.Trim()
      }
    }
  }
  return $Fallback
}

function ConvertTo-BashQuoted {
  param([string]$Value)
  return "'" + ($Value -replace "'", "'\''") + "'"
}

function Quote-ProcessArgument {
  param([string]$Value)
  if ($Value -notmatch '[\s"]') {
    return $Value
  }
  $escaped = $Value -replace '(\\*)"', '$1$1\"'
  $escaped = $escaped -replace '(\\+)$', '$1$1'
  return '"' + $escaped + '"'
}

function Invoke-SshCommand {
  param(
    [string[]]$SshArgs,
    [string]$RemoteCommand,
    [int]$TimeoutMs = 180000
  )

  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = 'ssh'
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.CreateNoWindow = $true
  $psi.Arguments = (@($SshArgs) + @($RemoteCommand) | ForEach-Object { Quote-ProcessArgument $_ }) -join ' '

  $process = New-Object System.Diagnostics.Process
  $process.StartInfo = $psi
  try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()

    if (-not $process.WaitForExit($TimeoutMs)) {
      try { $process.Kill() } catch {}
      throw "SSH command timed out after $([Math]::Round($TimeoutMs / 1000))s"
    }

    $stdout = $stdoutTask.Result
    $stderr = $stderrTask.Result
    if ($stdout) { [Console]::Error.Write($stdout) }
    if ($stderr) { [Console]::Error.Write($stderr) }
    if ($process.ExitCode -ne 0) {
      throw "SSH command failed with exit code $($process.ExitCode)."
    }
  } finally {
    $process.Dispose()
  }
}

$scriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
$statePath = Join-Path $scriptDirectory 'ssh-state.json'

$state = $null
if (Test-Path -LiteralPath $statePath -PathType Leaf) {
  try {
    $stateText = [System.IO.File]::ReadAllText($statePath, [System.Text.Encoding]::UTF8)
    $state = $stateText | ConvertFrom-Json
  } catch {
    throw "Could not parse $statePath`: $($_.Exception.Message)"
  }
}

$defaultState = [pscustomobject]@{
  label = 'glassmusic-ssh'
  host = '8.163.69.242'
  port = 22
  username = 'root'
  identityFile = '~/.ssh/glassmusic_stats_ed25519'
  projectRoot = '/root/workspace/glass-music'
  repoUrl = 'https://github.com/liudubin/glass-music.git'
  repoRef = 'main'
}

$label = Get-Setting 'ORCA_SSH_LABEL' 'label' $state $defaultState.label
$hostName = Get-Setting 'ORCA_SSH_HOST' 'host' $state $defaultState.host
$portText = Get-Setting 'ORCA_SSH_PORT' 'port' $state ([string]$defaultState.port)
$username = Get-Setting 'ORCA_SSH_USERNAME' 'username' $state $defaultState.username
$identityFile = Get-Setting 'ORCA_SSH_IDENTITY_FILE' 'identityFile' $state $defaultState.identityFile
$projectRoot = Get-Setting 'ORCA_SSH_PROJECT_ROOT' 'projectRoot' $state $defaultState.projectRoot
$repoUrl = Get-Setting 'ORCA_REPO_URL' 'repoUrl' $state $defaultState.repoUrl
$repoRef = Get-Setting 'ORCA_REPO_REF' 'repoRef' $state $defaultState.repoRef
$jumpHost = Get-Setting 'ORCA_SSH_JUMP_HOST' 'jumpHost' $state ''
$proxyCommand = Get-Setting 'ORCA_SSH_PROXY_COMMAND' 'proxyCommand' $state ''

$port = 0
if (-not [int]::TryParse($portText, [ref]$port) -or $port -lt 1 -or $port -gt 65535) {
  throw "Invalid SSH port: $portText"
}
if ([string]::IsNullOrWhiteSpace($hostName)) { throw 'SSH host is required.' }
if ([string]::IsNullOrWhiteSpace($username)) { throw 'SSH username is required.' }
if ([string]::IsNullOrWhiteSpace($label)) { throw 'SSH target label is required.' }
if ([string]::IsNullOrWhiteSpace($repoUrl)) { throw 'Repository URL is required.' }
if ([string]::IsNullOrWhiteSpace($repoRef)) { throw 'Repository ref is required.' }
if (-not $projectRoot.StartsWith('/') -or $projectRoot -eq '/' -or $projectRoot -match '[\r\n\0]') {
  throw "projectRoot must be an absolute non-root path on the SSH host: $projectRoot"
}
if ($projectRoot.EndsWith('/')) { $projectRoot = $projectRoot.TrimEnd('/') }
if ($jumpHost -and $proxyCommand) {
  throw 'Set only one of jumpHost and proxyCommand.'
}

$identityFile = [Environment]::ExpandEnvironmentVariables($identityFile)
if ($identityFile -eq '~') {
  $identityFile = $HOME
} elseif ($identityFile.StartsWith('~/') -or $identityFile.StartsWith('~\')) {
  $identityFile = Join-Path $HOME $identityFile.Substring(2)
}
if (-not (Test-Path -LiteralPath $identityFile -PathType Leaf)) {
  throw "SSH identity file not found: $identityFile"
}
$identityFileForJson = $identityFile -replace '\\', '/'

$sshArgs = @(
  '-p', [string]$port,
  '-o', 'BatchMode=yes',
  '-o', 'StrictHostKeyChecking=yes',
  '-o', 'ConnectTimeout=20',
  '-l', $username,
  '-i', $identityFile,
  '-o', 'IdentitiesOnly=yes'
)
if ($jumpHost) { $sshArgs += @('-J', $jumpHost) }
if ($proxyCommand) { $sshArgs += @('-o', "ProxyCommand=$proxyCommand") }
$sshArgs += $hostName

$remoteScript = @"
set -euo pipefail
export GIT_TERMINAL_PROMPT=0
project_root=$(ConvertTo-BashQuoted $projectRoot)
repo_url=$(ConvertTo-BashQuoted $repoUrl)
repo_ref=$(ConvertTo-BashQuoted $repoRef)
if [ ! -d "`$project_root/.git" ]; then
  mkdir -p "`$(dirname "`$project_root")"
  git clone --no-checkout "`$repo_url" "`$project_root"
fi
cd "`$project_root"
if git remote get-url origin >/dev/null 2>&1; then
  git remote set-url origin "`$repo_url"
else
  git remote add origin "`$repo_url"
fi
git fetch --prune origin "`$repo_ref"
git checkout -B "`$repo_ref" FETCH_HEAD
git --no-pager log -1 --oneline
"@

$base64Script = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($remoteScript))
$remoteCommand = "printf %s $base64Script | base64 -d | bash -s"

Write-Log "Syncing $repoUrl@$repoRef on $username@$hostName`:$projectRoot"
Invoke-SshCommand -SshArgs $sshArgs -RemoteCommand $remoteCommand

$target = [ordered]@{
  label = $label
  host = $hostName
  port = $port
  username = $username
  identityFile = $identityFileForJson
}
if ($jumpHost) { $target.jumpHost = $jumpHost }
if ($proxyCommand) { $target.proxyCommand = $proxyCommand }

$result = [ordered]@{
  schemaVersion = 1
  connection = [ordered]@{
    type = 'ssh'
    projectRoot = $projectRoot
    target = $target
  }
}

[Console]::Out.WriteLine(($result | ConvertTo-Json -Compress -Depth 6))
