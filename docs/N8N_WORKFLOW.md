# n8n Node-by-Node Setup

Workflow name: **Wazuh SOAR - Automated Incident Response**

```text
Webhook -> If (True) -> Send message and wait for response
 -> approval check (True) -> Account Safety Check (True)
 -> Edit Fields -> Execute a command (SSH)
```

## 1. Webhook
- Node type: **Webhook**
- Method: **POST**
- Path: **wazuh-response**
- Production URL: `http://10.0.2.7:5678/webhook/wazuh-response`
- Respond: **Immediately**
- IP(s) Allowlist: **10.0.2.6**
- Authentication: **None** in the historical lab; this is not secure enough for production.
- Save and Publish/Activate to register the production webhook.

**Actual n8n Webhook configuration screenshot** — this image shows the `10.0.2.6` IP allowlist and belongs here, **not** in the Windows account-creation live-test step:

![n8n Webhook settings with IP allowlist 10.0.2.6](images/n8n-webhook-configuration.jpg)

## 2. If
Use **AND**:
- `{{ $json.body.rule.id }}` → **is equal to** → `100301`
- `{{ $json.body.data.win.eventdata.targetUserName }}` → **is not empty**

True → Gmail node. False → unconnected.

## 3. Gmail: Send message and wait for response
- Node type: **Gmail → Send message and wait for response**
- Response Type: **Approval**
- Type of Approval: **Approve and Disapprove**
- Approve Button Label: **Approve Delete**
- Disapprove Button Label: **Reject**
- Connect a Gmail credential using the n8n UI, never put it in repository files.

Use the following as the message HTML (the SMTP/Gmail sender and recipient are configured separately):

```html
<h2>Wazuh Security Alert - Approval Required</h2>
<p>A new Windows user account has been detected.</p>
<hr>
<p><b>Account Name:</b>
{{ $json.body.data.win.eventdata.targetUserName }}</p>
<p><b>Account SID:</b>
{{ $json.body.data.win.eventdata.targetSid }}</p>
<p><b>Account Created Time:</b>
{{ $json.body.data.win.system.systemTime }}</p>
<p><b>Agent Name:</b>
{{ $json.body.agent.name }}</p>
<p><b>Agent IP:</b>
{{ $json.body.agent.ip }}</p>
<p><b>Rule ID:</b>
{{ $json.body.rule.id }}</p>
<p><b>Description:</b>
{{ $json.body.rule.description }}</p>
<p><b>Event ID:</b>
{{ $json.body.data.win.system.eventID }}</p>
<hr>
<p>Please review this security incident and decide whether the newly
created account should be deleted.</p>
<p>Click <b>Approve Delete</b> to authorize the response, or
<b>Reject</b> to keep it unchanged.</p>
<p><b>Note:</b> No account will be deleted without approval
and additional safety validation.</p>
```

## Email configuration — SMTP notifications and Gmail approval

The project used two related but distinct email configurations:

- **Earlier notification test:** n8n **Send Email** node with **Gmail SMTP + Google App Password**. Successful delivery was tested.
- **Final AutoSentrix response:** **Gmail → Send message and wait for response** node with **Approve Delete / Reject**. The exact historical credential authentication method for this final Gmail node was not documented; check the node's credential settings before recreating it. **SMTP App Password settings are not interchangeable with Gmail OAuth2 credentials.**

### A. Create and manage the Google App Password (SMTP)

1. Sign in to the Google account used to send lab notifications.
2. Open [Google Account Security](https://myaccount.google.com/security) and enable **2-Step Verification**.
3. Go to [Google App Passwords](https://myaccount.google.com/apppasswords). If the option is missing, the Google account may not be eligible or an administrator may restrict it.
4. Create a new App Password with a descriptive label such as `n8n-SOAR`.
5. Copy the newly generated **16-character App Password** when shown. This is **not** your regular Gmail login password.
6. Do **not** store the secret in GitHub, a screenshot, exported workflow JSON or documentation.

**Forgot the old password?** Google generally does not display an existing App Password again. Generate a replacement, update n8n SMTP credentials, send a test email, and only then revoke the old unused App Password. Do not unnecessarily change a working credential.

### B. Configure n8n SMTP Email Notification

1. Open n8n at `http://10.0.2.7:5678` in the isolated lab.
2. Open **Credentials**, choose **SMTP** (or create an SMTP credential from a **Send Email** node).
3. Configure:

   | Credential field | Lab configuration |
   |---|---|
   | Host | `smtp.gmail.com` |
   | Port | `465` |
   | SSL/TLS / Secure | **Enabled** |
   | User | Full Gmail sender address |
   | Password | Newly generated **Google App Password** |
   | Client Host Name | Leave blank unless your setup requires one |

4. Save the credential. In **Send Email**, select the SMTP credential, set **From** to the sender's Gmail address, **To** to an authorized test mailbox, and fill in a test **Subject** and **Text/HTML** body.
5. Run only a harmless **send-email test**, then check inbox and spam. Successful delivery validates SMTP, not account-remediation approval.

### C. Configure the FINAL Gmail approval email

The successful seven-node AutoSentrix workflow uses **Gmail → Send message and wait for response**, not the earlier standalone SMTP Send Email notification node.

1. In the final workflow open **Send message and wait for response**.
2. Set the node's **Gmail Credential** to an authorized connected Gmail account. If the credential type is **Gmail OAuth2**, sign in/authorize through its connection flow; do **not** enter an SMTP App Password into OAuth2 fields.
3. Set **Response Type = Approval** and **Type of Approval = Approve and Disapprove**.
4. Set **Approve Button Label = Approve Delete** and **Disapprove Button Label = Reject**.
5. Set the email recipient and subject. Use the dynamic security-alert HTML documented in **Section 3 below**, including the `targetUserName` and `targetSid` expressions.
6. Save and test safely with the Windows deletion SSH action **disabled/replaced by a read-only command**. The Gmail node should **wait for the recipient's response**; after approval, the next **approval check** IF must evaluate `{{ $json.data.approved }}`.
7. **Reject** must end without reaching SSH. Only an approved and validated disposable test account should ever reach the deletion path.

**Key difference:** Google App Password belongs to the SMTP credential used by the earlier notification test; the final Gmail approval node must be configured with its own compatible credential type. The project's original final Gmail authentication mechanism was not preserved in the report, so this document does not guess it.

---

## 4. approval check (If)
Condition: `{{ $json.data.approved }}` → **is true**.

True → Account Safety Check; False → unconnected.

## 5. Account Safety Check (If)
Use three **AND** conditions:
- `{{ $("Webhook").first().json.body.rule.id }}` equals `100301`
- `{{ $("Webhook").first().json.body.data.win.eventdata.targetUserName }}` is not empty
- `{{ $("Webhook").first().json.body.data.win.system.eventID }}` equals `4720`

True → Edit Fields; False → unconnected.

## 6. Edit Fields
Mode: **Manual Mapping**

| Field | n8n type | Value |
|---|---|---|
| `action` | String | `DELETE_ACCOUNT` |
| `username` | String/Expression | `{{ $("Webhook").first().json.body.data.win.eventdata.targetUserName }}` |
| `status` | String | `PENDING_DELETE` |
| `approved` | Boolean/Expression | `{{ $("Send message and wait for response").first().json.data.approved }}` |

A pending status **does not imply deletion succeeded**.

## 7. Execute a command (SSH)
- Node type: **SSH**
- Resource: **Command**
- Operation: **Execute**
- Credential: Windows host `10.0.2.8`, port `22`, user `n8n-ssh`
- Working Directory: `C:\Users\n8n-ssh`
- PowerShell Command: copy the **complete text** of [approved-account-delete.ps1](../windows/approved-account-delete.ps1) to the Command field.

The account delete action is destructive. Start with harmless commands like `whoami` while building the workflow. Do **not** attach an independent Manual Trigger to this node. An IF branch controls workflow routing, but is not by itself a cryptographic approval guarantee.

## Important correctness details

- The real Windows account SID was in `data.win.eventdata.targetSid`; using `targetUserSid` caused missing SID.
- A Wazuh Alert for a newly created account should contain `data.win.system.eventID = 4720`.
- The HTTP 200 response only confirms the Webhook received the request, not that Gmail Approval or deletion happened.
- The lab used administrator privileges for the SSH account. See [SECURITY.md](SECURITY.md).
- Keep this a lab project. Do not import directly into production.
