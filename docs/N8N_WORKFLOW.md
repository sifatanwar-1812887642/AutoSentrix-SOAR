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
