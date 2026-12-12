# Adding a security scanner

The pipeline in `.github/workflows/security-scan.yml` is built so that any scanner on the market can be plugged in without touching the others. Customers rarely run one tool; this layout lets you run several side by side and compare their findings in one place.

## The contract

Every scanner job follows four rules:

1. **Own job.** A failing or slow vendor never blocks another scanner.
2. **Opt-in switch.** The job runs only when the repository variable `ENABLE_<VENDOR>` is `true`. Secrets stay in GitHub secrets, never in the repo.
3. **SARIF out.** The job writes its findings as SARIF, the common format GitHub, Azure DevOps and most security platforms read.
4. **Own category.** The upload uses a unique `category`, so findings from each vendor appear side by side under *Security → Code scanning* and can be filtered per tool.

## Template

Copy this block into `security-scan.yml` and fill in the vendor's CLI or action:

```yaml
  acme-scanner:
    name: Vendor - Acme
    if: vars.ENABLE_ACME == 'true'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
      - name: Scan
        continue-on-error: true   # the baseline jobs gate the build; vendors report
        env:
          ACME_TOKEN: ${{ secrets.ACME_TOKEN }}
        run: acme iac scan --path . --format sarif --output acme.sarif
      - uses: github/codeql-action/upload-sarif@v3
        if: always() && hashFiles('acme.sarif') != ''
        with:
          sarif_file: acme.sarif
          category: acme
```

Then:

1. Add the secret under *Settings → Secrets and variables → Actions → Secrets*.
2. Add the variable `ENABLE_ACME=true` under *Variables*.
3. Open a pull request and compare the new tool's alerts with the baseline.

## Adapters already wired in

| Vendor | Category | Switch | Secrets / variables |
| --- | --- | --- | --- |
| Snyk IaC | `snyk-iac` | `ENABLE_SNYK` | `SNYK_TOKEN` |
| Prisma Cloud (Palo Alto) | `prisma-cloud` | `ENABLE_PRISMA_CLOUD` | `PRISMA_ACCESS_KEY_ID`, `PRISMA_SECRET_KEY`, var `PRISMA_API_URL` |
| Wiz CLI | `wiz-iac` | `ENABLE_WIZ` | `WIZ_CLIENT_ID`, `WIZ_CLIENT_SECRET` |
| GitGuardian | (job log, PR check) | `ENABLE_GITGUARDIAN` | `GITGUARDIAN_API_KEY` |
| SonarQube / SonarQube Cloud | (Sonar dashboard) | `ENABLE_SONARQUBE` | `SONAR_TOKEN`, var `SONAR_HOST_URL` |

Candidates that fit the same template: Checkmarx KICS, Sysdig Secure, CrowdStrike Falcon Cloud Security, Aqua, Orca, Tenable, Qualys.

## Gate or report?

- The **open-source baseline** (Gitleaks, Trivy, Checkov) decides whether a build passes. Its threshold is the variable `SECURITY_FAIL_ON` (default `CRITICAL,HIGH`).
- **Vendor adapters** report but do not fail the build (`continue-on-error: true`). Once a vendor becomes the tool of record, remove that line so it gates too.

## The same rules at runtime

CI is only half of it. The Kyverno policies in `gitops/platform/kyverno-policies` are applied twice: by the Kyverno CLI in CI, and by the Kyverno admission controller in the cluster. Trivy Operator keeps scanning running workloads, because new CVEs appear after deployment.
