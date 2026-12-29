# ⚡ CloudPulse — Multi-Environment Edge Release & Observability Platform

![AWS](https://img.shields.io/badge/AWS-S3%20%7C%20IAM%20%7C%20CloudWatch%20%7C%20SNS-232F3E?style=for-the-badge&logo=amazon-aws&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-Workspaces%20IaC-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-OIDC%20CI%2FCD-2088FF?style=for-the-badge&logo=github-actions&logoColor=white)
![Security](https://img.shields.io/badge/Auth-Keyless%20GitHub%20OIDC-10B981?style=for-the-badge)

**CloudPulse** is a production-grade, multi-environment static web delivery and release telemetry platform built on AWS (`ap-south-1`, Mumbai). It eliminates static IAM access keys by combining **GitHub OpenID Connect (OIDC)** federation, **Terraform Workspaces (`dev` & `prod`)**, **least-privilege S3 Static Website Hosting**, **cache-aware CI/CD asset syncing**, and **CloudWatch + SNS (`CloudPulse-Alerts`) observability**.

> [!NOTE]
> **Architectural Note (Plan B Active Deployment):** Because this new AWS account is currently under an AWS CloudFront verification restriction (`403 AccessDenied`), CloudPulse actively runs on **AWS S3 Static Website Hosting (`ap-south-1`)** with **S3 Versioning enabled**, a **public read-only `s3:GetObject` bucket policy**, lifecycle rules, and CloudWatch 5xx alerting. The Terraform IaC and GitHub Actions CI/CD pipelines remain modular so the architecture can perform a drop-in upgrade to CloudFront + Origin Access Control (OAC) once CloudFront access is cleared.

---

## 🌐 Live Environments

| Environment | Git Branch | S3 Bucket (`ap-south-1`) | Live Endpoint URL | UI Theme |
| :--- | :--- | :--- | :--- | :--- |
| **Development / Staging** | `dev` | `cloudpulse-edge-dev-838e4e2e` | [http://cloudpulse-edge-dev-838e4e2e.s3-website.ap-south-1.amazonaws.com](http://cloudpulse-edge-dev-838e4e2e.s3-website.ap-south-1.amazonaws.com) | Amber (`#F59E0B`) |
| **Production** | `main` | `cloudpulse-edge-prod-38659e0d` | [http://cloudpulse-edge-prod-38659e0d.s3-website.ap-south-1.amazonaws.com](http://cloudpulse-edge-prod-38659e0d.s3-website.ap-south-1.amazonaws.com) | Emerald (`#10B981`) |

> Note: These endpoints use **`http://`** (not `https://`) because AWS S3 Static Website Hosting serves HTTP only.

**HTTPS S3 REST Endpoints (Mobile-Friendly):**
- **DEV (HTTPS):** [https://cloudpulse-edge-dev-838e4e2e.s3.ap-south-1.amazonaws.com/index.html](https://cloudpulse-edge-dev-838e4e2e.s3.ap-south-1.amazonaws.com/index.html)
- **PROD (HTTPS):** [https://cloudpulse-edge-prod-38659e0d.s3.ap-south-1.amazonaws.com/index.html](https://cloudpulse-edge-prod-38659e0d.s3.ap-south-1.amazonaws.com/index.html)

> Note: S3 REST HTTPS URLs require `/index.html` and do not serve the custom `404.html` error page (use the `http://` S3 website URLs above for full static website routing).

---

## 🏗️ System Architecture (Active Plan B)

```mermaid
flowchart LR
    subgraph Developer_Workflow["Developer & Git Flow"]
        Dev["Developer Push"] --> Branch{"Branch?"}
        Branch -- "dev branch" --> GH_Dev["GitHub Actions (DEV)"]
        Branch -- "main branch" --> GH_Prod["GitHub Actions (PROD)"]
    end

    subgraph Identity["Keyless OIDC Authentication"]
        GH_Dev & GH_Prod -. "OIDC JWT (No Static Keys)" .-> OIDC["AWS IAM OIDC Provider\n(token.actions.githubusercontent.com)"]
        OIDC -- "Temporary STS Credentials" --> IAM_Role["GitHubActions-CloudPulse-Role"]
    end

    subgraph AWS_Cloud["AWS ap-south-1 (Provisioned via Terraform Workspaces)"]
        IAM_Role -- "S3 Sync + config.js Inject" --> S3_Dev[("S3 Static Website (DEV)\ncloudpulse-edge-dev-838e4e2e")]
        IAM_Role -- "S3 Sync + config.js Inject" --> S3_Prod[("S3 Static Website (PROD)\ncloudpulse-edge-prod-38659e0d")]

        S3_Dev & S3_Prod --> CW["CloudWatch 5xxErrors Alarm\n(>= 1 error in 5m)"] --> SNS["AWS SNS Topic\n(CloudPulse-Alerts)"]
    end

    S3_Dev -- "HTTP (s3:GetObject Only)" --> Users(("End Users / Evaluators"))
    S3_Prod -- "HTTP (s3:GetObject Only)" --> Users
```

---

## 🛡️ Security & DevSecOps Posture

1. **Keyless CI/CD via GitHub OIDC:** Zero long-lived `AWS_ACCESS_KEY_ID` or `AWS_SECRET_ACCESS_KEY` secrets stored in GitHub. GitHub Actions exchanges a short-lived OIDC JWT token with AWS STS (`sts:AssumeRoleWithWebIdentity`) scoped to `HarshBhardwaj00/cloudpulse-edge-cicd`.
2. **Least-Privilege S3 Bucket Policies:** Both `dev` and `prod` buckets enforce `block_public_acls = true` and `ignore_public_acls = true`, with a bucket policy granting **only** `s3:GetObject` read access for static website delivery (`index.html` and custom `404.html` error document).
3. **S3 Versioning & Lifecycle Hygiene:** Bucket versioning is enabled on both environments alongside automated lifecycle rules that abort incomplete multipart uploads after `1 day` and expire noncurrent object versions after `7 days`.
4. **CloudFront OAC Upgrade Path Ready:** The CloudFront OAC (SigV4 private origin access) and custom Security Response Headers design (`HSTS`, `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`) is documented and ready for seamless cutover once AWS CloudFront verification completes.

---

## ⚙️ Infrastructure as Code (Terraform Workspaces)

All active AWS infrastructure is declaratively defined in `/terraform` using isolated Terraform workspaces (`dev` and `prod`):

```text
terraform/
├── providers.tf   # Dual-region AWS providers (us-east-1 & ap-south-1 Mumbai alias) + default tags
├── variables.tf   # Parameterized project_name and sns_topic_arn (CloudPulse-Alerts)
├── main.tf        # S3 website buckets, versioning, lifecycle rules, least-privilege policy, CloudWatch 5xx alarms
└── outputs.tf     # Exports active environment, s3_bucket_name, and live_website_url
```

### Provisioning Commands
```bash
cd terraform
terraform init

# Provision DEV workspace
terraform workspace new dev
terraform apply -var="sns_topic_arn=<YOUR_CLOUDPULSE_ALERTS_SNS_ARN>"

# Provision PROD workspace
terraform workspace new prod
terraform apply -var="sns_topic_arn=<YOUR_CLOUDPULSE_ALERTS_SNS_ARN>"
```

---

## 🚀 Automated CI/CD Pipeline (`.github/workflows/deploy.yml`)

1. **Zero Static AWS Keys (OIDC Federation):** Authenticates via GitHub Actions OIDC (`id-token: write`) assuming IAM role `GitHubActions-CloudPulse-Role` in `ap-south-1`.
2. **Multi-Environment Deploy & Path Filters:** Automatically deploys to `DEV` (on `dev` branch) and `PROD` (on `main` branch) for changes under `website/**`, `terraform/**`, or `.github/workflows/deploy.yml` (plus manual `workflow_dispatch`).
3. **Dynamic Telemetry Injection:** Generates `website/config.js` at build time with the active environment (`DEV`/`PROD`), full Git Commit SHA, short SHA, UTC deployment timestamp, region (`ap-south-1 (Mumbai)`), and build run number.
4. **Cache-Aware S3 Sync:**
   * Static assets (`styles.css`, `app.js`, etc.) are synced with `Cache-Control: public, max-age=31536000, immutable`.
   * Entry & runtime config files (`index.html`, `404.html`, `config.js`) are uploaded with `Cache-Control: no-cache, no-store, must-revalidate` so new releases reflect immediately.
5. **Post-Deploy Smoke Test & Auto-Rollback:** Captures previous `index.html` and `config.js` S3 `VersionId`s before syncing, verifies HTTP `200` and the deployed commit SHA on `config.js` after a 5-second wait, and automatically restores previous S3 object versions (`if: failure()`) if the smoke test fails.
6. **Deployment Summary:** Publishes environment metadata, bucket name, rollback details (if triggered), and the live S3 website URL directly to `$GITHUB_STEP_SUMMARY`.

### 🔒 DevSecOps Gates & Manual Rollback
* **Security & IaC Compliance (`.github/workflows/security.yml`):** Runs on every `push` and `pull_request` to `dev` and `main` with three automated gates:
  * **Terraform Lint & Validation:** `terraform fmt -check -recursive`, `terraform init -backend=false`, and `terraform validate`.
  * **IaC Security Scanning:** `tfsec` (`aquasecurity/tfsec-action@v1.0.3`, `soft_fail: true`) scanning `terraform/`.
  * **Secret Scanning:** `gitleaks` (`gitleaks/gitleaks-action@v2`, full history `fetch-depth: 0`) confirming no leaked keys or `.env` files.
* **Manual Rollback (`.github/workflows/rollback.yml` — *CloudPulse Manual S3 Rollback*):** One-click `workflow_dispatch` workflow targeting `DEV` or `PROD` for any `object_key` (default `index.html`), restoring either a chosen `version_id` or automatically selecting the second-most-recent S3 version, followed by an HTTP `200` verification and job summary.

---

## 📊 Monitoring, Reliability & Cost Hygiene

* **Proactive 5xx Alerting:** S3 Request Metrics (`EntireBucket`) feed into a **CloudWatch Metric Alarm** (`5xxErrors >= 1` over a 5-minute period) wired to the **`CloudPulse-Alerts`** AWS SNS topic for email notifications.
* **Custom Error Handling:** S3 Static Website Hosting routes missing paths to the matching dark-mode `404.html` error page.
* **Cost & Resource Hygiene:**
  * S3 Lifecycle policies abort incomplete multipart uploads after `1 day` and expire noncurrent object versions after `7 days`.
  * Consistent default tagging via Terraform (`Project=CloudPulse`, `Environment=dev|prod`, `ManagedBy=Terraform`).

---

## 🧹 Teardown / Cleanup

To avoid ongoing charges after evaluation:
```bash
cd terraform
terraform workspace select dev && terraform destroy -auto-approve
terraform workspace select prod && terraform destroy -auto-approve
```
