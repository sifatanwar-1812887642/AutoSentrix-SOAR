# AutoSentrix — Live Test Results & Original Screenshot Evidence

**Status: Verified successful deletion of the disposable Windows local account `SOARTest07`.**  
**Test date:** 2 December 2026 · **Windows:** `10.0.2.8` · **Wazuh Manager:** `10.0.2.6` · **n8n:** `10.0.2.7`

> All images shown below are **original project/lab screenshots at their source resolution** — not AI-generated examples or tiny reconstructions. They are not evidence of production readiness. Open any image in a new tab for a larger view.

## Full n8n workflow

![The actual seven-node n8n incident response workflow](images/n8n-workflow.png)

The live sequence was: **Webhook → If → Gmail Approval → approval check → Account Safety Check → Edit Fields → SSH Command**. The older Manual Trigger was disconnected from SSH in the verified run.

## Original live-test screenshots, step by step

### 1 — Create the disposable Windows test account

On the Windows victim, an administrator ran:

```powershell
net user SOARTest07 * /add
```

![Original Windows PowerShell terminal showing net user SOARTest07 account created successfully](images/windows-test-account-created.webp)

**Observed:** `The command completed successfully.`

### 2 — Wazuh detects account creation (Event 4720)

![Wazuh threat hunting dashboard showing rule 100301](images/wazuh-detection-4720.png)

**Observed:** Windows Security Event **4720**, matched by Wazuh custom rule **100301**.

### 3 — Inspect the account identity in the Wazuh alert

![Wazuh alert document showing SOARTest07 target SID and Event 4720](images/wazuh-account-identity.png)

**Observed target:** Account `SOARTest07`, with the SID `S-1-5-21-1024240460-4083470342-2122394320-1022`. The Windows field is `data.win.eventdata.targetSid`.

### 4 — Gmail receives the approval request

![Original Gmail security approval request with SOARTest07 details](images/gmail-approval-request.png)

**Observed:** Email contained account name, SID, agent name/IP, rule ID and the event details.

### 5 — Human chooses Approve Delete

![Original Gmail Approve Delete and Reject buttons](images/gmail-approve-delete.jpg)

**Observed:** The operator selected **Approve Delete**. A rejected request does not reach the destructive SSH action.

### 6 — n8n SSH executes and reports successful deletion

![Original n8n SSH output: code 0, SUCCESS Deleted account SOARTest07](images/ssh-deletion-success.png)

**Actual output:**

```text
code: 0
stdout: SUCCESS: Deleted account SOARTest07
SID: S-1-5-21-1024240460-4083470342-2122394320-1022
stderr: ""
```

This is a recorded lab output, **not a simulated command result**.

### 7 — Independent Windows verification: user not found

![Original Windows PowerShell output: SOARTest07 was not found](images/windows-user-not-found.png)

**Command:**

```powershell
Get-LocalUser -Name SOARTest07
```

**Observed:** `User SOARTest07 was not found.` This independently supports the deletion result.

### 8 — Wazuh dashboard shows account deletion activity

![Original Wazuh dashboard showing account deletion event rule 60111](images/wazuh-deletion-dashboard.png)

**Observed:** Wazuh account-deletion activity was recorded under rule **60111**.

### 9 — Detailed deletion audit record (Windows Event 4726)

![Original Wazuh document details: SOARTest07 user account deleted Event 4726](images/wazuh-event-4726-details.webp)

This is the key Windows deletion-audit screenshot. It shows:

| Wazuh event field | Verified value |
|---|---|
| `data.win.eventdata.targetUserName` | `SOARTest07` |
| `data.win.eventdata.targetSid` | `S-1-5-21-1024240460-4083470342-2122394320-1022` |
| `data.win.eventdata.targetDomainName` | `transmit` |
| `data.win.system.channel` | `Security` |
| `data.win.system.computer` | `transmit` |
| `data.win.system.eventID` | `4726` |
| `data.win.system.eventRecordID` | `109012` |
| `data.win.system.message` | `A user account was deleted.` |

## Final conclusion

**The account was successfully deleted in the controlled lab.** This finding is supported by three independent signals:

1. **SSH execution:** `code: 0` and explicit `SUCCESS: Deleted account SOARTest07`.
2. **Windows state:** `Get-LocalUser -Name SOARTest07` returned **user not found**.
3. **Security audit:** Windows Event **4726**, naming the same account and SID, was visible in Wazuh.

The screenshot evidence documents a successful **single authorized disposable-account test**. It does **not** establish that the current HTTP webhook, administrator-level SSH credential or email approval binding is safe for use in production. See [Security Limitations](SECURITY.md).

---

**Continue reading:** [Full Project Report](FULL_PROJECT_REPORT.md) · [Step-by-Step Reproduction](REPRODUCE.md) · [Seven-node n8n Setup](N8N_WORKFLOW.md) · [Security Limitations](SECURITY.md)
