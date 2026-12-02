# Security Model and Limitations

AutoSentrix is a controlled **educational lab**. The published example records an original setup with several known risks. It should **not be used against production Windows endpoints without additional engineering**.

## Known limitations

1. **Unauthenticated inbound webhook.** The recorded n8n Webhook used \`Authentication: None\` and relied on an IP allowlist. IP allowlisting is not request-level identity verification. Use TLS, signed requests or an authenticated reverse proxy, and strict network policy.
2. **High-privilege SSH account.** The proof of concept added \`n8n-ssh\` to local Administrators to allow \`Remove-LocalUser\`. Use a narrowly constrained, auditable Windows service/response mechanism rather than a broad interactive Administrator credential.
3. **Approval binding.** The flow checked the Gmail approval boolean and Wazuh event fields, but did not cryptographically bind the approval to one authenticated, immutable alert. Protect against forged/replayed incident messages and execution-data substitution.
4. **Sensitive data.** Gmail credentials, SSH secrets, Wazuh API tokens, raw incident payloads, and private host details should never be committed to a public repository.
5. **Destructive action.** Deleting an account is irreversible and might disrupt legitimate activity. In a real environment, favor reversible disable/quarantine, change-control authorization, inventory checks, and rollback plans.
6. **Protected account list.** A hard-coded protected-name list and an Administrator-group check are useful guardrails but do not guarantee that every privileged or business-critical account is excluded.

## Recommendations before production

- Authenticate webhook requests and add anti-replay verification.
- Bind human approval to an immutable incident identifier, original target SID, and authorized operator.
- Restrict which hosts and accounts may be affected.
- Prefer reversible remediation and independent manual review for ambiguous alerts.
- Run commands under least privilege with audit logs.
- Define timeouts, error handling, idempotency, and incident closure behavior.
- Thoroughly test Reject, forged SID, renamed accounts, reused names, missing data, and non-test accounts.
- Do not connect the SSH Delete node to any extra trigger that bypasses approval.

## Responsible use

Run only on systems and disposable accounts for which you have explicit authorization. The successful test proved the lab flow with \`SOARTest07\`; it did not certify production security.
