# Reproduce AutoSentrix in a Controlled Lab

This walkthrough covers the configuration used by the successful demonstration. Do not run the deletion workflow on production systems. **Use disposable VMs and test accounts only.**

## Step 1 — Build a 3-VM network

Create a VirtualBox NAT Network with subnet \`10.0.2.0/24\` and connect all guests. Example roles:

- Wazuh Manager: Ubuntu, \`10.0.2.6\`
- n8n: Ubuntu, \`10.0.2.7\`
- Windows Victim: Windows 11, \`10.0.2.8\`

Check IPs with \`hostname -I\` (Ubuntu) and \`ipconfig\` (Windows). Ensure guest-to-guest connectivity.

## Step 2 — Run n8n

This is a **reproducible Docker Compose example**; the exact historical Compose file was not retained.

On the n8n Ubuntu VM, install and start Docker and Compose according to your Ubuntu release. Then copy [compose.example.yml](../n8n/compose.example.yml) into a separate lab directory as \`compose.yml\`.

\`\`\`bash
docker compose up -d
docker compose ps
curl -i http://10.0.2.7:5678/
\`\`\`

Expected: HTTP \`200 OK\`. Open \`http://10.0.2.7:5678\` from the lab. Persistent data uses Docker volume \`n8n_data\`. Keep it private—HTTP and disabled secure cookies are for the isolated lab.

## Step 3 — Install/verify Wazuh Windows Agent

Install the official Wazuh Agent on Windows 11, set the manager address \`10.0.2.6\`, and register the agent as \`Windows-Victim\`. The successful environment showed Agent ID \`004\`. **Agent IDs vary in new installations.**

Confirm the Windows service is running:

\`\`\`powershell
Get-Service WazuhSvc
\`\`\`

Enable Windows account-management auditing in an **Administrator PowerShell** session:

\`\`\`powershell
auditpol /get /subcategory:"User Account Management"
auditpol /set /subcategory:"User Account Management" /success:enable
\`\`\`

Make sure the agent collects the Windows Security event channel. Event **4720** indicates user creation; **4726** indicates user deletion.

## Step 4 — Add custom Wazuh detection rule

On Manager \`10.0.2.6\`, merge [local_rules.xml](../wazuh/local_rules.xml) into \`/var/ossec/etc/rules/local_rules.xml\` (avoid duplicate rule IDs). Then:

\`\`\`bash
sudo /var/ossec/bin/wazuh-analysisd -t
sudo systemctl restart wazuh-manager
sudo systemctl is-active wazuh-manager
\`\`\`

Rule \`100301\` has parent \`60109\`, level \`10\`, MITRE \`T1136\`, and includes the created account name.

## Step 5 — Configure the Wazuh → n8n integration

Insert [ossec-integration.xml](../wazuh/ossec-integration.xml) **inside** the existing \`<ossec_config>\` element in \`/var/ossec/etc/ossec.conf\`.

Put [custom-n8n-response](../wazuh/custom-n8n-response) at \`/var/ossec/integrations/custom-n8n-response\`:

\`\`\`bash
sudo chown root:wazuh /var/ossec/integrations/custom-n8n-response
sudo chmod 750 /var/ossec/integrations/custom-n8n-response
sudo /var/ossec/bin/wazuh-integratord -t
sudo systemctl restart wazuh-manager
sudo grep -a "Enabling integration for: 'custom-n8n-response'" /var/ossec/logs/ossec.log | tail -5
\`\`\`

The integration posts **rule 100301** JSON to \`http://10.0.2.7:5678/webhook/wazuh-response\`.

## Step 6 — Build the seven n8n nodes

Follow [N8N_WORKFLOW.md](N8N_WORKFLOW.md). The Webhook must use:

- HTTP method \`POST\`
- Path \`wazuh-response\`
- Response immediately
- Lab source IP allowlist \`10.0.2.6\`
- Authentication \`None\` **only as recorded for the lab** (production must add authentication)

Link nodes only along the approved True branches. **Do not connect a Manual Trigger directly to the SSH action.**

## Step 7 — Prepare Windows SSH

In Windows **Administrator PowerShell**:

\`\`\`powershell
Get-WindowsCapability -Online | Where-Object Name -like "OpenSSH.Server*"
# Only if absent:
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic
\`\`\`

Allow TCP 22 only from the n8n VM. The following is an example; inspect existing firewall rules first:

\`\`\`powershell
New-NetFirewallRule -DisplayName "n8n SSH Lab" -Direction Inbound -Protocol TCP -LocalPort 22 -RemoteAddress 10.0.2.7 -Action Allow
\`\`\`

Create a dedicated Windows account for the SSH service, configure its credential in n8n, and **do not store the password in this repository**. The lab account was \`n8n-ssh\`.

An issue with the Windows SSH default shell was resolved using:

\`\`\`powershell
New-Item -Path "HKLM:\SOFTWARE\OpenSSH" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell -Value "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
Restart-Service sshd
\`\`\`

The lab granted \`n8n-ssh\` Administrators membership for the proof of concept. **This is high risk; do not copy it into production.** The lab verified \`whoami\`, \`whoami /groups\`, and \`Get-LocalUser\` remotely.

## Step 8 — Test safely before deletion

**Before submitting mock webhook alerts, replace the SSH action with a read-only command such as \`whoami\`, or disable the destructive path.** A fake alert can otherwise lead to an actual deletion if an operator approves.

The original lab tested email delivery and approval with \`SOARTest01\` and then tested the real account lifecycle with \`SOARTest07\`.

For live testing, first create a *disposable, non-administrator* Windows account, confirm the email shows the intended name and \`targetSid\`, and only approve after confirming it is safe to remove. Do not use \`trans\`, \`n8n-ssh\`, system users, or real accounts.

\`\`\`powershell
# On Windows, administrator terminal. Prompts for test account password.
net user SOARTest07 * /add
Get-LocalUser -Name SOARTest07 | Select-Object Name,Enabled,SID
\`\`\`

Wazuh should detect Event \`4720\`; the Gmail approval should display username + SID; the SSH action checks those identifiers before deleting. Finally, independently verify:

\`\`\`powershell
Get-LocalUser -Name SOARTest07
\`\`\`

The verified run returned \`User SOARTest07 was not found\`; Wazuh additionally recorded event \`4726\`.

## Step 9 — Troubleshooting

- **404, webhook not registered:** n8n production workflow not published/active; verify exact POST path.
- **403, IP not allowed:** run the request from the actual Wazuh Manager VM, check \`hostname -I\` and \`ip route get 10.0.2.7\`.
- **SSH shell errors:** check OpenSSH default PowerShell shell and SSH credentials.
- **Missing SID:** Windows/Wazuh event field is \`data.win.eventdata.targetSid\`, **not** \`targetUserSid\`.
- **No account returned:** dynamic username may not exist on Windows. A \`code:1\` SSH output is not proof that deletion occurred.

See [TESTING.md](TESTING.md) and [SECURITY.md](SECURITY.md) for evidence and limitations.
