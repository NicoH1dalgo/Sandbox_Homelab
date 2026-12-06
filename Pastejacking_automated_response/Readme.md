# Pastejacking C2 Detection Lab (Wazuh + Sysmon + AbuseIPDB)
# Currently only detects teh outbound connection to a maliciously rated ip on abuse but the plan is to be able to detect the whole chain from the RUNMRU registry, after the Win + R command has been run
#
# =========== [Work in progress] ===========================

A SOC lab that detects a simulated **ClickFix / pastejacking** attack. When a user pastes a PowerShell command into Run (Win+R) and it connects to an external IP, Wazuh detects the connection, enriches the IP with AbuseIPDB, blocks the IP on the endpoint, and sends a Discord alert.

The attack is **benign**: the command only opens a TCP connection (`Test-NetConnection`). It downloads and runs nothing. Run it only inside the isolated lab.

## Flow

1. **Attack**: the user pastes a disguised PowerShell command into Run. It connects to `<MALICIOUS_IP>` on port 443.
2. **Telemetry**: Sysmon logs Event ID 3 (network connection), and the Wazuh agent forwards it.
3. **Detection (rule 100501, level 13)**: PowerShell connected to an external IP (potential C2).
4. **Enrichment (rule 100510)**: 100501 triggers the `custom-abuseipdb` integration, which looks up the IP and sends the result back into Wazuh.
5. **Confirmation (rule 100511, level 14)**: the AbuseIPDB score is 50 or higher, so the IP is confirmed malicious.
6. **Response**: Active Response (`netsh`) adds a Windows Firewall rule blocking the IP for 10 minutes.
7. **Alerting**: a dashboard monitor sends one grouped Discord message every 5 minutes, with the IP, score, report count, country, domain and host.

MITRE ATT&CK: T1204 (User Execution), T1059.001 (PowerShell), T1071 (Application Layer Protocol / C2).

## Components

| Component | Role |
| --- | --- |
| Wazuh server (manager, indexer, dashboard) `10.0.6.1` | Rules, AbuseIPDB integration, Active Response, Discord monitor |
| Windows 11 VM (`WinAgent`, agent 002) | Victim endpoint: Sysmon + Wazuh agent |
| AbuseIPDB API | IP reputation lookup (free tier: 1,000 checks/day) |
| Discord webhook | Alert channel |

## Configuration

**Windows agent**: `C:\Program Files (x86)\ossec-agent\ossec.conf`
```xml
<localfile>
  <location>Microsoft-Windows-Sysmon/Operational</location>
  <log_format>eventchannel</log_format>
</localfile>
```

**Detection rule**: `/var/ossec/etc/rules/local_rules.xml`
```xml
<rule id="100501" level="13">
  <if_sid>61605, 92101</if_sid>
  <field name="win.eventdata.image" type="pcre2">(?i)(powershell|pwsh)\.exe$</field>
  <field name="win.eventdata.destinationIp" negate="yes" type="pcre2">^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|127\.|169\.254\.|::1|fe80)</field>
  <description>Potential C2: PowerShell connected to external IP $(win.eventdata.destinationIp)</description>
  <mitre><id>T1071</id></mitre>
</rule>
```
`92101` must be in `<if_sid>`. That built-in level-0 rule ("Powershell process communicating over TCP") otherwise catches the event first, and 100501 never runs.

**Enrichment rules**: also in `local_rules.xml`. 100510 (`decoded_as json`, `integration` = `abuseipdb`) and 100511 (`if_sid` 100510, `abuseConfidenceScore` 50–100).

**Integration script**: `/var/ossec/integrations/custom-abuseipdb` (`root:wazuh`, mode 750). It reads `destinationIp`, skips private IPs, queries `/api/v2/check`, and sends the result back to the manager's socket with `srcip` set to the IP.

**Manager `ossec.conf`**: put both blocks just above the very last `</ossec_config>`:
```xml
<integration>
  <name>custom-abuseipdb</name>
  <rule_id>100501</rule_id>
  <api_key>YOUR_ABUSEIPDB_KEY</api_key>
  <alert_format>json</alert_format>
</integration>

<active-response>
  <command>netsh</command>
  <location>local</location>
  <rules_id>100511</rules_id>
  <timeout>600</timeout>
</active-response>
```

Validate and restart after every change:
```bash
/var/ossec/bin/wazuh-analysisd -t
systemctl restart wazuh-manager
```

**Discord monitor**: Alerting, Per query monitor, Extraction query editor on `wazuh-alerts-*`. Filter `rule.id` = `100511`, look back `-5m`, run every 5 minutes, trigger `ctx.results[0].hits.total.value > 0`. The message must be valid JSON (a Discord embed), using `\n` inside strings.

## Running the test

On the Windows VM, use an AbuseIPDB-reported IP that still answers on port 443. Type the command rather than pasting it:
```powershell
powershell -NoProfile -W Hidden -C "Test-NetConnection <MALICIOUS_IP> -Port 443 -InformationLevel Quiet"
```

Verify on the manager:
```bash
grep -E '"id":"(100501|100510|100511)"' /var/ossec/logs/alerts/alerts.json | tail -3
```

Verify the block on Windows:
```powershell
Get-NetFirewallRule -DisplayName "*WAZUH*" | Get-NetFirewallAddressFilter
```

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| No Sysmon EID 3 for the test IP | The destination doesn't answer, so no connection is made. Pick an IP that responds on 443. |
| Event in `archives.json` but no 100501 | Built-in rule 92101 catches it first. Add `92101` to `<if_sid>`. |
| `wazuh-logtest` shows "No decoder matched" | The event was pasted across several lines. Pipe it in as one line (`jq -r '.full_log'`). Logtest uses the `json` decoder, so check `alerts.json` for the real result. |
| Grep for the IP only finds your own commands | The manager logs its own shell. Grep for the rule id instead. |
| No 100510 | Check `/var/ossec/logs/integrations.log`, script permissions, the API key and internet access. |
| Active Response does nothing | `firewall-drop` is Linux-only. Use `netsh` on Windows agents. |
| Discord error 50109 | The message body isn't valid JSON. Use the embed format and `\n`, never real line breaks inside strings. |
| Mustache error on test message | Wrap per-hit fields in `{{#ctx.results.0.hits.hits}} … {{/ctx.results.0.hits.hits}}`. |
| Duplicate Discord messages | Disable other monitors that match (e.g. the YARA monitor, `rule.level > 11`). Keep the schedule equal to the query window. |

## Notes

- The `netsh` rule blocks **inbound** traffic from the IP. Describe it as blocking the IP, not as cutting the outbound connection.
- Keep the AbuseIPDB key and the Discord webhook URL out of reports, screenshots and version control.
