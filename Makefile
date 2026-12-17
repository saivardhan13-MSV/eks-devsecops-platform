SHELL := bash
.DEFAULT_GOAL := help

PYTHON ?= python

.PHONY: help bootstrap up down status test lint

help: ## Show available commands
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-10s %s\n", $$1, $$2}'

bootstrap: ## One-time: state bucket, GitHub OIDC role, ECR, budget alert (near-zero cost)
	terraform -chdir=terraform/bootstrap init -input=false
	terraform -chdir=terraform/bootstrap apply -input=false
	@echo
	@echo "Add these as GitHub repository variables (Settings > Secrets and variables > Actions > Variables):"
	@echo "  AWS_ROLE_ARN       = $$(terraform -chdir=terraform/bootstrap output -raw github_actions_role_arn)"
	@echo "  ECR_REPOSITORY_URL = $$(terraform -chdir=terraform/bootstrap output -raw ecr_repository_url)"
	@echo "  TF_STATE_BUCKET    = $$(terraform -chdir=terraform/bootstrap output -raw state_bucket_name)"

up: ## Build VPC + EKS and install Argo CD, monitoring and the app (~20 min, costs money while running)
	bash scripts/up.sh

down: ## Destroy everything `up` created (keeps bootstrap)
	bash scripts/down.sh

status: ## Show whether any billable resources are running
	bash scripts/status.sh

test: ## Run the app's unit tests and the script tests
	cd app && $(PYTHON) -m pytest -q
	bash scripts/tests/test_common.sh

lint: ## Lint app, Terraform and shell scripts
	cd app && $(PYTHON) -m ruff check . && $(PYTHON) -m ruff format --check .
	terraform fmt -check -recursive terraform
	tflint --recursive --chdir terraform
	shellcheck scripts/*.sh
