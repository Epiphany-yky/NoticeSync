param(
    [string]$Subject,
    [switch]$Preview,
    [switch]$Import,
    [uint32]$Uid,
    [switch]$Sync,
    [ValidateRange(1, 50)][int]$Limit = 20,
    [switch]$Watch,
    [switch]$Save
)

$ErrorActionPreference = 'Stop'
$mailArguments = @('check', $Subject)
if ($Sync) {
    $mailArguments = @('sync', $Limit.ToString())
    if ($Watch) { $mailArguments += '--watch' }
    if ($Save) { $mailArguments += '--save' }
} elseif ($Preview -and -not $Import -and -not $PSBoundParameters.ContainsKey('Uid')) {
    $mailArguments = @('preview', 'latest', $Subject)
} elseif ($Preview -or $Import) {
    if ($Uid -eq 0) { throw 'Provide the message UID with -Uid.' }
    $mode = if ($Import) { 'import' } else { 'preview' }
    $mailArguments = @($mode, $Uid.ToString(), $Subject)
}

$entryScript = Join-Path $PSScriptRoot 'qq_mail.js'
$checkDependencies = @'
try {
  const load = require('node:module').createRequire(process.argv[1]);
  load('imapflow');
  load('mailparser');
} catch {
  process.exitCode = 1;
}
'@
& node -e $checkDependencies $entryScript
if ($LASTEXITCODE -ne 0) {
    throw 'Email dependencies could not be loaded. From server/email, run npm ci --cache (Join-Path $env:TEMP ''noticesync-npm-cache'').'
}

$email = Read-Host 'QQ Mail address'
$authorizationCode = Read-Host 'QQ Mail authorization code' -AsSecureString

@{
    user = $email.Trim()
    pass = [System.Net.NetworkCredential]::new('', $authorizationCode).Password
} | ConvertTo-Json -Compress |
    & node $entryScript @mailArguments
exit $LASTEXITCODE
