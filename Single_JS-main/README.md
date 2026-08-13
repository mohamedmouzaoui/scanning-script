# Single_JS

**Author:** Mo.Life 

A lightweight Bash utility for performing static reconnaissance against a single JavaScript file served over HTTP(S). It is designed for use during the reconnaissance phase of an authorized web application security assessment or bug bounty engagement, where analysts frequently need to triage client-side JavaScript for hardcoded secrets, internal API endpoints, and third-party data flows.

---

## Overview

Modern web applications ship a large amount of business logic to the client. Because JavaScript bundles are frequently minified rather than encrypted, they can — intentionally or not — expose:

- Hardcoded credentials, API keys, and tokens
- Internal or undocumented API endpoints
- Cloud infrastructure identifiers (AWS/Azure/GCP)
- References to third-party services and data-sharing relationships

`single_JS.sh` automates the collection and triage of this information for **one** JavaScript URL at a time, producing structured, greppable output suitable for inclusion in an assessment report or for further pipeline processing.

---

## Methodology

The script follows a four-stage static analysis workflow:

| Stage | Technique | Purpose |
|---|---|---|
| 1. Acquisition | `curl` retrieval of the target `.js` resource | Obtain the raw artifact for offline analysis |
| 2. Normalization | Beautification via `js-beautify` or `prettier` (with graceful fallback to raw source) | Improve line-level pattern-matching accuracy against minified code |
| 3. Keyword Analysis | Case-insensitive fixed-string grep across a configurable term list | Surface likely secrets, credentials, and configuration artifacts |
| 4. Endpoint & Secret Extraction | `LinkFinder` for endpoint discovery; `gitleaks` for regex-based secret detection | Enumerate API surface and flag high-confidence credential leaks |

This layered approach mirrors standard client-side reconnaissance practice: broad keyword triage first (high recall, manual review required), followed by tool-assisted extraction with more precise signatures (endpoints, secret patterns).

---

## Prerequisites

| Dependency | Required | Notes |
|---|---|---|
| `bash`, `curl`, `awk`, `grep`, `sort` | Yes | Standard on most Linux distributions |
| `js-beautify` or `prettier` | Optional | Improves readability of minified input; script falls back to raw source if neither is present |
| [`LinkFinder`](https://github.com/GerbenJavado/LinkFinder) | Yes | Expected at `~/Desktop/tools/LinkFinder/linkfinder.py`; adjust the path in the script if installed elsewhere |
| [`gitleaks`](https://github.com/gitleaks/gitleaks) | Yes | Used with a custom rules file expected at `/root/Desktop/tools/secrets-patterns-db/gitleaks-config.toml` |
| `jq` | Yes | Used to reformat `gitleaks` JSON output |

Adjust the hardcoded tool paths in the script to match your local environment before first use.

---

## Usage

```bash
chmod +x single_JS.sh
./single_JS.sh <url>
```

**Example:**

```bash
./single_JS.sh https://example.com/static/app.min.js
```

### Custom keyword list

By default, the script uses a built-in list of high-signal terms (`key`, `token`, `secret`, `aws`, `firebase`, `bearer`, etc.). To supply your own wordlist instead, place a file named `js_terms.txt` in the working directory (one term per line) before running the script.

---

## Output

All output files are written to the current working directory and are **appended to**, not overwritten, so the script can be run repeatedly against multiple URLs to build a consolidated dataset.

| File | Description |
|---|---|
| `keyword_hits.txt` | Line-numbered, ANSI-highlighted matches for each configured keyword |
| `js_endpoints.txt` | Endpoints resolved to the same host as the target JS file (relative paths normalized to absolute) |
| `urls_of_third-party.txt` | Endpoints pointing to hosts other than the target, sorted by host |
| `common-regex-secrets.json` | Structured `gitleaks` findings (`Description`, `Match`, `Secret`) per scanned URL |

Temporary working files (raw and beautified JS) are removed automatically at the end of execution.

---

## Limitations

- **Single-target scope by design.** This script intentionally does not crawl archived or historical versions of a JS file (e.g., via the Wayback Machine); it is meant to complement, not replace, a broader archive-enumeration workflow.
- **Static analysis only.** No code execution or dynamic instrumentation is performed; obfuscated or runtime-constructed strings (e.g., dynamically concatenated secrets) will not be detected.
- **False positives are expected.** Keyword-based triage is intentionally broad; all `keyword_hits.txt` matches require manual analyst review before being treated as findings.

---

## Legal & Ethical Use

This tool is intended strictly for use against systems you own or are explicitly authorized to test (e.g., under a signed engagement scope, bug bounty program terms, or CTF ruleset). Running this script against systems without authorization may violate the Computer Fraud and Abuse Act (CFAA) or equivalent legislation in your jurisdiction. The author assumes no liability for misuse.

---

## Credits

Developed and maintained by **Mo.Life**.
Integrates [`LinkFinder`](https://github.com/GerbenJavado/LinkFinder) by Gerben Javado and [`gitleaks`](https://github.com/gitleaks/gitleaks) by the Gitleaks project.
