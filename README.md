# homelab-gitops

[![ci](https://github.com/gabrielstein/homelab-gitops/actions/workflows/ci.yml/badge.svg)](https://github.com/gabrielstein/homelab-gitops/actions/workflows/ci.yml)

A hardened Kubernetes homelab built the way I would build it for a customer: infrastructure as code, GitOps delivery, and security checks at every stage, from the commit to the running pod.

**Stack:** Proxmox · Terraform · Ansible · RKE2 (CIS profile) · Argo CD · Kyverno · Trivy Operator · GitHub Actions · Renovate

> **Status:** work in progress. The code is written and linted, but not yet run end to end on my Proxmox host. Fixes from the first real deployment will land as pull requests.

## Why I built this

**A homelab I can rebuild in one evening.** My lab used to be a set of VMs I had clicked together and half-remembered. Now every node, setting and application is in Git. If I break something, I destroy it and run the pipeline again.

**Learning by doing.** I am preparing for the CKA and CKS exams. Reading about Pod Security Admission, NetworkPolicies, CIS benchmarks or supply-chain security is one thing; having them block my own deployments is how they stick. The table at the end of this page maps each exam topic to the file that covers it.

**Comparing tools on the same code.** In my work with enterprise customers and partners, the question is rarely "do we scan?" but "which scanner, and how does it compare to the one we already have?". Vendor demos run on vendor-picked examples. Here every scanner gets the same Terraform, Ansible and Kubernetes code, writes its findings in the same format (SARIF), and lands side by side in GitHub's Security tab. That makes differences in coverage, noise and false positives visible.

## How it works

A change travels through four stages:

1. **Provision.** Terraform clones VMs on Proxmox from a cloud-init template and writes the Ansible inventory.
2. **Configure.** Ansible hardens the operating system (SSH, swap, time sync), installs RKE2 with its CIS profile, joins the nodes, and installs Argo CD once.
3. **Deliver.** Argo CD watches `gitops/apps` in this repository (app-of-apps pattern) and installs Kyverno, the policies, Trivy Operator and the demo workload. From here on, the cluster only changes when `main` changes.
4. **Guard.** Every pull request runs linters, the open-source scanners and the same Kyverno policies the cluster enforces. In the cluster, Kyverno and Pod Security Admission block what CI missed, and Trivy Operator keeps scanning what is already running.

Day-to-day work is a pull request: change a manifest, let CI scan it, merge, and Argo CD rolls it out. Renovate opens pull requests for new versions of RKE2, Argo CD, Helm charts, images and actions, so updates go through the same checks.

## Architecture

```mermaid
flowchart LR
    dev[Commit / PR] --> ci

    subgraph ci[GitHub Actions]
        lint[Lint<br/>terraform · ansible · kubeconform]
        base[Baseline scanners<br/>Gitleaks · Trivy · Checkov]
        pol[Kyverno CLI<br/>same policies as the cluster]
        vend[Vendor adapters - opt-in<br/>Snyk · Wiz · Prisma Cloud · GitGuardian · SonarQube]
    end

    ci -->|SARIF| sec[GitHub Security tab]
    ci -->|merge to main| git[(Git repo)]

    subgraph lab[Proxmox homelab]
        tf[Terraform<br/>VMs from cloud-init template] --> ans[Ansible<br/>hardening · RKE2 · Argo CD bootstrap]
        ans --> k8s[RKE2 cluster<br/>CIS profile · PSA restricted]
        argo[Argo CD] -->|sync| k8s
        k8s --- kyv[Kyverno admission]
        k8s --- trivy[Trivy Operator<br/>continuous scans]
    end

    git -->|pull| argo
```

## Security in four layers

| Layer | What runs | When |
| --- | --- | --- |
| Before the commit | Gitleaks, terraform fmt, tflint, ansible-lint via pre-commit | Every local commit |
| Pipeline | Gitleaks, Trivy config, Checkov, Kyverno CLI, plus any vendor scanner you switch on | Every pull request, and weekly |
| Admission | Kyverno policies, Pod Security Admission (restricted), RKE2 CIS profile | Every object the API server receives |
| Runtime | Trivy Operator: vulnerabilities, misconfigurations, exposed secrets, CIS and NSA benchmarks | Continuously in the cluster |

The Kyverno policies live once in `gitops/platform/kyverno-policies` and are enforced twice: by the CLI in CI and by the admission controller in the cluster. A pull request that would be rejected at deploy time fails in review instead.

## Bring your own scanner

The pipeline is vendor-neutral. The open-source baseline always runs; commercial tools are adapters you switch on with one repository variable and their API secret. Every scanner writes SARIF into its own category, so the findings of Snyk, Wiz, Prisma Cloud and the baseline can be compared side by side.

See [docs/adding-a-scanner.md](docs/adding-a-scanner.md) for the contract and a copy-paste template.

## Repository layout

```
terraform/         Proxmox VMs (bpg/proxmox) and the generated Ansible inventory
ansible/           Node hardening, RKE2 server/agent, Argo CD bootstrap
gitops/apps/       Argo CD Applications (app of apps)
gitops/platform/   Cluster-wide policies
gitops/workloads/  Workloads, deployed with restricted security contexts and NetworkPolicies
.github/workflows/ CI and the pluggable security scan
docs/              How to extend the pipeline
```

## Quick start

Requirements: a Proxmox VE host with a cloud-init template (Ubuntu 24.04 or openSUSE Leap 15.6), an API token, Terraform ≥ 1.6, Ansible ≥ 2.16.

1. **Fork and point the repo at your fork.** Replace `gabrielstein` with your GitHub user in `ansible/group_vars/rke2.yml` and `gitops/apps/*.yaml`.
2. **Create the VMs.**
   ```bash
   export PROXMOX_VE_ENDPOINT="https://pve.lab.local:8006/"
   export PROXMOX_VE_API_TOKEN="terraform@pve!homelab=<secret>"
   cd terraform
   cp terraform.tfvars.example terraform.tfvars   # adjust IPs and sizes
   terraform init && terraform apply
   ```
   Terraform writes `ansible/inventory.ini`.
3. **Configure the cluster.**
   ```bash
   cd ../ansible
   cp group_vars/vault.yml.example group_vars/vault.yml
   # set vault_rke2_token (openssl rand -hex 32), then:
   ansible-vault encrypt group_vars/vault.yml
   ansible-playbook playbooks/site.yml --ask-vault-pass
   ```
4. **Hand over to GitOps.** The last play installs Argo CD and the root application. From now on every change goes through a pull request.
   ```bash
   export KUBECONFIG=$PWD/kubeconfig-rke2-cp-01.yaml   # change the server address to the node IP
   kubectl -n argocd get applications
   ```

## Design decisions

- **RKE2 with the CIS profile.** Hardened defaults (etcd user, kernel parameters, Pod Security Admission restricted, secrets encryption) instead of hardening by hand afterwards.
- **One documented exception.** `trivy-system` runs with the `privileged` Pod Security level because the node collector needs host access for the CIS node checks. Every other namespace stays `restricted`.
- **Default-deny networking.** Workloads start with a deny-all NetworkPolicy and open only the ports they need.
- **Pinned everything.** RKE2, Argo CD, Helm charts, images and CLI tools are pinned. Renovate proposes updates as pull requests, and rewrites GitHub Actions to commit SHAs: tags can be moved, as the March 2026 trivy-action incident showed.
- **Ansible bootstraps, Argo CD owns.** Ansible installs Argo CD once; after that, the cluster state comes only from Git.

## CKA / CKS topics covered

| Topic | Where |
| --- | --- |
| Cluster installation and upgrades | `ansible/roles/rke2_*`, pinned `rke2_version` |
| CIS benchmark, kernel hardening | RKE2 `profile: cis`, Trivy Operator compliance reports |
| Pod Security Standards | PSA restricted, Kyverno policies, podinfo security context |
| Network policies | `gitops/workloads/podinfo/networkpolicy.yaml` |
| Supply chain security | Image tag policy, SHA-pinned actions, IaC and secret scanning |
| Runtime vulnerability scanning | Trivy Operator |
| Secrets at rest | `secrets-encryption: true` in RKE2 |

## Roadmap

- [ ] Falco or Tetragon for runtime threat detection
- [ ] Sign images with cosign and verify signatures with a Kyverno `verifyImages` rule
- [ ] External Secrets Operator with a vault backend
- [ ] Rancher for multi-cluster management
- [ ] OpenTelemetry Collector feeding Prometheus and Grafana

## License

MIT
