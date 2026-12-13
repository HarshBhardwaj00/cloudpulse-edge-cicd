# ⚡ CloudPulse — Zero-Trust Multi-Environment Edge Release & Observability Platform

![AWS](https://img.shields.io/badge/AWS-S3%20%7C%20CloudFront%20%7C%20IAM%20%7C%20CloudWatch-232F3E?style=for-the-badge&logo=amazon-aws&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-Workspaces%20IaC-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-OIDC%20CI%2FCD-2088FF?style=for-the-badge&logo=github-actions&logoColor=white)
![Security](https://img.shields.io/badge/Security-Zero--Trust%20OAC%20%26%20HSTS-10B981?style=for-the-badge)

**CloudPulse** is a production-grade, multi-environment static edge delivery and release telemetry platform built on AWS. Unlike traditional S3 static website hosting setups that rely on public buckets and hardcoded IAM access keys, CloudPulse enforces a **Zero-Trust architecture** using **CloudFront Origin Access Control (OAC)**, **GitHub OpenID Connect (OIDC)** federation, **Terraform Workspaces (`dev` & `prod`)**, and automated edge cache invalidation.

---

## 🏗️ System Architecture

```mermaid
flowchart LR
    subgraph Developer_Workflow["Developer & Git Flow"]
        Dev["Developer Push"] --> Branch{"Branch?"}
        Branch -- "dev branch" --> GH_Dev["GitHub Actions (DEV)"]
        Branch -- "main branch (PR)" --> GH_Prod["GitHub Actions (PROD)"]
    end

    subgraph Identity["Zero-Trust Auth"]
        GH_Dev & GH_Prod -. "JWT Token (No Static Keys)" .-> OIDC["AWS IAM OIDC Provider"]
        OIDC -- "Temporary STS Credentials" --> IAM_Role["GitHubActions-CloudPulse-Role"]
    end

    subgraph AWS_Cloud["AWS Infrastructure (Provisioned via Terraform Workspaces)"]
        IAM_Role -- "S3 Sync + Metadata Inject" --> S3_Dev[("S3 Private Bucket (DEV)\nap-south-1")]
        IAM_Role -- "S3 Sync + Metadata Inject" --> S3_Prod[("S3 Private Bucket (PROD)\nap-south-1")]

        S3_Dev <-- "SigV4 via OAC" --> CF_Dev["CloudFront CDN (DEV)\nTTL: 60s | Security Headers"]
        S3_Prod <-- "SigV4 via OAC" --> CF_Prod["CloudFront CDN (PROD)\nTTL: 3600s | Security Headers"]

        IAM_Role -- "Cache Invalidation" --> CF_Dev & CF_Prod
        S3_Dev & S3_Prod --> CW["CloudWatch 5xx Alarms"] --> SNS["AWS SNS Email Alerts"]
    end

    CF_Dev & CF_Prod -- "HTTPS / TLS 1.3" --> Users(("End Users / Evaluators"))
```

---

## 🌐 Live Environments

| Environment | Git Branch | CloudFront Edge URL | Cache TTL | UI Theme |
| :--- | :--- | :--- | :--- | :--- |
| **Development / Staging** | `dev` | `https://<YOUR-DEV-CLOUDFRONT-URL>.cloudfront.net` | `60s` (Fast Iteration) | Amber (`#F59E0B`) |
| **Production** | `main` | `https://<YOUR-PROD-CLOUDFRONT-URL>.cloudfront.net` | `3600s` (Edge Optimized) | Emerald (`#10B981`) |

---

## 🛡️ Security & DevSecOps Posture

1. **Keyless CI/CD via GitHub OIDC:** Zero long-lived `AWS_ACCESS_KEY_ID` or `AWS_SECRET_ACCESS_KEY` secrets stored in GitHub. GitHub Actions exchanges a short-lived OIDC JWT token with AWS STS (`sts:AssumeRoleWithWebIdentity`) scoped strictly to `HarshBhardwaj00/cloudpulse-edge-cicd`.
2. **Private S3 Origins (OAC):** Both `dev` and `prod` S3 buckets have **Block All Public Access** enabled and static website hosting disabled. Objects are served exclusively via **CloudFront Origin Access Control (OAC)** signed with `SigV4` and restricted by `AWS:SourceArn` bucket policy conditions.
3. **Edge Security Response Headers:** Every response from CloudFront injects hardened HTTP security headers via a custom `aws_cloudfront_response_headers_policy`:
   * `Strict-Transport-Security` (HSTS with 1-year `max-age`, `includeSubDomains`, `preload`)
   * `X-Content-Type-Options: nosniff`
   * `X-Frame-Options: DENY`
   * `Referrer-Policy: strict-origin-when-cross-origin`
4. **HTTPS Enforcement:** HTTP requests are automatically upgraded via `redirect-to-https`.

---

## ⚙️ Infrastructure as Code (Terraform Workspaces)

All AWS infrastructure is declaratively defined in `/terraform` using isolated state workspaces (`dev` and `prod`):

```text
terraform/
├── providers.tf   # Dual-region AWS providers (us-east-1 Global Edge & ap-south-1 Origin) + default tags
├── variables.tf   # Parameterized project name and SNS alerting ARN
├── main.tf        # S3 private buckets, lifecycle hygiene, OAC, Security Headers, CloudFront, CloudWatch
└── outputs.tf     # Exports Bucket Names, Distribution IDs, and HTTPS Edge URLs
```

### Provisioning Commands
```bash
cd terraform
terraform init

# Provision DEV workspace
terraform workspace new dev
terraform apply -var="sns_topic_arn=<YOUR_SNS_ARN>"

# Provision PROD workspace
terraform workspace new prod
terraform apply -var="sns_topic_arn=<YOUR_SNS_ARN>"
```

---

## 🚀 Automated CI/CD Pipeline (`.github/workflows/deploy.yml`)

1. **Path-Filtered Triggers:** Executes only when changes are pushed to `website/**` or the workflow file on `dev` or `main` branches.
2. **Dynamic Telemetry Injection:** Generates `website/config.js` at build time with the active environment (`DEV`/`PROD`), full Git Commit SHA, UTC deployment timestamp, and build run number.
3. **Cache-Aware S3 Sync:**
   * Static assets (`CSS/JS`) receive `Cache-Control: public, max-age=31536000, immutable`.
   * Entry files (`index.html`, `404.html`, `config.js`) receive `no-cache, no-store, must-revalidate` so new releases reflect immediately.
4. **Automated Edge Invalidation:** Triggers `aws cloudfront create-invalidation` on `/index.html`, `/404.html`, and `/config.js` after every sync.

---

## 📊 Monitoring, Reliability & Cost Hygiene

* **Proactive Alerting:** S3 Request Metrics (`EntireBucket`) feed into a **CloudWatch Metric Alarm** (`5xxErrorRate > 5%`) wired to an **AWS SNS** email subscription.
* **Custom Error Handling:** CloudFront intercepts `404` origin responses and serves a branded dark-mode `/404.html` page.
* **Cost & Storage Guardrails:**
  * AWS Budgets configured with a **$1.00/month** spend threshold alert.
  * S3 Lifecycle policies automatically abort incomplete multipart uploads after `1 day` and expire noncurrent object versions after `7 days`.
  * Consistent resource tagging (`Project=CloudPulse`, `Environment=dev|prod`, `ManagedBy=Terraform`).

---

## 🧹 Teardown / Cleanup

To avoid ongoing charges after evaluation:
```bash
cd terraform
terraform workspace select dev && terraform destroy -auto-approve
terraform workspace select prod && terraform destroy -auto-approve
```
