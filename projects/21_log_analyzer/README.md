# 21_log_analyzer — End-to-End Streaming Log Analytics Engine

**Journey:** Day 277 / 1000 | **Track:** Mastering Shell Scripting (Day 21 / 30 — Week 11 Consolidation)  
**Core Script:** [`21_log_analyzer.sh`](./21_log_analyzer.sh)

## Overview

`21_log_analyzer.sh` unifies `gawk` (`FPAT` structured parsing), `grep`, `sed`, `sort`, `uniq`, `cut`, and `tr` into a streaming log analytics utility for Nginx and Apache access logs (including `.gz` rotated logs). Rather than loading logs into shell arrays or variables, every stage processes streams sequentially in bounded memory.

## Features

- **Format Auto-Detection (`gawk FPAT`):** Parses both custom Nginx `performance` logs (`IP [timestamp] "REQ" STATUS BYTES LATENCY`) and standard combined access logs (`IP - user [timestamp] "REQ" STATUS BYTES ...`).
- **HTTP Status Distribution:** Counts `2xx`, `3xx`, `4xx`, `5xx`, combined error rate percentage, and malformed lines.
- **Traffic & Endpoint Ranking:** Extracts Top 10 requesting IP addresses, Top 10 requested URLs, and `404` missing endpoints.
- **Latency Percentiles:** Calculates sample count, average, maximum, **p50**, **p95**, and **p99** response times using external `sort -n` and nearest-rank indexing.
- **Peak Traffic Windows:** Aggregates request counts by hour-of-day.
- **Dual Reporting:** Emits both plaintext (`reports/summary.txt`) and XSS-escaped HTML (`reports/report.html`).

## Project Layout

```text
projects/21_log_analyzer/
├── 21_log_analyzer.sh
├── access.log
├── README.md
└── reports/
    ├── summary.txt
    └── report.html
```

## Usage

```bash
chmod +x 21_log_analyzer.sh
./21_log_analyzer.sh access.log reports
```

## Production Notes

- For geographic attribution, pair the top IP list with a local MaxMind database (`mmdblookup --file GeoLite2-City.mmdb --ip <IP>`).
- For sub-hour incident triage, slice timestamps to 5-minute buckets instead of hourly buckets.
- Always escape untrusted log fields (handled via `html_escape()`) before publishing HTML reports.
