# AutoSentrix-SOAR

**Human-in-the-Loop Security Orchestration and Automated Response for Windows Local Account Creation**

AutoSentrix is a cybersecurity lab project integrating **Wazuh SIEM**, **n8n SOAR**, **Gmail approval**, and **Windows OpenSSH/PowerShell**. It detects a new Windows local account (Security Event **4720**), notifies an operator, and—only after the operator approves and identity checks succeed—removes the approved test account.

> **Lab demonstration, not a production-ready security control.** The verified setup used an IP-restricted HTTP webhook without request authentication and a highly privileged SSH account. Use only in a controlled, isolated environment. A successful lab test does not establish that the workflow is safe on production systems.

## 📖 Start here — Full Project Report

**[📘 READ THE FULL AUTOSENTRIX PROJECT REPORT](docs/FULL_PROJECT_REPORT.md)**

**[✅ VERIFIED RESULT: SOARTest07 was deleted](docs/RESULTS.md)** — view the actual SSH success output, Windows *UserNotFound* result and Wazuh Event 4726 evidence.

The report includes **abstract, objectives, architecture, methodology, laboratory setup, seven-node workflow, exact source-code links, step-by-step reproduction, eight live-test checkpoints, results, limitations and future work**.

For hands-on reproduction: **[Step-by-Step Installation](docs/REPRODUCE.md)** · **[Configure n8n](docs/N8N_WORKFLOW.md)** · **[Live-Test Evidence](docs/TESTING.md)**.

> **Image note:** The repository currently contains an architecture SVG. The **Wazuh Event 4726 screenshot** is now available on the [Results page](docs/RESULTS.md). SSH success, Windows Account Not Found, and Wazuh dashboard screenshots are also available on the [Results page](docs/RESULTS.md). Gmail approval screenshots and the 27-page Word report remain outside GitHub. The testing guide provides the recorded outcomes and verification commands.

## Verified result

On **2 December 2026**, the lab created test account **SOARTest07** on Windows. Wazuh rule **100301** detected account creation, n8n delivered the Gmail approval request, and the approved SSH action returned `code: 0` and `SUCCESS: Deleted account SOARTest07`. An independent `Get-LocalUser -Name SOARTest07` check returned *user not found*. The Wazuh dashboard also showed the subsequent **4726** deletion event.

## System architecture

![AutoSentrix system architecture](images/autosentrix-architecture.svg)

**Note:** The original live-test screenshots (Wazuh, n8n, Gmail and Windows) are not yet uploaded to the repository. The diagram below is schematic, not a screenshot.


```mermaid
flowchart TD
    W["Windows 11 Victim\n10.0.2.8"] -->|"Security Event 4720"| M["Wazuh Manager\n10.0.2.6\nRule 100301"]
    M -->|"custom-n8n-response\nHTTP POST JSON"| H["n8n Webhook\n10.0.2.7:5678\n/wazuh-response"]
    H --> F{"Rule + username valid?"}
    F -->|No| STOP["Stop"]
    F -->|Yes| G["Gmail: wait for approval"]
    G --> A{"Approved?"}
    A -->|No| STOP
    A -->|Yes| S{"Event, username,\nSID and protected-account checks"}
    S -->|No| STOP
    S -->|Yes| SSH["SSH -> Windows PowerShell\nRemove-LocalUser"]
    SSH --> V["Confirm account absent\nand Event 4726"]
```

## Lab machines

| Host | IP | Role |
|---|---|---|
| Ubuntu / Wazuh Manager | `10.0.2.6` | Wazuh manager, custom rule and integration |
| Ubuntu / n8n | `10.0.2.7` | Docker-based n8n workflow, Gmail approvals |
| Windows 11 | `10.0.2.8` | Wazuh Agent `Windows-Victim` (ID 004), SSH target |

The original lab used VirtualBox NAT Network `10.0.2.0/24` and the `Asia/Dhaka` time zone.

## n8n workflow: exactly 7 active nodes

| Order | Node | Role |
|---|---|---|
| 1 | **Webhook** | POST `/webhook/wazuh-response`, source-IP allowlist `10.0.2.6` |
| 2 | **If** | Wazuh rule `100301` and username non-empty |
| 3 | **Send message and wait for response** (Gmail) | Account name, SID and event details; **Approve Delete / Reject** |
| 4 | **approval check** (If) | `{{$json.data.approved}}` is true |
| 5 | **Account Safety Check** (If) | Rule `100301`, username present, event `4720` |
| 6 | **Edit Fields** | `DELETE_ACCOUNT`, dynamic username, `PENDING_DELETE`, approval |
| 7 | **Execute a command** (SSH) | Check approval/SID/protected accounts, then delete |

The **False** branches must not reach SSH. A testing-only **Manual Trigger** was disconnected from SSH before the successful live test.

## Repository guide

- [Installation and reproduction](docs/REPRODUCE.md)
- [Detailed n8n node setup](docs/N8N_WORKFLOW.md)
- [Live-test evidence and troubleshooting](docs/TESTING.md)
- [Lab security limitations](docs/SECURITY.md)
- [Wazuh rule](wazuh/local_rules.xml)
- [Wazuh integration config fragment](wazuh/ossec-integration.xml)
- [Python forwarding integration](wazuh/custom-n8n-response)
- [Lab-only PowerShell response logic](windows/approved-account-delete.ps1)
- [Example n8n Compose file](n8n/compose.example.yml)

**Important:** `compose.example.yml` is a reproducible example, not a recovered copy of the exact historical Compose file. Likewise this repository documents the workflow; it does **not** contain an imported n8n export JSON. Build the seven nodes following the walkthrough or export a sanitized workflow from your own n8n instance.

## Do not commit credentials

Do not upload real Gmail app passwords, SSH keys, n8n credential exports, Wazuh secrets, webhook tokens, or raw incident evidence containing private information. See [SECURITY.md](docs/SECURITY.md).

## Status

**End-to-end Windows lab test: verified.** Production hardening, authenticated webhook delivery, incident-bound approval, and least-privilege response execution: **not implemented/verified**.
