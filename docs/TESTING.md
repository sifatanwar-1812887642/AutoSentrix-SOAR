# Validation and Live-Test Evidence

## Scope and evidence

**Verified test date:** 2026-12-02. **Host:** Windows Victim 10.0.2.8, Wazuh Manager 10.0.2.6, n8n 10.0.2.7.

The test was performed with a disposable local account \`SOARTest07\`.

| Stage | Action | Observed result |
|---|---|---|
| Account creation | \`net user SOARTest07 * /add\` | Command completed successfully |
| Detection | Windows Security Event \`4720\` | Wazuh rule \`100301\` produced an account-creation alert |
| Notification | Wazuh forwarded alert JSON to \`/webhook/wazuh-response\` | Gmail approval mail received |
| Identity data | Gmail account name and SID | \`SOARTest07\`, \`S-1-5-21-1024240460-4083470342-2122394320-1022\` |
| Human decision | Selected **Approve Delete** | Approval path advanced |
| Response | SSH PowerShell delete action | \`code: 0\`, \`SUCCESS: Deleted account SOARTest07\` |
| Independent check | \`Get-LocalUser -Name SOARTest07\` | **User was not found** |
| Audit | Windows account deletion event | Wazuh showed **4726** |

## Reproducing safely

Do not send mock HTTP alerts into a workflow with an active destructive SSH command. First disable deletion or substitute \`whoami\`. Keep the VM isolated and only use disposable test accounts.

In Windows **Administrator PowerShell**, to inspect the known test account:

\`\`\`powershell
Get-LocalUser -Name SOARTest07 | Select-Object Name,Enabled,SID
\`\`\`

The real detection message uses \`targetSid\` inside \`data.win.eventdata\`. The following command is **read-only** and can inspect already logged Wazuh alerts on the Manager:

\`\`\`bash
sudo jq -c '
select(
  (.rule.id | tostring) == "100301" and
  (.data.win.system.eventID | tostring) == "4720"
) |
{
  username: .data.win.eventdata.targetUserName,
  targetSid: .data.win.eventdata.targetSid,
  eventRecordID: .data.win.system.eventRecordID
}' /var/ossec/logs/alerts/alerts.json | tail -3
\`\`\`

For the observed \`SOARTest06\` event, the manager showed \`eventRecordID: 107679\` and target SID ending \`1021\`. The later \`SOARTest07\` test had target SID ending \`1022\`.

## Troubleshooting observed during setup

- **Webhook 404:** n8n production URL was not registered until the workflow was published/activated.
- **Webhook 403:** the original request was submitted on the \`10.0.2.7\` machine, but IP allowlist permitted \`10.0.2.6\`. Running from the Wazuh Manager solved this.
- **SSH Windows shell error:** solved by setting Windows OpenSSH default shell to Windows PowerShell and restarting \`sshd\`.
- **\`Get-LocalUser\` returned code 1:** mock \`SOARTest01\` did not exist; successful SSH connectivity alone does not mean the account exists.
- **Missing SID:** use \`targetSid\` rather than \`targetUserSid\`.
- **Approval button label:** renamed from **Approve Disable** to **Approve Delete** to match the destructive action.

## What this demonstrates — and does not

The observed live sequence supports the claim that the lab successfully detected and removed *one authorized disposable test account*. It does **not** establish zero false positives, production robustness, secure webhook provenance, replay resistance, or safe handling of every account type.
