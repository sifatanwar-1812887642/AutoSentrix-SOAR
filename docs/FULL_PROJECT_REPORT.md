# AutoSentrix — Full Project Report & Reproduction Index

> **Project:** AutoSentrix: A Human-in-the-Loop Security Orchestration and Automated Incident Response System for Unauthorized Windows Account Detection and Remediation  
> **Lab demonstration date:** December 2, 2026  
> **Status:** End-to-end disposable-account test verified; not hardened for production.

**Read this page first.** It links the academic-style report, the complete implementation commands and code, the seven n8n nodes, and the live-test evidence in a logical sequence.

## Quick navigation

| Section | Where to read | What you will learn |
|---|---|---|
| 1. Project report | **This page** | Abstract, background, methodology, architecture, findings |
| 2. Recreate the lab | [Step-by-step reproduction guide](REPRODUCE.md) | Install/configure Wazuh, Docker, n8n, Windows auditing, SSH |
| 3. Build the automation | [Seven n8n nodes and Gmail HTML](N8N_WORKFLOW.md) | Exact node settings and expressions |
| 4. Code | [Wazuh XML](../wazuh/local_rules.xml) · [Integration XML](../wazuh/ossec-integration.xml) · [Python sender](../wazuh/custom-n8n-response) · [PowerShell](../windows/approved-account-delete.ps1) | Implement the detection and response |
| 5. Run the live test | [Testing guide and real observed results](TESTING.md) | Account creation, Wazuh alert, approval, SSH result, deletion verification |
| 6. Security and limitations | [Security notes](SECURITY.md) | Why the reproduced lab must not be treated as production-ready |

## Project overview

AutoSentrix demonstrates a controlled security orchestration workflow linking **Wazuh SIEM** and **n8n** to respond to newly created Windows local accounts. Wazuh collects Windows Event **4720** and applies custom rule **100301**. A custom Python integration forwards the resulting JSON alert to a private n8n endpoint named **`wazuh-response`**. n8n verifies the alert and sends an approval email. If an operator selects **Approve Delete**, the workflow validates the account name, security event, target SID and protected-account restrictions before an authorized SSH/PowerShell action removes the disposable test account. Independent Windows and Wazuh checks corroborate the result.

This is **human-in-the-loop** automation, not fully autonomous remediation. Rejecting the request or failing safety checks does not route the workflow to SSH.

## 1. Abstract

The objective of AutoSentrix was to assess whether a Wazuh event detection could automatically trigger a human-supervised SOAR response and reliably remove an unauthorized test account on a Windows endpoint. The laboratory used three VirtualBox VMs and a seven-node n8n workflow. A live test demonstrated that a newly created Windows account (`SOARTest07`) generated event 4720, triggered Wazuh rule 100301, initiated a Gmail approval, and was removed after approval using an SSH PowerShell command. The SSH node returned successful output, Windows no longer found the account, and Wazuh recorded deletion event 4726. The result demonstrates the feasibility of the mechanism in a controlled environment while identifying security gaps that must be addressed before any production deployment.

**Keywords:** Wazuh, n8n, SOAR, SIEM, Windows Security Event 4720, SSH, human-in-the-loop, incident response, MITRE ATT&CK T1136.

## 2. Problem statement and aim

Creating an unexpected local Windows account can signal suspicious persistence or unauthorized access. Security monitoring without a response process requires an analyst to identify the alert, verify the affected identity, and execute remediation manually. AutoSentrix explores whether this process can be automated without removing the operator's final approval.

**Aim:** Build and validate a human-supervised workflow that detects the creation of a Windows local user and carries out a verified response after authorization.

**Specific objectives:**

1. Monitor Windows account-management events with Wazuh.
2. Configure a distinct alert rule with identifier 100301.
3. Forward matched alerts as JSON to n8n using a custom integration.
4. Ask an operator to approve or reject the response through Gmail.
5. Verify the event identity and SID before initiating remediation.
6. Confirm the result using an independent Windows command and an audit event.

## 3. Scope and laboratory environment

| Component | Machine/address | Purpose |
|---|---|---|
| Wazuh Manager | Ubuntu, **10.0.2.6** | Rule evaluation and alert forwarding |
| n8n SOAR | Ubuntu/Docker, **10.0.2.7:5678** | Webhook, approval workflow and SSH action |
| Windows victim | Windows 11, **10.0.2.8** | Agent, account-management events, controlled remediation |
| Network | VirtualBox NAT Network, **10.0.2.0/24** | Isolated communication between lab VMs |

The Windows Wazuh Agent appeared as `Windows-Victim` (ID 004) in the successful lab; a new installation will have its own Agent ID.

**Architecture illustration:**

![AutoSentrix architecture](../images/autosentrix-architecture.svg)

Detailed architecture, host settings and test constraints are in [REPRODUCE.md](REPRODUCE.md).

## 4. Methodology and workflow

1. **Collect** Windows account-management events.
2. **Detect** creation event 4720 using Wazuh rule 100301 (parent rule 60109; MITRE ATT&CK T1136).
3. **Forward** the matched JSON through `custom-n8n-response` to the n8n production webhook `/webhook/wazuh-response`.
4. **Filter** the webhook payload to ensure a matching rule ID and non-empty target username.
5. **Notify** the operator with an email containing the username, target SID, agent details, event ID and timestamp.
6. **Wait** for **Approve Delete** or **Reject**.
7. **Validate** the approved event, local Windows account name and SID match; refuse protected accounts and Administrator-group members.
8. **Respond** through the SSH node running a PowerShell local-user removal command only after the checks pass.
9. **Verify** by checking Windows account inventory and the Wazuh deletion event.

The seven n8n nodes are **Webhook → If → Send message and wait for response (Gmail) → approval check (If) → Account Safety Check (If) → Edit Fields → Execute a command (SSH)**. False branches are intentionally disconnected. A testing-only Manual Trigger was disconnected from SSH prior to the successful live test.

See the [exact node instructions, expressions and Gmail HTML](N8N_WORKFLOW.md) and the [response PowerShell template](../windows/approved-account-delete.ps1).

## 5. Implementation and reproduction

Use [REPRODUCE.md](REPRODUCE.md) as the step-by-step setup manual, in this order:

- Configure the three VirtualBox guest network interfaces.
- Install Docker/n8n on Ubuntu and verify HTTP 200 locally.
- Install and register Wazuh Agent on Windows and enable User Account Management auditing.
- Add `local_rules.xml` and validate Wazuh analysisd.
- Add the XML integration in `ossec.conf` and install the custom executable Python integration.
- Configure the exact production webhook and all seven n8n nodes.
- Enable the Windows OpenSSH service, permit TCP 22 from the n8n host, and test read-only SSH commands.
- Validate with disposable local accounts, only enabling the destructive action after checks.

**Important reproducibility distinction:** The Docker Compose file in the repository is a documented example; the original historical Compose file was not recovered. The repository currently does not contain a sanitized importable n8n workflow export. The documented node settings permit manual reproduction, but readers should not mistake them for a validated importable workflow JSON.

## 6. Live test — December 2, 2026

The following are **observed results of the original laboratory test**, not simulated outputs:

| Step | Checkpoint | Verified observation |
|---|---|---|
| **01** | Create account | `net user SOARTest07 * /add` returned successful account creation |
| **02** | Detect in Wazuh | Windows Event **4720**, custom rule **100301** |
| **03** | Inspect identity | Test username `SOARTest07` and target SID `S-1-5-21-1024240460-4083470342-2122394320-1022` |
| **04** | Receive email | Gmail approval contained username, SID, agent and alert details |
| **05** | Approve remediation | Operator selected **Approve Delete** |
| **06** | Execute SSH response | `code: 0`; `SUCCESS: Deleted account SOARTest07` |
| **07** | Check Windows independently | `Get-LocalUser -Name SOARTest07` returned **user not found** |
| **08** | Corroborate audit trail | Wazuh showed Windows Event **4726** for account deletion |

The source project Word report contains the original live-test screenshots. **The original Wazuh Event 4726 screenshot is now published in the [Results page](RESULTS.md); the SSH success, Windows PowerShell not-found, and Wazuh dashboard screenshots are now also embedded on the Results page. Gmail approval screenshots are not yet embedded.** Do not interpret the architecture illustration as a real screenshot.

See [TESTING.md](TESTING.md) for validation commands, observed errors and checkpoints.

**[Read detailed observed proof that SOARTest07 was deleted →](RESULTS.md)**

## 7. Results and discussion

The verified account was detected, submitted for human review, removed after approval, and independently found absent on Windows. The subsequent Wazuh deletion event provides a separate audit signal. These are stronger observations than an HTTP response or an n8n node's green execution check alone.

The result supports **functional feasibility in a single authorized lab test**. It does not establish production reliability, low false-positive rates, complete resistance to attack, or safe remediation across arbitrary users.

## 8. Security limitations

The verified lab used **Webhook Authentication: None**, relying on IP allowlisting. The SSH account had **administrator-level privileges**, and Gmail approval was **not cryptographically bound to an immutable, uniquely authenticated incident**. These are substantial risks. The protected-account list and SID checks are helpful but not a substitute for least privilege, request authentication, anti-replay controls and operational safeguards.

See [SECURITY.md](SECURITY.md) for the detailed risk register and hardening recommendations.

## 9. Future work

- Replace lab HTTP/allowlisting with authenticated, encrypted alert transport.
- Bind approval to a unique immutable incident record and a trusted approving identity.
- Use a least-privilege Windows response service instead of an administrator SSH shell.
- Prefer reversible disable/quarantine before permanent account removal.
- Add robust error handling, review/audit logs, rollback considerations, and automated negative testing.
- Export a **sanitized** n8n workflow and publish redacted screenshots for more convenient reproduction.

## 10. Conclusion

AutoSentrix demonstrates an end-to-end Wazuh-to-n8n SOAR process in which human approval gates a Windows local-account response. The December 2, 2026 live test showed successful detection, email review, account removal, and independent verification. Its educational value is the reproducible architecture, explicit approval gates and auditable outcome. Before deployment outside the isolated lab, the security constraints documented above require substantial hardening.

---

## Source evidence and reproducibility notes

This report is structured from the project's previously authored academic/technical documentation and the recorded successful lab test. The downloadable illustrated Word report remains the fuller **27-page version with original screenshots**. The GitHub-readable version serves as a clear navigation point to the repository's source code and implementation guides. This report must not be interpreted as new independent test execution.
