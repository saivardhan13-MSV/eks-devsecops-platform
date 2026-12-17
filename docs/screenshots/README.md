# Screenshots to capture during the real run

Save each as PNG with exactly this name. The main README already links to them.

| File | What to capture |
| --- | --- |
| `01-bootstrap.png` | Terminal: `make bootstrap` finishing, with the three output values |
| `02-ci-pipeline.png` | GitHub Actions: a green CI run showing all 5 jobs |
| `03-terraform-plan-comment.png` | A pull request with the Terraform plan comment |
| `04-kubectl.png` | Terminal: `kubectl get nodes` and `kubectl get pods -A` |
| `05-argocd.png` | Argo CD UI: the app Synced + Healthy, with its resource tree |
| `06-app.png` | Browser: the app URL returning the JSON with the git SHA as version |
| `07-grafana.png` | Grafana: the "eks-devsecops-platform" dashboard under load |
| `08-hpa.png` | Terminal: `kubectl -n app get hpa -w` showing replicas going above 2 |
| `09-status.png` | Terminal: `make status` after `make down` showing nothing billable |

Bonus, if a scan catches something: a red Trivy or Checkov run proves the gates really block.
Also note the actual cost of the run (AWS Billing → Cost Explorer, filter tag `Project=eks-devsecops-platform`).
