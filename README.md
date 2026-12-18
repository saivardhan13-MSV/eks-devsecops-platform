# End-to-End DevSecOps on AWS EKS with Terraform, GitHub Actions and Argo CD

![AWS](https://img.shields.io/badge/AWS-232F3E?logo=amazonwebservices&logoColor=white)
![Amazon EKS](https://img.shields.io/badge/Amazon%20EKS-FF9900?logo=amazoneks&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-7B42BC?logo=terraform&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?logo=kubernetes&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)
![Argo CD](https://img.shields.io/badge/Argo%20CD-EF7B4D?logo=argo&logoColor=white)
![SonarCloud](https://img.shields.io/badge/SonarCloud-F3702A?logo=sonarcloud&logoColor=white)
![Trivy](https://img.shields.io/badge/Trivy-1904DA?logo=aqua&logoColor=white)
![Checkov](https://img.shields.io/badge/Checkov-4B32C3)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?logo=grafana&logoColor=white)

## 📖 Overview

A complete, production-style delivery platform for a small Python service:

- **Infrastructure as Code**: Terraform builds an AWS VPC and an EKS cluster, with remote state in S3, a GitHub OIDC role (no AWS keys stored anywhere) and a cost alert.
- **CI with security gates**: every change is linted, unit-tested, checked by SonarCloud, scanned by Trivy (code and image) and only then pushed to Amazon ECR. Terraform is checked by tflint and Checkov, and every PR gets a `terraform plan` comment.
- **GitOps CD**: CI commits the new image tag to Git; **Argo CD** notices and rolls it out to EKS. Rollback = `git revert`.
- **Observability**: Prometheus scrapes the app's `/metrics`; a Grafana dashboard shows traffic, pods, CPU and memory. An HPA scales the app on CPU.
- **Cost control**: the cluster is built on demand with `make up` and destroyed with `make down`. Only a near-free bootstrap layer stays up.

## 🎥 Video Walkthrough

_Link added after the recorded run._

## 🏗 Architecture & Pipeline Flow

```mermaid
flowchart LR
    dev([Developer]) -->|git push| gh[(GitHub repo)]

    subgraph CI["GitHub Actions (CI)"]
        direction TB
        t[1 - Lint + unit tests] --> s[2 - SonarCloud quality gate]
        t --> f[3 - Trivy filesystem scan]
        s --> b[4 - Docker build + Trivy image scan]
        f --> b
        b --> p[Push image to Amazon ECR]
        p --> u[5 - Commit new image tag to k8s/]
    end

    gh --> CI
    u -->|GitOps commit| gh

    subgraph AWS["AWS (us-east-1)"]
        ecr[(Amazon ECR)]
        subgraph VPC["VPC - public + private subnets"]
            alb[Application Load Balancer]
            subgraph EKS["Amazon EKS"]
                argo[Argo CD]
                app[App pods + HPA]
                mon[Prometheus + Grafana]
            end
        end
    end

    p --> ecr
    argo -->|watches k8s/| gh
    argo -->|deploys| app
    ecr -->|image pull| app
    alb --> app
    mon -->|scrapes /metrics| app
    user([User]) --> alb
```

### Repository layout

```
app/                    Python FastAPI service, tests, Dockerfile (non-root, multi-stage)
terraform/bootstrap/    One-time: S3 state bucket, GitHub OIDC role, ECR repo, $20 budget alert
terraform/main/         On-demand: VPC + EKS + Load Balancer Controller IAM (Pod Identity)
k8s/                    Deployment, Service, Ingress (ALB), HPA, ServiceMonitor (kustomize)
argocd/                 Argo CD Application that syncs k8s/ to the cluster
monitoring/             kube-prometheus-stack values + Grafana dashboard
scripts/                up.sh / down.sh / status.sh (called by the Makefile)
.github/workflows/      ci.yml, terraform.yml, manifests.yml
```

### Design decisions

| Decision | Why |
| --- | --- |
| Two Terraform layers (bootstrap + main) | State bucket, OIDC role and ECR cost cents and must survive teardown; the expensive part (EKS, NAT) is created only when needed. |
| CI never runs `terraform apply` | A merged PR can't silently build (and bill for) infrastructure. Apply is a deliberate `make up`. |
| GitHub OIDC instead of access keys | No long-lived AWS credentials exist; the role trusts only this repository. |
| Argo CD (pull) instead of `kubectl apply` from CI (push) | The cluster needs no inbound access from CI; Git is the single source of truth; drift is self-healed. |
| Security scans actually fail the build | Trivy and Checkov use `exit-code 1` on HIGH/CRITICAL; SonarCloud waits for the quality gate. |
| Single NAT gateway, 2 × c7i-flex.large nodes | Keeps a full demo run in the single-digit dollars. Production would use one NAT per AZ. |
| EKS Pod Identity for the LB controller | Pod-level IAM, no node-wide permissions, no IRSA annotations. |

## ✅ Prerequisites

- AWS account and AWS CLI v2 configured (`aws sts get-caller-identity` works)
- Terraform ≥ 1.10, kubectl, Helm 3, Git, Bash (on Windows: Git Bash or WSL), `make` (optional)
- A public GitHub repository containing this code
- A free [SonarCloud](https://sonarcloud.io) account linked to GitHub

**GitHub repository settings** (Settings → Secrets and variables → Actions):

| Type | Name | Value |
| --- | --- | --- |
| Variable | `AWS_ROLE_ARN` | output of `make bootstrap` |
| Variable | `ECR_REPOSITORY_URL` | output of `make bootstrap` |
| Variable | `TF_STATE_BUCKET` | output of `make bootstrap` |
| Variable | `SONAR_ORG` | your SonarCloud organization key |
| Variable | `SONAR_PROJECT_KEY` | your SonarCloud project key |
| Secret | `SONAR_TOKEN` | SonarCloud token |

Also allow Actions to push the tag-bump commit: Settings → Actions → General → Workflow permissions → **Read and write**.

**SonarCloud:** in your SonarCloud project, go to Administration → Analysis Method and **turn off Automatic Analysis**. The pipeline runs the analysis itself; with both enabled, the CI scan fails.

> No `make` on Windows? Every target is a plain script: `bash scripts/up.sh`, `bash scripts/down.sh`, `bash scripts/status.sh`.

## 🛠 Step 1: Bootstrap AWS (once)

```bash
cp terraform/bootstrap/terraform.tfvars.example terraform/bootstrap/terraform.tfvars   # fill in owner, repo, email
make bootstrap
```

Creates the Terraform state bucket, the GitHub OIDC provider and role, the ECR repository and a $20/month budget alert. Copy the printed values into the GitHub repository variables above.

- **Account already has a GitHub OIDC provider?** AWS allows only one, so set `create_github_oidc_provider = false` in `terraform.tfvars` and the existing one is reused.
- **Budget scope:** the alert counts only resources tagged `Project=eks-devsecops-platform`. Activate the tag once; it appears in Billing a few hours after the first tagged resource exists:
  `aws ce update-cost-allocation-tags-status --cost-allocation-tags-status TagKey=Project,Status=Active`
- Bootstrap uses local state, because it creates the bucket everything else uses. Keep a backup of `terraform/bootstrap/terraform.tfstate`.

![bootstrap output](docs/screenshots/01-bootstrap.png)

## 🔁 Step 2: CI pipeline

Push a change under `app/` to `main` (or open a PR). The pipeline in [`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs:

1. **Lint + unit tests**: ruff, pytest with coverage
2. **SonarCloud**: code quality; the build fails if the quality gate fails
3. **Trivy filesystem scan**: dependencies, fails on HIGH/CRITICAL
4. **Docker build → Trivy image scan → push to ECR**: image tagged with the git SHA (ECR tags are immutable)
5. **GitOps commit**: updates `k8s/kustomization.yaml` with the new tag (`[skip ci]`)

Terraform changes run [`terraform.yml`](.github/workflows/terraform.yml): fmt, validate, tflint, Checkov and a `terraform plan` posted on the PR.

![CI pipeline](docs/screenshots/02-ci-pipeline.png)
![Terraform plan comment](docs/screenshots/03-terraform-plan-comment.png)

## ☁️ Step 3: Provision VPC + EKS and the platform

```bash
make up          # ~20 minutes; Terraform asks for confirmation (AUTO_APPROVE=1 to skip)
```

`make up` runs Terraform for the VPC and EKS, then installs the AWS Load Balancer Controller, Prometheus + Grafana and Argo CD with pinned Helm charts, and registers the Argo CD Application.

```bash
kubectl get nodes
kubectl get pods -A
```

![nodes and pods](docs/screenshots/04-kubectl.png)

## 🚀 Step 4: Deploy via GitOps and verify

Argo CD syncs `k8s/` automatically. `make up` prints the app URL:

```bash
curl http://<alb-hostname>/          # {"service":"eks-devsecops-platform","version":"<git sha>"}
kubectl -n argocd port-forward svc/argocd-server 8080:443   # https://localhost:8080
```

![Argo CD synced](docs/screenshots/05-argocd.png)
![App in browser](docs/screenshots/06-app.png)

## 📊 Step 5: Monitoring and autoscaling

```bash
kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80   # http://localhost:3000
# generate load and watch the HPA scale out
for i in $(seq 1 20000); do curl -s http://<alb-hostname>/ > /dev/null; done &
kubectl -n app get hpa -w
```

![Grafana dashboard](docs/screenshots/07-grafana.png)
![HPA scaling](docs/screenshots/08-hpa.png)

## 🧹 Step 6: Tear down

```bash
make down        # deletes the app + load balancer first, waits, then terraform destroy
make status      # "Nothing billable running"
```

`down` removes Kubernetes-created load balancers **before** destroying the VPC; otherwise `terraform destroy` gets stuck on subnets that the ALB still uses.

![status after teardown](docs/screenshots/09-status.png)

**Cost of one full run (build → demo → destroy):** _filled in after the recorded run._

## 🎯 Key Takeaways & What I'd Add Next

- Infrastructure, pipelines and deployments are all code, reviewed through pull requests.
- Security is a gate, not a report: bad code, vulnerable images and insecure Terraform cannot ship.
- The environment is disposable: one command up, one command down.

Next steps for a real production setup:

- Separate dev/staging/prod environments and AWS accounts (AWS Organizations)
- Karpenter for node autoscaling and Spot capacity
- Policy-as-code in the cluster (Kyverno) and image signing (cosign)
- Pin GitHub Actions to commit SHAs; Renovate for dependency updates
- External Secrets Operator + AWS Secrets Manager once the app has secrets
- Custom domain with Route 53 + ACM for HTTPS

## 🧯 Troubleshooting

- **`terraform init` fails on Windows with `'$GIT_DIR' too big` / path errors**: the module download hits Windows' path length limit. Run `git config --global core.longpaths true`, or set `TF_DATA_DIR` to a short path such as `C:\tfdata`.
- **CI fails at "Configure AWS credentials" with `Not authorized to perform sts:AssumeRoleWithWebIdentity`**: check the subject GitHub sent in CloudTrail (`AssumeRoleWithWebIdentity` events). GitHub's subject now includes immutable IDs (`repo:owner@<id>/repo@<id>:ref:...`). Set `github_owner_id` and `github_repo_id` in `terraform.tfvars` and re-apply bootstrap.
- **Ingress has no address**: `kubectl -n kube-system logs deploy/aws-load-balancer-controller`. It usually means a subnet tag or IAM issue.
- **`make down` waits on load balancers**: let it finish; if it times out, delete the ALB in the EC2 console and rerun.
