# FOIA Request Processor — Agent Context

## What This Project Does

This is a government FOIA (Freedom of Information Act) compliance pipeline. It processes
public records requests end-to-end: intake, document search, exemption redaction, legal
review, manual counsel approval, release package compilation, and deadline monitoring.

The pipeline must be legally defensible. Every decision — what to search, what to redact,
which exemptions to apply — creates part of an administrative record that can be reviewed
de novo by a federal district court.

## Critical Legal Context

**The agency's obligations under 5 U.S.C. § 552:**
- Must respond within 20 business days (10 for expedited)
- Must release all reasonably segregable non-exempt portions of documents
- Bears the burden of proof to justify every exemption claim
- Cannot withhold under (b)(5) if the document reflects a FINAL decision (only predecisional)
- Must apply the "foreseeable harm" standard (FOIA Improvement Act of 2016) — can only withhold
  if disclosure would reasonably be expected to harm an exemption-protected interest

**Common errors that create litigation exposure:**
1. Over-redaction: redacting facts, final decisions, or non-deliberative content under (b)(5)
2. Under-redaction: missing SSNs, personal phone numbers, or home addresses under (b)(6)
3. Inadequate search: not searching all likely locations — most common basis for FOIA lawsuits
4. Deadline violations: missing the 20-day deadline removes exhaustion requirement for requesters

## Directory Layout

```
data/requests/           — Incoming FOIA request files (JSON)
data/document-corpus/    — Agency document repository (Markdown docs)
data/document-index.json — Built by index-documents phase (command)
data/exemption-guide.json — (b)(1)-(b)(9) reference with case law

output/FOIA-YYYY-NNN/              — Per-request runtime output
  intake.json                       — intake-clerk output
  search-results.json               — document-searcher output
  redacted/                         — redaction-specialist output (redacted doc copies)
  redaction-log.json                — redaction-specialist output (exemption log)
  legal-review.json                 — legal-reviewer output (decision + reasoning)
  counsel-decision.json             — manual gate output
  release-package/                  — release-coordinator output
    cover-letter.md
    vaughn-index.json
    fee-calculation.json
    documents/                      — Final releasable documents

output/deadline-report.json        — deadline-tracker output (overwritten each run)
```

## Workflow Decision Points

### Legal Review (`legal-review` phase)
The `legal-reviewer` agent renders a **decision contract** with one of four verdicts:
- `release` — all exemptions withdrawn, release in full
- `partial-release` — some exemptions upheld, release with redactions
- `withhold` — full withholding under valid exemption(s)
- `rework` — specific legal defects documented, return to `redact-documents`

The `rework` path loops back to `redact-documents` with a max of 3 attempts.

### Counsel Approval (`counsel-approval` phase)
A **manual gate** requiring human legal counsel sign-off. Verdicts:
- `approve` — proceed to compile-release
- `deny` — proceed to compile-release (coordinator generates denial letter)
- `rework` — return to `redact-documents` with max 2 attempts

## Agent Models and Why

- **claude-haiku-4-5** for intake-clerk and deadline-tracker: These are fast, structured tasks
  with clear rules. Haiku is cost-effective and fast enough for intake classification and
  arithmetic deadline calculations.

- **claude-sonnet-4-6** for document-searcher, redaction-specialist, release-coordinator:
  These require nuanced judgment (what's responsive? what's exempt?) but are well-defined
  enough that Sonnet's capability is sufficient.

- **claude-opus-4-6** for legal-reviewer: This is the highest-stakes decision in the pipeline.
  The legal reviewer must evaluate exemption claims against case law, identify litigation risks,
  and produce reasoning that could be read by a federal judge. Opus is used here intentionally.

## Sample Data

- `data/requests/request-001.json`: Journalist requesting water quality standards communications
- `data/requests/request-002.json`: Nonprofit requesting AcmeTech Solutions contracts (expedited)
- `data/document-corpus/memo-2024-001.md`: Predecisional staff memo — contains (b)(5) material
- `data/document-corpus/memo-2024-002.md`: Final implementation guidance — no exemptions
- `data/document-corpus/email-thread-2024-001.md`: OMB communications + personal phone number
- `data/document-corpus/report-2024-001.md`: Published ORD technical report — no exemptions
- `data/document-corpus/contract-2024-001.md`: AcmeTech contract with (b)(4) pricing
- `data/document-corpus/personnel-action-2024-001.md`: SF-50 with (b)(6) personal information

## Output Format Standards

All agent outputs must be valid JSON files. The output paths are hardcoded in phase directives
and must match exactly for downstream agents to find them.

The `release-package/` output is the final deliverable — a complete mailing-ready package
formatted for the requester with proper legal citations and appeal rights notice.
