# FOIA Request Processor

An end-to-end Freedom of Information Act (FOIA) request processing pipeline that handles government public records requests from intake through release — with legal exemption analysis, redaction, manual counsel approval, and scheduled deadline compliance monitoring.

---

## The Problem

FOIA processing is slow, error-prone, and legally risky:
- Agencies routinely miss the 20 business-day statutory deadline, triggering automatic litigation rights
- Manual redaction misses sensitive information or over-redacts, both causing legal exposure
- Exemption claims that can't withstand de novo judicial review waste resources in discovery
- Deadline tracking across dozens of concurrent requests is handled manually in spreadsheets

This pipeline automates the repetitive and error-prone parts while keeping humans in the loop where legal judgment is truly required.

---

## Workflow Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                    process-foia workflow                     │
└─────────────────────────────────────────────────────────────┘

  ┌─────────────────┐
  │ index-documents │  (command) bash index script → data/document-index.json
  └────────┬────────┘
           │
  ┌────────▼────────┐
  │ intake-request  │  (haiku) parse request, assign FOIA-YYYY-NNN tracking #
  └────────┬────────┘  determine processing track + statutory deadline
           │
  ┌────────▼────────┐
  │  search-records │  (sonnet) search corpus, categorize responsive docs
  └────────┬────────┘  document search methodology for admin record
           │
  ┌────────▼─────────┐
  │ redact-documents │  (sonnet) apply (b)(1)-(b)(9) exemption redactions
  └────────┬─────────┘  create redacted copies, write redaction log
           │
  ┌────────▼─────────┐        ┌──────────────────┐
  │  legal-review    │─rework─▶  redact-documents │  (loop, max 3x)
  │  [DECISION]      │        └──────────────────┘
  └────────┬─────────┘
     release / partial-release / withhold
           │
  ┌────────▼──────────┐       ┌──────────────────┐
  │ counsel-approval  │─rework─▶ redact-documents │  (loop, max 2x)
  │  [MANUAL GATE]    │       └──────────────────┘
  └────────┬──────────┘
     approve / deny
           │
  ┌────────▼────────┐
  │ compile-release │  (sonnet) cover letter, Vaughn index, fee calc, docs
  └─────────────────┘  → output/<tracking_id>/release-package/

─────────────────────────────────────────────────
  deadline-monitor workflow (every 8 hours)
─────────────────────────────────────────────────

  ┌─────────────────┐
  │ check-deadlines │  (haiku) scan all open requests, calculate business days
  └─────────────────┘  generate WARNING/URGENT/OVERDUE escalation notices
```

---

## Agents

| Agent | Model | Role |
|---|---|---|
| `intake-clerk` | claude-haiku-4-5 | Fast intake: parse requests, assign tracking numbers, determine processing track and deadline |
| `document-searcher` | claude-sonnet-4-6 | Systematic corpus search with legally defensible methodology documentation |
| `redaction-specialist` | claude-sonnet-4-6 | FOIA exemption analysis and targeted redaction with (b)(1)-(b)(9) citations |
| `legal-reviewer` | claude-opus-4-6 | Senior attorney review of exemption claims; renders release/withhold/partial-release/rework verdict |
| `release-coordinator` | claude-sonnet-4-6 | Assembles final package: cover letter, Vaughn index, fee calculation, documents |
| `deadline-tracker` | claude-haiku-4-5 | Scans open requests, calculates business days remaining, generates escalation alerts |

---

## AO Features Demonstrated

| Feature | Where |
|---|---|
| **Decision contracts** | `legal-review` phase — 4-verdict contract (release/partial-release/withhold/rework) |
| **Manual approval gates** | `counsel-approval` — human legal counsel sign-off before any release |
| **Rework loops** | Legal review and counsel can both route back to `redact-documents` (with attempt limits) |
| **Scheduled workflows** | `deadline-monitor` runs every 8 hours via cron |
| **Command phases** | `index-documents` — bash script, no agent overhead |
| **Multi-model routing** | Haiku (intake/deadlines), Sonnet (search/redact/compile), Opus (legal — highest stakes) |
| **Output contracts** | Structured JSON at every phase for downstream agent consumption |
| **Retry policies** | `redact-documents` retries up to 2x on tool errors |

---

## Quick Start

```bash
cd examples/foia-processor
ao daemon start

# Process a FOIA request
ao queue enqueue \
  --title "FOIA Request — Water Quality Standards" \
  --description "Process request-001.json from journalist requesting water quality communications" \
  --workflow-ref process-foia

# Process an expedited request
ao queue enqueue \
  --title "FOIA Expedited — AcmeTech Contracts" \
  --description "Process request-002.json for AcmeTech contract records (expedited)" \
  --workflow-ref expedited-foia

# Check deadline compliance (also runs automatically every 8 hours)
ao workflow run deadline-monitor

# Watch live processing
ao daemon stream --pretty
```

---

## FOIA Exemptions Covered

| Exemption | Name | Common Use |
|---|---|---|
| (b)(1) | Classified Information | National security, defense, foreign policy |
| (b)(2) | Internal Agency Rules | Internal routing codes, personnel practices |
| (b)(3) | Prohibited by Statute | Tax records (IRC §6103), grand jury materials |
| (b)(4) | Trade Secrets | Contractor pricing, proprietary formulas |
| (b)(5) | Deliberative Process | Pre-decisional drafts, staff recommendations, attorney-client |
| (b)(6) | Personal Privacy | SSNs, home addresses, personal phone numbers |
| (b)(7)(A-F) | Law Enforcement | Active investigations, confidential sources |
| (b)(8) | Financial Institution Records | Bank exam reports |
| (b)(9) | Geological Information | Well data |

See `data/exemption-guide.json` for full reference including key case law.

---

## Decision Routing

### Legal Review Verdicts

| Verdict | Action |
|---|---|
| `release` | All exemption claims withdrawn → counsel approval |
| `partial-release` | Some exemptions upheld → counsel approval |
| `withhold` | Full document set withheld → counsel approval |
| `rework` | Specific redaction defects identified → back to `redact-documents` (max 3x) |

### Counsel Approval Verdicts

| Verdict | Action |
|---|---|
| `approve` | Release package approved → compile and send |
| `deny` | Override to full denial → compile denial letter |
| `rework` | Additional review required → back to `redact-documents` (max 2x) |

---

## Directory Structure

```
foia-processor/
├── .ao/workflows/
│   ├── agents.yaml       # 6 agents: intake, search, redact, legal, release, deadline
│   ├── phases.yaml       # 8 phases: index, intake, search, redact, legal, counsel, compile, monitor
│   ├── workflows.yaml    # 3 workflows: process-foia, expedited-foia, deadline-monitor
│   ├── mcp-servers.yaml  # filesystem + sequential-thinking
│   └── schedules.yaml    # deadline-monitor every 8 hours
├── data/
│   ├── requests/         # Incoming FOIA request JSON files
│   ├── document-corpus/  # Agency document repository (6 sample docs)
│   └── exemption-guide.json
├── output/               # Runtime output (created by agents)
│   └── FOIA-YYYY-NNN/    # Per-request output directory
├── scripts/
│   └── index-documents.sh
├── templates/
│   ├── cover-letter-release.md
│   ├── cover-letter-denial.md
│   ├── vaughn-index-template.md
│   └── escalation-notice.md
├── CLAUDE.md
└── README.md
```

---

## Requirements

**No external API keys required** — this example uses only local file operations.

| Requirement | Notes |
|---|---|
| `ao` CLI | AO daemon for running workflows |
| Node.js 18+ | Required for MCP servers |
| `@modelcontextprotocol/server-filesystem` | Installed automatically via npx |
| `@modelcontextprotocol/server-sequential-thinking` | Installed automatically via npx |

---

## Customization

**Adapting for your agency:**
1. Replace `data/document-corpus/` with your actual document repository path
2. Update `scripts/index-documents.sh` to index your file formats (PDF, Word, etc.)
3. Adjust exemption guidance in `data/exemption-guide.json` for your agency's specific statutes
4. Update templates in `templates/` with your agency's letterhead and contact information
5. Adjust the `cron` in `schedules.yaml` to match your office hours and deadline density
