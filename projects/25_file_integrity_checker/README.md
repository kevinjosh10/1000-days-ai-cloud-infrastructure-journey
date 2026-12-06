# 25_file_integrity_checker — SHA-256 File Integrity Monitoring (FIM)

**Journey:** Day 281 / 1000 | **Track:** Mastering Shell Scripting (Day 25 / 30 — Week 12)  
**Core Script:** [`25_file_integrity_checker.sh`](./25_file_integrity_checker.sh)

## Features

- **Baseline Initialization (`--init`):** Computes SHA-256 hashes for all paths in `config/critical_files.txt`, writes atomically via `mv`, and secures `baselines/baseline.sha256` with `chmod 600`. Refuses accidental overwrites unless `--force` is passed.
- **Integrity Verification (`--check`):** Detects **MODIFIED**, **MISSING**, **NEW_FILE**, and **SYMLINK_DETECTED** anomalies, validates baseline format against corruption, and appends timestamped UTC reports to `reports/integrity_report.log`.

## Usage

```bash
./25_file_integrity_checker.sh --init
./25_file_integrity_checker.sh --check
```
