# Production Bash Toolkit — Architecture

```mermaid
flowchart TD
    A[Production Bash Toolkit]

    A --> B[bin]
    A --> C[lib]
    A --> D[tests]
    A --> E[GitHub Actions]

    B --> F[Automation Scripts]
    C --> G[Reusable Functions]
    D --> H[Bats Test Suites]

    F --> G
    H --> G

    E --> I[ShellCheck]
    E --> J[Bats Tests]

    I --> K[Quality Report]
    J --> K
```
