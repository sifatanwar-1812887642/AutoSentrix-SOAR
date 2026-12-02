# Live Test Results — Verified Account Deletion

**Test date:** 2 December 2026  
**Platform:** Windows 11 host `10.0.2.8`, Wazuh Manager `10.0.2.6`, n8n `10.0.2.7`

## Final status: SUCCESS

The disposable Windows account **`SOARTest07` was deleted** in the controlled AutoSentrix lab. This is supported by the SSH node output, an independent Windows PowerShell check, and the Wazuh account-deletion event.

### Evidence 1 — Account creation

Executed in an Administrator PowerShell session on the Windows victim:

```powershell
net user SOARTest07 * /add
```

Observed: `The command completed successfully.`

### Evidence 2 — Wazuh detection

Wazuh rule **100301** matched Windows Security Event **4720** (user account created). It reported:

```text
Agent: Windows-Victim
Agent IP: 10.0.2.8
Target Username: SOARTest07
Target SID: S-1-5-21-1024240460-4083470342-2122394320-1022
Rule ID: 100301
Event ID: 4720
```

### Evidence 3 — Gmail human approval

The n8n Gmail approval email included the target username, SID, agent details and the controls **Approve Delete** / **Reject**. In the observed test the operator selected **Approve Delete**.

### Evidence 4 — SSH command success

This output was observed on the n8n SSH node (not a hypothetical result):

```json
{
  "code": 0,
  "signal": null,
  "stdout": "SUCCESS: Deleted account SOARTest07\nSID: S-1-5-21-1024240460-4083470342-2122394320-1022",
  "stderr": ""
}
```

### Evidence 5 — Independent Windows confirmation

After the SSH action, Windows PowerShell was used to query the account:

```powershell
Get-LocalUser -Name SOARTest07
```

Observed:

```text
Get-LocalUser : User SOARTest07 was not found.
```

**Interpretation:** The account was no longer present on Windows; the evidence does not rely on an n8n success marker alone.

### Evidence 6 — Wazuh deletion audit trail

Wazuh received **Windows Event ID 4726** (user account deleted), associated with rule **60111**. The deletion event named `SOARTest07`.

### Original Wazuh account-deletion screenshot (Event 4726)

![Wazuh Document Details showing SOARTest07 target SID and Event 4726](images/wazuh-event-4726-deletion-proof.png)

*Figure: High-contrast PNG derived from the original Wazuh Document Details screenshot supplied by the project author. The screenshot shows `SOARTest07`, Event ID `4726`, and the Windows message “A user account was deleted.”*

### Exact fields from the original Wazuh Event 4726 screenshot

The screenshot supplied with the project report shows the following **actual Wazuh Document Details** (not a reconstruction):

| Wazuh field | Observed value |
|---|---|
| `data.win.eventdata.targetUserName` | `SOARTest07` |
| `data.win.eventdata.targetSid` | `S-1-5-21-1024240460-4083470342-2122394320-1022` |
| `data.win.eventdata.targetDomainName` | `transmit` |
| `data.win.system.channel` | `Security` |
| `data.win.system.computer` | `transmit` |
| `data.win.system.eventID` | `4726` |
| `data.win.system.eventRecordID` | `109012` |
| `data.win.system.message` | `A user account was deleted.` |

**Evidence interpretation:** the screenshot identifies the same `SOARTest07` account and SID as the approved deletion, with the Windows audit event for user-account deletion. Together with Windows `UserNotFound`, this corroborates the successful removal.

**Screenshot file status:** a high-contrast copy of the original Event 4726 screenshot is embedded above. The SSH, PowerShell and Wazuh dashboard screenshots are now also published. Gmail approval screenshots have not yet been embedded.

## Live Test — Original Screenshot Evidence

The following are **optimized image copies/crops of the project's actual lab screenshots**, not simulated results. The SSH image focuses on the output pane; the Wazuh dashboard image is resized for GitHub. The original full-resolution source is preserved in the project report.

### Screenshot 1 — n8n SSH success: account deleted

![n8n SSH node success with code zero and SOARTest07 deletion](images/image13.webp)

**Observed:** SSH node returned `code: 0` and `SUCCESS: Deleted account SOARTest07`.

### Screenshot 2 — Independent Windows PowerShell confirmation

![Windows PowerShell Get-LocalUser SOARTest07 returned user not found](images/image14.webp)

**Observed:** `Get-LocalUser -Name SOARTest07` returned *User was not found*.

### Screenshot 3 — Wazuh deletion-event dashboard

![Wazuh dashboard account deletion event rule 60111](images/image15.webp)

**Observed:** Wazuh rule `60111` reports account deletion/disable events. See the detailed **Event 4726** screenshot below for exact `SOARTest07` identity and event metadata.

## Screenshot provenance

Original screenshots of all six checkpoints are embedded in the **AutoSentrix Professional / Illustrated Academic Word reports**, including:

- Windows PowerShell: account creation and account absent
- Wazuh: Event 4720 and target SID
- Gmail: alert and **Approve Delete**
- n8n: SSH `code: 0` and `SUCCESS` message
- Wazuh: Event 4726

**The SSH success, Windows not-found, Wazuh dashboard, and detailed Event 4726 screenshots are now in this repository.** Do not call any diagram or retyped command output a screenshot of the historical experiment.

## Result interpretation

The end-to-end lab test succeeded for the disposable account `SOARTest07`. It does **not** establish production readiness: webhook request authentication, least-privilege SSH execution and incident-bound approvals still require hardening.

[Back to Full Report](FULL_PROJECT_REPORT.md) | [Testing walkthrough](TESTING.md) | [Security limitations](SECURITY.md)
