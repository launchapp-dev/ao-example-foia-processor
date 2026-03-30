# FOIA Request Processor — Build Plan

## Overview

A government FOIA (Freedom of Information Act) request processing pipeline that handles public records requests end-to-end: intake, document search, sensitive information redaction, legal exemption review, release package compilation, and compliance deadline tracking.

This example showcases AO managing a complex government compliance process with multi-verdict decision contracts, manual legal approval gates, scheduled deadline monitoring, and command phases for document indexing.

---

## Agents

| Agent | Model | Role |
|---|---|---|
| `intake-clerk` | claude-haiku-4-5 | Fast intake — parses FOIA requests, categorizes by type, assigns tracking number, determines processing track (simple/complex/expedited) |
| `document-searcher` | claude-sonnet-4-6 | Scopes search criteria from request, queries document index, collects responsive records, flags potentially responsive documents |
| `redaction-specialist` | claude-sonnet-4-6 | Reviews responsive documents for sensitive information (PII, deliberative process, law enforcement, national security), applies redactions with exemption codes |
| `legal-reviewer` | claude-opus-4-6 | Senior legal review — evaluates FOIA exemptions (b)(1)-(b)(9), renders release/withhold/partial-release verdicts per document, ensures legal defensibility |
| `release-coordinator` | claude-sonnet-4-6 | Compiles final release package: cover letter, Vaughn index, redacted documents, fee calculation |
| `deadline-tracker` | claude-haiku-4-5 | Monitors compliance deadlines (20 business days standard, 10 days expedited), generates escalation notices for overdue requests |

## MCP Servers

- `filesystem` — read/write request files, document corpus, redacted outputs
- `sequential-thinking` — complex legal exemption analysis, multi-factor redaction decisions

## Phase Pipeline

### Phase 1: `index-documents` (command)
- Runs a bash script to index the document corpus
- Creates/updates a searchable index file from `data/document-corpus/`
- Fast startup phase — no agent needed

### Phase 2: `intake-request` (agent: intake-clerk)
- Reads incoming FOIA request from `data/requests/`
- Extracts: requester info, description of records sought, date range, fee waiver request, expedited processing request
- Assigns tracking number (FOIA-YYYY-NNN)
- Determines processing track: simple (< 10 docs expected), complex (10+ docs or multi-department), expedited (media/safety urgency)
- Calculates statutory deadline (20 business days from receipt, 10 if expedited)
- Writes structured intake to `output/<tracking_id>/intake.json`

### Phase 3: `search-records` (agent: document-searcher)
- Reads intake.json for search scope
- Searches document index for responsive records
- Categorizes each document: clearly responsive, potentially responsive, not responsive
- Documents search methodology for administrative record
- Writes search results to `output/<tracking_id>/search-results.json`

### Phase 4: `redact-documents` (agent: redaction-specialist)
- Reads each responsive document
- Identifies sensitive content categories:
  - (b)(6)/(b)(7)(C): Personal privacy / law enforcement privacy
  - (b)(5): Deliberative process privilege
  - (b)(4): Trade secrets / commercial information
  - (b)(7)(A): Law enforcement investigation
  - Other applicable exemptions
- Applies redactions with specific exemption code citations
- Writes redacted versions and redaction log to `output/<tracking_id>/redacted/`
- Writes redaction summary to `output/<tracking_id>/redaction-log.json`

### Phase 5: `legal-review` (agent: legal-reviewer) — DECISION CONTRACT
- Reviews all redactions for legal sufficiency
- Evaluates each exemption claim against FOIA case law
- Renders per-document verdict:
  - `release` — release in full, no exemptions apply
  - `partial-release` — release with redactions as marked (or modified)
  - `withhold` — withhold entirely under cited exemption(s)
  - `rework` — redactions insufficient or over-broad, send back
- Decision contract required fields: `verdict`, `reasoning`
- Writes legal review to `output/<tracking_id>/legal-review.json`

### Phase 6: `counsel-approval` (manual)
- Legal counsel sign-off before release
- Reviews the legal-review.json and redaction log
- Verdicts: `approve`, `deny`, `rework`
- Manual gate — human decision required

### Phase 7: `compile-release` (agent: release-coordinator)
- Assembles final release package:
  - Cover letter to requester (with determination, fee info, appeal rights)
  - Vaughn index (itemized list of withheld/redacted documents with exemption justifications)
  - All releasable documents (full or redacted)
  - Fee calculation (search time, review time, duplication costs)
- Writes package to `output/<tracking_id>/release-package/`

### Phase 8: `check-deadlines` (agent: deadline-tracker) — used in scheduled workflow
- Scans all open requests in `output/`
- Calculates days remaining against statutory deadline
- Generates escalation notices for:
  - Warning: 5 business days remaining
  - Urgent: 2 business days remaining
  - Overdue: past deadline
- Writes deadline report to `output/deadline-report.json`

## Workflows

### 1. `process-foia` (default) — Full FOIA Processing Pipeline
```
index-documents → intake-request → search-records → redact-documents →
legal-review (decision: rework → redact-documents, withhold/partial-release/release → counsel-approval) →
counsel-approval (manual: rework → redact-documents, approve → compile-release, deny → compile-release) →
compile-release
```

### 2. `expedited-foia` — Expedited Processing
Same phases but skips the command indexing phase (assumes index is current):
```
intake-request → search-records → redact-documents →
legal-review → counsel-approval → compile-release
```

### 3. `deadline-monitor` — Scheduled Deadline Check
```
check-deadlines
```
Runs on schedule: every 8 hours (3x daily) to catch approaching deadlines.

## Decision Routing

### Legal Review (`legal-review`)
| Verdict | Target |
|---|---|
| `release` | `counsel-approval` (advance — implicit) |
| `partial-release` | `counsel-approval` (advance — implicit) |
| `withhold` | `counsel-approval` (advance — implicit) |
| `rework` | `redact-documents` (rework loop, max 3 attempts) |

### Counsel Approval (`counsel-approval`)
| Verdict | Target |
|---|---|
| `approve` | `compile-release` (advance — implicit) |
| `deny` | `compile-release` (generates denial letter instead) |
| `rework` | `redact-documents` (rework loop, max 2 attempts) |

## Directory Structure

```
foia-processor/
├── .ao/workflows/
│   ├── agents.yaml
│   ├── phases.yaml
│   ├── workflows.yaml
│   ├── mcp-servers.yaml
│   └── schedules.yaml
├── data/
│   ├── requests/                    # Incoming FOIA request files
│   │   ├── request-001.json
│   │   └── request-002.json
│   ├── document-corpus/             # Simulated agency document repository
│   │   ├── memo-2024-001.md
│   │   ├── memo-2024-002.md
│   │   ├── email-thread-2024-001.md
│   │   ├── report-2024-001.md
│   │   ├── contract-2024-001.md
│   │   └── personnel-action-2024-001.md
│   └── exemption-guide.json         # FOIA exemption reference (b)(1)-(b)(9)
├── output/                          # Created at runtime
│   └── FOIA-YYYY-NNN/
│       ├── intake.json
│       ├── search-results.json
│       ├── redacted/                # Redacted document copies
│       ├── redaction-log.json
│       ├── legal-review.json
│       ├── counsel-decision.json    # Manual gate output
│       └── release-package/
│           ├── cover-letter.md
│           ├── vaughn-index.json
│           ├── fee-calculation.json
│           └── documents/           # Final releasable documents
├── scripts/
│   └── index-documents.sh           # Document corpus indexing script
├── templates/
│   ├── cover-letter-release.md      # Full/partial release
│   ├── cover-letter-denial.md       # Full denial
│   ├── vaughn-index-template.md     # Vaughn index format
│   └── escalation-notice.md         # Deadline escalation template
├── CLAUDE.md
└── README.md
```

## Sample Data

### Sample FOIA Request (request-001.json)
- Requester: journalist requesting communications about a policy decision
- Date range: Jan 2024 — Jun 2024
- Records sought: all emails, memos, and meeting notes related to "water quality standards"
- Fee waiver requested: yes (media representative)
- Expedited processing: no

### Sample FOIA Request (request-002.json)
- Requester: advocacy organization requesting contract documents
- Date range: 2023-2024
- Records sought: all contracts with vendor "AcmeTech Solutions"
- Fee waiver requested: yes (nonprofit)
- Expedited processing: yes (public health urgency claimed)

### Document Corpus (6 sample documents)
Mix of clearly responsive, partially responsive, and non-responsive documents. Some contain:
- PII (employee SSNs, personal phone numbers) — triggers (b)(6)
- Deliberative draft language — triggers (b)(5)
- Contractor proprietary pricing — triggers (b)(4)
- Clean documents with no exemptions

## Features Demonstrated

| Feature | Where |
|---|---|
| Multi-agent pipeline | 6 agents across 3 model tiers |
| Decision contracts | `legal-review` phase with release/withhold/partial-release/rework verdicts |
| Manual approval gates | `counsel-approval` — human legal counsel sign-off |
| Scheduled workflows | `deadline-monitor` runs every 8 hours |
| Command phases | `index-documents` — bash script for corpus indexing |
| Phase routing (rework) | Legal review can send back to redaction; counsel can send back to redaction |
| Multi-model routing | Haiku (intake/deadlines), Sonnet (search/redact/compile), Opus (legal review) |
| Output contracts | Structured JSON at every phase |

## README Outline

1. What is this? — FOIA processing pipeline built with AO
2. The Problem — manual FOIA processing is slow, error-prone, deadline-sensitive
3. How it works — pipeline diagram, agent roles
4. Decision routing — legal review verdicts, counsel approval gate
5. FOIA Exemptions covered — (b)(1) through (b)(9) reference
6. Running it — ao queue enqueue commands for each workflow
7. Customization — adapting for your agency's document types and exemption policies
8. Scheduled monitoring — deadline tracking setup
