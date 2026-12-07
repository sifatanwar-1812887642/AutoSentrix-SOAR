# AutoSentrix — Complete Step-by-Step Reproduction & Live Test

**A practical, end-to-end guide to reproduce the Wazuh → n8n → Gmail Approval → SSH/PowerShell security response lab.**

**Original successful test:** 2 December 2026 • Test account: **SOARTest07** • Status: **Deleted and independently verified**.

> ⚠️ **Educational/private lab only.** This workflow can permanently delete a Windows local account. The original proof of concept had an unauthenticated HTTP webhook and an administrator-privileged SSH account. Run only in an isolated, authorized test environment with disposable accounts. **Do not enable the destructive SSH command until you have verified the entire approval path and tested a harmless read-only SSH command.** This is *not* a production deployment guide.

## Guide map

| Phase | Steps | What you will accomplish |
|---|---|---|
| A. Network & services | 1–5 | Build the virtual network, install the platforms, collect account events |
| B. Wazuh detection & forwarding | 6–9 | Detect event 4720, forward rule 100301 JSON |
| C. Build all n8n nodes | 10–18 | Webhook, If, Gmail, approval, safety, Edit Fields, SSH |
| D. Safe validation | 19–21 | Test read-only connectivity, activate workflow, create disposable account |
| E. Live approval & proof | 22–29 | Approve Delete → verified Windows deletion → Wazuh event 4726 |
| F. Troubleshooting | 30 | Diagnose the errors encountered in the original lab |

All commands in this guide show **which machine** they belong to. Screenshots are from the original recorded project. [Full screenshot gallery](RESULTS.md) • [Seven-node settings](N8N_WORKFLOW.md) • [Source code](../windows/approved-account-delete.ps1).

---

## Phase A — Prepare the three virtual machines

### Step 1 — Build the VirtualBox NAT Network

On the **VirtualBox host computer**:

1. Create a **NAT Network** using the subnet `10.0.2.0/24`, with the DHCP service enabled if desired.
2. Attach all three virtual machine network adapters to the same **NAT Network**.
3. Assign or confirm the addresses below. New installations may use different IPs; if so, update *all* affected configuration values.

| VM | OS | Lab IP | Role |
|---|---|---|---|
| Wazuh Manager | Ubuntu | `10.0.2.6` | SIEM manager and rule/integration |
| n8n SOAR | Ubuntu | `10.0.2.7` | n8n workflow and Gmail approvals |
| Windows Victim | Windows 11 | `10.0.2.8` | Audited local user account and SSH target |

### Step 2 — Verify IPs and cross-host connectivity

**On each Ubuntu VM:**

```bash
ip -4 addr
hostname -I
```

**On Windows (PowerShell):**

```powershell
ipconfig
Test-NetConnection 10.0.2.6 -Port 1514
```

*Note:* The port check may require the Wazuh server to be installed first; at this point simply confirm routing and IP addresses.

### Step 3 — Install or verify Wazuh Manager

**On Ubuntu Wazuh Manager (10.0.2.6):** install Wazuh Manager, Indexer and Dashboard using their supported official installation procedure for your current OS version. The source report records the **running configuration**, not a historical exact Wazuh installer command/version; this step is intentionally not represented as a verbatim original installation transcript.

Verify the installed services:

```bash
sudo systemctl is-active wazuh-manager
sudo systemctl is-active wazuh-dashboard
sudo systemctl is-active wazuh-indexer
```

Open the Dashboard, confirm it is reachable, and retain its credentials privately.

### Step 4 — Run n8n with persistent Docker storage

**On the n8n Ubuntu VM (10.0.2.7):** install Docker Engine and the Docker Compose plugin compatible with your OS, and enable Docker.

Example Ubuntu package steps (availability varies by Ubuntu release):

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2
sudo systemctl enable --now docker
docker --version
docker compose version
```

Copy [the reproducible Compose example](../n8n/compose.example.yml) to a new private folder as `compose.yml`. The original installation used persistent volume `n8n_data`, Docker and Compose, with timezone `Asia/Dhaka`. **The example is not claimed to be the exact original Compose file.**

Then, from the directory containing `compose.yml`:

```bash
sudo docker compose up -d
sudo docker compose ps
curl -i http://10.0.2.7:5678/
```

Expected: HTTP `200 OK`. Open `http://10.0.2.7:5678` inside the lab and complete the n8n owner/account setup. Do not expose this HTTP-only example to the Internet.

### Step 5 — Install Wazuh Agent and enable Windows account auditing

**On Windows Victim (10.0.2.8):** install an official Windows Wazuh Agent, configure Manager address `10.0.2.6`, and register it. The original agent was called `Windows-Victim` (ID 004); the ID in a new lab will differ.

**In Administrator PowerShell:**

```powershell
Get-Service WazuhSvc
auditpol /get /subcategory:"User Account Management"
auditpol /set /subcategory:"User Account Management" /success:enable
```

Verify Windows Security event collection is active in the agent configuration. **Event 4720 = user account created**; **Event 4726 = user account deleted**. Avoid creating the test account until the detection and n8n flow are ready.

---

## Phase B — Configure Wazuh and alert delivery

### Step 6 — Add custom Wazuh rule 100301

**On Wazuh Manager (10.0.2.6):**

```bash
sudo grep -R -n 'id="100301"' /var/ossec/etc/rules/
sudo nano /var/ossec/etc/rules/local_rules.xml
```

Insert the following into the Wazuh local rules configuration, **without duplicating the rule or introducing nested incompatible group structures**. The example is also in [wazuh/local_rules.xml](../wazuh/local_rules.xml).

```xml
<group name="windows,identity,rogue_admin,">
  <rule id="100301" level="10">
    <if_sid>60109</if_sid>
    <description>Rogue administrator simulation: New account created $(win.eventdata.targetUserName)</description>
    <mitre><id>T1136</id></mitre>
  </rule>
</group>
```

Validate and restart:

```bash
sudo /var/ossec/bin/wazuh-analysisd -t
sudo systemctl restart wazuh-manager
sudo systemctl is-active wazuh-manager
```

**Expected:** syntax check passes; manager stays active. Event 4720 should be classified by rule `100301`.

### Step 7 — Add the Wazuh integration XML

**On Wazuh Manager:** edit `/var/ossec/etc/ossec.conf`:

```bash
sudo nano /var/ossec/etc/ossec.conf
```

Place the following **inside the existing `<ossec_config>` element** (do not create a second top-level element):

```xml
<integration>
  <name>custom-n8n-response</name>
  <hook_url>http://10.0.2.7:5678/webhook/wazuh-response</hook_url>
  <rule_id>100301</rule_id>
  <alert_format>json</alert_format>
</integration>
```

The **only** n8n Webhook path for this project is **`wazuh-response`**.

### Step 8 — Install the custom Python Wazuh integration

**On Wazuh Manager:**

```bash
sudo nano /var/ossec/integrations/custom-n8n-response
```

Paste the **full Python source** from [wazuh/custom-n8n-response](../wazuh/custom-n8n-response). Its key functions are:

- Read Wazuh's JSON alert file using `sys.argv[1]`.
- Read the configured Webhook URL using `sys.argv[3]`.
- Continue only when rule ID equals `100301`.
- HTTP POST the original alert JSON to n8n.

Do **not** copy a Python code sample without the initial shebang `#!/usr/bin/env python3`.

Then run:

```bash
sudo chown root:wazuh /var/ossec/integrations/custom-n8n-response
sudo chmod 750 /var/ossec/integrations/custom-n8n-response
sudo /var/ossec/bin/wazuh-integratord -t
sudo systemctl restart wazuh-manager
```

### Step 9 — Verify Wazuh integration startup

**On Wazuh Manager:**

```bash
sudo grep -a "Enabling integration for: 'custom-n8n-response'" /var/ossec/logs/ossec.log | tail -5
```

**Originally observed:** `Enabling integration for: 'custom-n8n-response'`.

This log proves the integration was loaded; **it does not by itself prove an account has been removed**.

---

## Phase C — Build and configure ALL seven n8n nodes

Create a new n8n workflow named **Wazuh SOAR - Automated Incident Response**. The final seven-node order is:

```text
Webhook
   |
   v
If (rule 100301 + username)
   | TRUE
   v
Send message and wait for response (Gmail)
   |
   v
approval check (IF)
   | TRUE
   v
Account Safety Check (IF)
   | TRUE
   v
Edit Fields
   |
   v
Execute a command (SSH -> Windows PowerShell)
```

**All IF False branches remain disconnected.** Do not connect a Manual Trigger directly to SSH, or it may bypass the Gmail approval route.

![Original AutoSentrix n8n workflow canvas](images/n8n-workflow.png)

### Step 10 — Configure Webhook node

**Where:** n8n UI → Add Node → **Webhook** → Parameters.

| Property | Value |
|---|---|
| HTTP Method | **POST** |
| Path | **wazuh-response** |
| Production URL | `http://10.0.2.7:5678/webhook/wazuh-response` |
| Authentication | **None** (original restricted lab only) |
| Respond | **Immediately** |
| Options → IP(s) Allowlist | `10.0.2.6` |

**Actual Webhook screenshot** — notice the IP Allowlist field; this screenshot belongs to Webhook setup, **not** Windows account creation:

![Original n8n Webhook IP allowlist setup](images/n8n-webhook-configuration.jpg)

Click **Save**. The Production URL works only once the workflow has been **Published/Activated** (Step 20). The Test URL requires n8n's listening/test execution mode. A 404 on the Production URL usually means it was not registered; a 403 often indicates the source machine is not on the IP allowlist.

### Step 11 — Configure the first If node (event filter)

**Where:** n8n → Add Node → **If** → connect Webhook output to If input.

Combine **both** conditions using **AND**:

| Field | Expression / Operator | Comparison |
|---|---|---|
| Condition 1 | `{{ $json.body.rule.id }}` → **is equal to** | `100301` |
| Condition 2 | `{{ $json.body.data.win.eventdata.targetUserName }}` → **is not empty** | — |

Connect **True** → Gmail; leave **False** disconnected.

### Step 12 — Configure Gmail credentials privately

**Full walkthrough:** [Gmail SMTP App Password creation, SMTP Send Email settings and final Gmail Approval credential setup](N8N_WORKFLOW.md#email-configuration--smtp-notifications-and-gmail-approval). Follow this before setting up the approval node.


**Where:** n8n → Gmail node → Credentials → Create/Connect a supported Gmail credential.

Configure the mailbox and recipient in the n8n UI according to the credential type available in your deployment. Test email sending to your own lab mailbox first. Do **not** paste Gmail Password, App Password, OAuth token, or SMTP secret into GitHub.

The original lab verified successful Gmail delivery. The exact mailbox address/secret is intentionally not published.

### Step 13 — Configure "Send message and wait for response" (Gmail)

**Where:** n8n → Add Node → **Gmail → Send message and wait for response**.

| Property | Value |
|---|---|
| Response Type | **Approval** |
| Type of Approval | **Approve and Disapprove** |
| Approve Button Label | **Approve Delete** |
| Disapprove Button Label | **Reject** |
| Message | **HTML** below |

Paste the email HTML below into the message body (use expression mode appropriate for your n8n version):

```html
<h2>Wazuh Security Alert - Approval Required</h2>
<p>A new Windows user account has been detected.</p>
<hr>
<p><b>Account Name:</b> {{ $json.body.data.win.eventdata.targetUserName }}</p>
<p><b>Account SID:</b> {{ $json.body.data.win.eventdata.targetSid }}</p>
<p><b>Account Created Time:</b> {{ $json.body.data.win.system.systemTime }}</p>
<p><b>Agent Name:</b> {{ $json.body.agent.name }}</p>
<p><b>Agent IP:</b> {{ $json.body.agent.ip }}</p>
<p><b>Rule ID:</b> {{ $json.body.rule.id }}</p>
<p><b>Description:</b> {{ $json.body.rule.description }}</p>
<p><b>Event ID:</b> {{ $json.body.data.win.system.eventID }}</p>
<hr>
<p>Please review this security incident and decide whether the newly
created account should be deleted.</p>
<p>Click <b>Approve Delete</b> to authorize the response,
or <b>Reject</b> to keep it unchanged.</p>
<p><b>Note:</b> No account will be deleted without approval
and additional safety validation.</p>
```

**Important:** The actual Wazuh user SID field is **`targetSid`** (not `targetUserSid`).

![Original Gmail security approval request](images/gmail-approval-request.png)

The node **sends the email and waits** for the recipient's decision. Simply receiving this email does **not** delete an account.

### Step 14 — Configure "approval check" (second If)

**Where:** Add an **If** node after the Gmail approval node and rename it exactly **approval check**.

| Parameter | Value |
|---|---|
| Value 1 (Expression) | `{{ $json.data.approved }}` |
| Operator | **is true** |

Connect **True** → Account Safety Check; leave **False** disconnected.

**Expected decision:** **Approve Delete → `approved = true` → True branch**. **Reject → false → workflow ends without reaching SSH.**

### Step 15 — Configure "Account Safety Check" (third If)

**Where:** Add another **If**, rename **Account Safety Check**. Use **AND** across three conditions:

1. `{{ $("Webhook").first().json.body.rule.id }}` **is equal to** `100301`.
2. `{{ $("Webhook").first().json.body.data.win.eventdata.targetUserName }}` **is not empty**.
3. `{{ $("Webhook").first().json.body.data.win.system.eventID }}` **is equal to** `4720`.

Connect **True** → Edit Fields; leave **False** disconnected.

These routing checks are not a substitute for verifying the *actual Windows account SID*; the SSH stage performs further checks.

### Step 16 — Configure Edit Fields node

**Where:** n8n → **Edit Fields (Set)** → Mode: **Manual Mapping**.

| New field | Type | Enter |
|---|---|---|
| `action` | String | `DELETE_ACCOUNT` |
| `username` | String / Expression | `{{ $("Webhook").first().json.body.data.win.eventdata.targetUserName }}` |
| `status` | String | `PENDING_DELETE` |
| `approved` | Boolean / Expression | `{{ $("Send message and wait for response").first().json.data.approved }}` |

**Expected:** a structured item containing the dynamic account name. The text `PENDING_DELETE` means **not yet deleted**.

### Step 17 — Prepare Windows OpenSSH and an authorized test SSH credential

**On Windows Victim (10.0.2.8), Administrator PowerShell:**

```powershell
Get-WindowsCapability -Online | Where-Object Name -like "OpenSSH.Server*"
# Run the next command ONLY if OpenSSH Server is absent.
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic
```

Restrict the firewall to the n8n VM:

```powershell
New-NetFirewallRule -DisplayName "n8n SSH Lab" -Direction Inbound -Protocol TCP -LocalPort 22 -RemoteAddress 10.0.2.7 -Action Allow
```

The original lab's Windows SSH account was **`n8n-ssh`**. Create/use a dedicated authorized lab account, and connect it to n8n's encrypted SSH credentials UI (never publish a password/key).

For the original working PowerShell default shell:

```powershell
New-Item -Path "HKLM:\SOFTWARE\OpenSSH" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell -Value "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
Restart-Service sshd
```

In the isolated historical test the SSH account was added to the local Administrators group (which is **high risk and not recommended outside this lab**). A production design needs an audited least-privilege alternative. **Do not copy administrator permissions onto a real workstation merely to follow this report.**

### Step 18 — Configure SSH "Execute a command" node

**Where:** n8n → Add Node → **SSH**.

| Property | Value |
|---|---|
| Node type | **SSH** |
| Resource | **Command** |
| Operation | **Execute** |
| Host | `10.0.2.8` |
| Port | `22` |
| SSH Username | `n8n-ssh` |
| Working Directory | `C:\Users\n8n-ssh` |

**Start safely:** enter `whoami` in the Command field, run a controlled read-only credential test and confirm `code: 0`.

Only after the approval route has been validated in the isolated disposable lab, use the exact **[Windows response PowerShell code](../windows/approved-account-delete.ps1)** as the SSH Command. Do not run it locally as a standalone `.ps1` because it contains n8n expressions.

Its critical validation logic is:

1. Gmail response must equal `true`.
2. Alert must match Wazuh rule `100301` and event `4720`.
3. Username must match a constrained local-account format.
4. Protected accounts (including `trans` and `n8n-ssh`) must be excluded.
5. Wazuh `targetSid` must be valid and equal the current Windows account's actual SID.
6. Account must not be a member of the built-in Administrators group.
7. Only then is `Remove-LocalUser -SID $user.SID` called.

**Do not directly connect the testing-only Manual Trigger to this SSH node.** In the original lab that unsafe bypass was removed before the successful live test.

---

## Phase D — Activate and safely validate the workflow

### Step 19 — Inspect all seven connections

In the n8n canvas confirm the exact order:

```text
Webhook [POST]
  └─ If [TRUE only]
       └─ Gmail: Send message and wait for response
            └─ approval check [TRUE only]
                 └─ Account Safety Check [TRUE only]
                      └─ Edit Fields
                           └─ SSH: Execute a command
```

Confirm all three **False** branches are unconnected, the production Webhook IP allowlist is `10.0.2.6`, and the Gmail and SSH credentials are valid. During initial validation keep the SSH Command **read-only**.

### Step 20 — Save and Publish/Activate the production Webhook

**On n8n:** Save and **Publish/Activate** the workflow. Use the *Production* webhook URL:

```text
http://10.0.2.7:5678/webhook/wazuh-response
```

For a safe transport-only test from the **Wazuh Manager (10.0.2.6)**, the integration log and n8n executions should confirm delivery. Avoid supplying fabricated user-creation data to an active destructive workflow. If needed, test Webhook connectivity while the deletion node is disabled/replaced with a harmless read-only command.

**Common errors:**

- `404 webhook not registered`: workflow not published/active, wrong HTTP method or path.
- `403 IP is not allowed`: sender source IP is not `10.0.2.6`; the earlier lab accidentally tried from n8n host `10.0.2.7`.

Inspect source routing on Wazuh Manager:

```bash
hostname -I
ip route get 10.0.2.7
```

### Step 21 — Create the disposable Windows user

**On Windows Victim, Administrator PowerShell** (never on an ordinary user's laptop):

```powershell
net user SOARTest07 * /add
Get-LocalUser -Name SOARTest07 | Select-Object Name,Enabled,SID
```

Enter a password at the interactive prompt; do not put the password in source files. The successful historical test used exactly the disposable username **`SOARTest07`**. If reproducing now, choose a fresh non-admin disposable name and adjust the expected evidence accordingly.

**Original Windows screenshot — account created:**

![Windows user SOARTest07 was created via net user](images/windows-test-account-created.webp)

**Observed in historical test:** `The command completed successfully.`

---

## Phase E — LIVE TEST: follow what happens after the Gmail decision

### Step 22 — Wazuh detects Security Event 4720

**Where:** Wazuh Dashboard → Threat Hunting / Events.

Filter by **Rule ID `100301`** and inspect the alert for account `SOARTest07`.

![Wazuh rule 100301 detection screenshot](images/wazuh-detection-4720.png)

**Expected:** Event `4720` is collected and matched by custom Wazuh rule `100301`.

### Step 23 — Verify target user and SID in the Wazuh alert

Open the Wazuh event's **Document Details**. Check:

```text
data.win.eventdata.targetUserName = SOARTest07
data.win.eventdata.targetSid  = S-1-5-21-1024240460-4083470342-2122394320-1022
data.win.system.eventID       = 4720
rule.id                       = 100301
```

The SID above is from the **original lab**, and will be different in a new Windows installation.

![Wazuh event 4720 account identity and SID](images/wazuh-account-identity.png)

### Step 24 — Wazuh integration sends JSON; Webhook and first If accept it

**Where:** Wazuh Manager custom integration → n8n **Webhook** → first **If**.

The Python script sends an HTTP POST containing the alert JSON. The Webhook receives it as `$json.body`. The first If checks `rule.id = 100301` and confirms `targetUserName` is present.

**Expected:** the first If follows **True**, and the Gmail node becomes eligible to execute. HTTP `200` from the Webhook **alone does not prove that Gmail was approved or account deletion happened**.

### Step 25 — Gmail email arrives; operator reviews and approves

**Where:** the configured Gmail inbox.

Open the **Wazuh Security Alert - Approval Required** message and confirm it contains the expected account name, SID, source agent, rule and event. Do **not** approve if the account is unfamiliar, privileged or not a disposable test identity.

![Gmail security alert with account details](images/gmail-approval-request.png)

The historical final workflow used **Approve Delete** and **Reject**. **"Approve Disable" was an earlier testing label**; it is not the final action name, because the actual approved action removes the account rather than merely disabling it.

![Gmail approval buttons — Approve Delete or Reject](images/gmail-approve-delete.jpg)

**If Reject:** no SSH deletion path is reached.  
**If Approve Delete:** the Gmail node resumes with `data.approved = true`; proceed to Step 26.

### Step 26 — What EXACTLY happens after pressing "Approve Delete"?

This is the part missing from the previous reproduction guide.

1. **Gmail sends the approval response back to the waiting n8n execution.** In the original lab n8n used the Gmail node's `data.approved` boolean.
2. **`approval check` evaluates `{{ $json.data.approved }}`.** True goes to `Account Safety Check`; False stops.
3. **`Account Safety Check` reads the original Webhook alert.** It checks Rule ID `100301`, a nonempty username and Windows Event ID `4720`.
4. **`Edit Fields` prepares the response payload.** It sets `action = DELETE_ACCOUNT`, `username = SOARTest07`, `status = PENDING_DELETE`, `approved = true`.
5. **SSH node opens its configured Windows connection.** It accesses `10.0.2.8` as the lab SSH account `n8n-ssh`.
6. **PowerShell re-verifies approval and alert identity.** It validates username format, protected-account exclusion, `targetSid` syntax and equality with the live Windows local account SID. It also blocks local Administrators group members.
7. **Only when every check succeeds does it execute `Remove-LocalUser -SID $user.SID`.** Otherwise it throws a `BLOCKED` error instead of deleting.
8. **The SSH node returns an execution result** including `code`, `stdout` and `stderr`. A green n8n node alone is not sufficient proof.

**This is not triggered by the Gmail button directly executing a Windows command**: it is the *existing paused workflow execution* resuming and following the approved True branch.

### Step 27 — Inspect SSH output for deletion SUCCESS

**Where:** n8n Executions → open the approved workflow execution → **Execute a command** (SSH) node → Output.

![Original n8n SSH success screenshot](images/ssh-deletion-success.png)

**Actual historical result:**

```text
code: 0
stdout: SUCCESS: Deleted account SOARTest07
SID: S-1-5-21-1024240460-4083470342-2122394320-1022
stderr: ""
```

**Meaning:** the SSH command completed with success and reported deletion of the test user with the SID shown. You must still check Windows state independently.

### Step 28 — Independently verify Windows user was deleted

**On Windows Victim, PowerShell:**

```powershell
Get-LocalUser -Name SOARTest07
```

![Original PowerShell screenshot — SOARTest07 was not found](images/windows-user-not-found.png)

**Actual historical observation:** `User SOARTest07 was not found.`

This is the **critical independent verification**. A `code: 0` or printed success message alone would not be enough to confirm the current Windows account state.

### Step 29 — Confirm Windows Event 4726 in Wazuh

**Where:** Wazuh Dashboard → Threat Hunting / Events.

Filter by deletion event **4726**, or the lab's corresponding Wazuh rule **60111**; open **Document Details** and confirm the username and SID match the account just removed.

![Wazuh deletion activity dashboard](images/wazuh-deletion-dashboard.png)

![Detailed Wazuh Windows Event 4726 showing SOARTest07](images/wazuh-event-4726-details.webp)

**Original observed deletion record:**

| Field | Value |
|---|---|
| `data.win.eventdata.targetUserName` | `SOARTest07` |
| `data.win.eventdata.targetSid` | `S-1-5-21-1024240460-4083470342-2122394320-1022` |
| `data.win.system.computer` | `transmit` |
| `data.win.system.eventID` | `4726` |
| `data.win.system.eventRecordID` | `109012` |
| `data.win.system.message` | `A user account was deleted.` |

**Final verified conclusion:** **SOARTest07 was deleted in the original controlled lab**, supported by the SSH success output, an independent Windows UserNotFound response, and a matching Windows deletion event in Wazuh.

---

## Phase F — Troubleshooting and interpretation

### Step 30 — Common issues, where to look, and what they mean

| Problem | Likely cause / diagnostic | Next safe action |
|---|---|---|
| n8n page unreachable | Docker container or network down | `docker compose ps`; `curl -i http://10.0.2.7:5678/` |
| n8n production Webhook gives **404** | Workflow not Published/Active, wrong method/path | Save/Publish workflow; confirm POST `wazuh-response` |
| Webhook gives **403** | Request from an IP outside `10.0.2.6` allowlist | From Manager: `hostname -I`, `ip route get 10.0.2.7` |
| No Wazuh alert | Windows auditing/agent/rule issue | `auditpol`, Wazuh Agent status, `wazuh-analysisd -t` |
| Wazuh alert but no Gmail | integration script or IF filter mismatch | Check manager logs, webhook execution, first If condition |
| Email received, but nothing continues | Approval node still waiting, rejected, or expression mismatched | Inspect Gmail node output and `data.approved` |
| Approval passed, but no SSH execution | Safety IF False, Edit Fields or connection issue | Inspect each node output before changing settings |
| SSH access denied / shell error | Credential, Windows OpenSSH or default shell | Test `whoami` over SSH and inspect Windows `sshd` service |
| SSH `code: 1` | Missing target user or a PowerShell `BLOCKED` condition | Read `stderr`; do **not** claim deletion |
| Missing target SID | Wrong field name | Use `data.win.eventdata.targetSid`, **not** `targetUserSid` |
| No Windows Event 4726 after deletion | Audit/collection delay or missing account-deletion event | Inspect local Windows Security Event Log and agent collection |

### Additional safety checks to test before trusting the workflow

- **Reject** must not reach SSH.
- A missing username or wrong Event ID must stop at an IF.
- A mismatched SID must produce a `BLOCKED` error.
- An Administrator or protected Windows account must not be deleted.
- An absent account must not be interpreted as a successful *new* deletion.
- The workflow must not have a Manual Trigger or alternative bypass connected to SSH.

> These controls document the **original lab behavior and intended guardrails**, not a penetration-tested production-security guarantee. The HTTP webhook was unauthenticated, the SSH identity had excessive privileges, and an immutable incident-to-approval cryptographic binding was not implemented. See [SECURITY.md](SECURITY.md).

---

## Source files and next reading

- [Complete seven-node workflow configuration](N8N_WORKFLOW.md)
- [Actual original screenshots and result-by-result gallery](RESULTS.md)
- [Wazuh detection rule XML](../wazuh/local_rules.xml)
- [Wazuh integration XML](../wazuh/ossec-integration.xml)
- [Wazuh Python integration executable](../wazuh/custom-n8n-response)
- [n8n Docker Compose example](../n8n/compose.example.yml)
- [Windows PowerShell response template](../windows/approved-account-delete.ps1)
- [Academic project report](FULL_PROJECT_REPORT.md)
- [Security considerations and limitations](SECURITY.md)
