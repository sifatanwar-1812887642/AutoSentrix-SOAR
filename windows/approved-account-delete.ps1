# AutoSentrix n8n SSH node command template.
# Contains n8n expressions: paste the full text into SSH -> Command.
# LAB ONLY: ACTUALLY DELETES WINDOWS LOCAL ACCOUNTS.
# Do not run as a standalone .ps1 file without adapting the expressions.
# Do not enable until webhook authenticity, approval and host scope are secured.

$ErrorActionPreference = 'Stop'

# 1. Dynamic data from Wazuh Alert
$username = '{{ String($("Webhook").first().json.body.data.win.eventdata.targetUserName ?? "").replace(/'/g, "''") }}'
$alertSid = '{{ String($("Webhook").first().json.body.data.win.eventdata.targetSid ?? "").replace(/'/g, "''") }}'
$ruleId = '{{ $("Webhook").first().json.body.rule.id }}'
$eventId = '{{ $("Webhook").first().json.body.data.win.system.eventID }}'

# 2. Gmail approval
$approved = '{{ $("Send message and wait for response").first().json.data.approved }}'
if ($approved -ne 'true') {
    throw 'BLOCKED: Gmail approval required'
}

# 3. Validate event ID
if ($ruleId -ne '100301' -or $eventId -ne '4720') {
    throw 'BLOCKED: Invalid Wazuh security event'
}

# 4. Validate dynamic username
if ($username -notmatch '^[a-zA-Z0-9_.-]{1,20}$') {
    throw 'BLOCKED: Invalid username'
}

# 5. Protect known important local accounts
$protected = @(
    'Administrator', 'Guest', 'DefaultAccount',
    'WDAGUtilityAccount', 'WsiAccount', 'trans', 'n8n-ssh'
)
if ($username -in $protected) {
    throw 'BLOCKED: Protected Windows account'
}

# 6. Validate alert SID
if ($alertSid -notmatch '^S-1-5-21-(\d+-){3}\d+$') {
    throw 'BLOCKED: Missing or invalid SID'
}

# 7. Verify the current account identity on Windows
$user = Get-LocalUser -Name $username -ErrorAction Stop
if ($user.SID.Value -ne $alertSid) {
    throw 'BLOCKED: Account SID mismatch'
}

# 8. Protect members of built-in Administrators
$admins = @(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop)
if ($admins | Where-Object { $_.SID.Value -eq $user.SID.Value }) {
    throw 'BLOCKED: Administrator account'
}

# 9. Destructive action, use ONLY for authorized disposable accounts
Remove-LocalUser -SID $user.SID -ErrorAction Stop

Write-Output "SUCCESS: Deleted account $username"
Write-Output "SID: $alertSid"
