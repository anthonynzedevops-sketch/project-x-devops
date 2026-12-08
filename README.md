# Project X — End-to-End Automated Deployment, Monitoring and Recovery Platform

## Overview

Project X demonstrates an automated DevOps lifecycle for one Flask application hosted on one AWS EC2 instance. It combines infrastructure provisioning, configuration management, containerisation, CI/CD, metrics collection, alerting, and failed-release rollback.

This is a single-application operations demonstration. It is **not** a multi-user website-hosting service that accepts arbitrary customer repositories.

## Architecture

See [docs/architecture.md](docs/architecture.md) for the architecture diagram and request/deployment flows.

At a high level:

1. A developer pushes a change to the GitHub `main` branch.
2. GitHub Actions runs on a self-hosted Linux runner.
3. The workflow installs Python dependencies and runs Pytest. A test failure stops the job before deployment.
4. The workflow builds a Docker image tagged with the Git commit SHA.
5. The image archive and deployment script are transferred to EC2 over SSH.
6. The deployment script starts the new container and polls `/health`.
7. If the health check fails, the script restores the previously recorded working image.
8. Prometheus scrapes application and EC2 metrics; Alertmanager routes application-down and recovery notifications; Grafana displays dashboards.

## Technology stack

| Technology | Role in Project X |
|---|---|
| AWS EC2 | Hosts the application and monitoring stack |
| Terraform | Provisions the EC2 instance and security group |
| Ansible | Installs Docker and configures/deploys the application and monitoring stack |
| Docker | Packages and runs the Flask application |
| Docker Compose | Runs Prometheus, Grafana, Alertmanager and Node Exporter |
| GitHub Actions | Tests, builds, transfers and deploys application releases |
| Python / Flask | Application, status API, health endpoint and metrics endpoint |
| Pytest | Automated application tests |
| Prometheus | Scrapes metrics and evaluates alert rules |
| Node Exporter | Exposes host-level metrics |
| Grafana | Displays monitoring dashboards |
| Alertmanager | Routes alert and recovery email notifications |

## Application endpoints

| Endpoint | Purpose |
|---|---|
| `/` | Project X operations dashboard |
| `/health` | Health check used by deployment validation |
| `/api/status` | Reports project status, environment, uptime and release version |
| `/metrics` | Exposes Prometheus application metrics |

The application exports the counter `project_x_http_requests_total`, labelled by HTTP method and endpoint.

## Infrastructure

The current Terraform configuration targets:

- AWS region: `eu-north-1`
- Operating system: Ubuntu 24.04 LTS (selected using the official Ubuntu AMI owner and image filters)
- Instance type: `t3.small` by default
- Encrypted root volume: 20 GB gp3
- Security group: SSH 22 and Grafana 3000 restricted by the `ssh_cidr` variable; HTTP 80 allowed from the internet

**Important:** the current `ssh_cidr` default in `terraform/variables.tf` is an old example IP. Supply your current trusted public IP in `/32` notation when applying or updating Terraform. Do not open SSH or Grafana to `0.0.0.0/0`.

### Terraform infrastructure and IAM

Terraform provisions:
- An AWS EC2 instance.
- A security group with restricted SSH and Grafana access and public HTTP access.
- An encrypted 20 GB gp3 root volume.
- An EC2 IAM role named `project-x-ec2-role`.
- An instance profile named `project-x-ec2-profile`.
- The AWS-managed `AmazonSSMManagedInstanceCore` policy attached to the role.

The IAM role trusts the EC2 service and is attached to the existing Project X instance through its instance profile. It enables AWS Systems Manager management capabilities.

Terraform itself authenticates to AWS using externally configured AWS CLI/provider credentials. GitHub Actions deploys application releases over SSH using GitHub repository secrets.

The `ssh_cidr` Terraform variable controls SSH and Grafana access. Set it to your current trusted public IP in `/32` CIDR notation when provisioning or updating the infrastructure.

## Configuration management with Ansible

The repository contains three playbooks:

- `ansible/install-docker.yml`: updates the package cache, installs Docker, enables/starts the Docker service and adds the Ubuntu user to the Docker group.
- `ansible/deploy-app.yml`: creates `/opt/project-x`, copies application files, builds the `latest` image only when required, starts the container when required, and checks `/health`.
- `ansible/deploy-monitoring.yml`: copies the Compose and monitoring configurations plus private runtime configuration, then reconciles the monitoring stack using `community.docker.docker_compose_v2`.

The application playbook uses change detection and was rerun to demonstrate idempotent behaviour. The CI/CD deployment path uses commit-SHA image tags and the deployment script rather than relying on Ansible's `latest` tag for each release.

## CI/CD workflow

Workflow file: `.github/workflows/deploy.yml`

Trigger: push to `main` or manual dispatch.

Runner: `self-hosted`.

Stages:

1. Checkout repository.
2. Set up Python 3.12.
3. Install `requirements.txt`.
4. Run `python -m pytest -v`.
5. Build `project-x-app:${GITHUB_SHA}` and inject the same SHA as `APP_VERSION`.
6. Save the image as an archive.
7. Configure SSH using a GitHub Actions secret.
8. Copy the archive and deployment script to EC2.
9. Load the image and invoke the deployment script remotely.

Required GitHub repository secrets:

- `DEPLOY_HOST`
- `DEPLOY_USER`
- `DEPLOY_SSH_KEY`

The self-hosted runner must be online for the workflow to execute. Never put secret values in this README or in the repository.

## Deployment and rollback

Deployment script: `scripts/deploy.sh`

The script reads the previously deployed image tag from `/opt/project-x/current-image`. It verifies that both the previous and new images exist, replaces the running application container, then checks `http://127.0.0.1/health` for up to ten attempts at three-second intervals.

- If the new release becomes healthy, the script records the new image tag and the previous tag.
- If the new release does not become healthy, the script removes the failed container, starts the previous image, and checks the health endpoint again.
- A successful rollback still returns a non-zero exit code so CI/CD records the attempted release as failed.

The initial Ansible deployment must establish a known-good baseline image and `/opt/project-x/current-image` file before the first CI/CD deployment. The currently deployed environment already has a baseline from its earlier releases.

Recovery mechanisms are distinct:

- Docker's `unless-stopped` restart policy restarts an exited container process.
- The deployment script rolls back a newly deployed image when its release health check fails.

The rollback test evidence is stored in `evidence/rollback-recovery.txt`.

## Monitoring and alerting

Docker Compose runs:

| Service | Container | Purpose / exposure |
|---|---|---|
| Prometheus | `project-x-prometheus` | Scrapes metrics; published on EC2 loopback port 9090 |
| Grafana | `project-x-grafana` | Dashboard UI on port 3000, restricted by the AWS security group |
| Alertmanager | `project-x-alertmanager` | Alert routing; published on EC2 loopback port 9093 |
| Node Exporter | `project-x-node-exporter` | Host metrics on the Docker network, port 9100 |

Prometheus scrape jobs:

- `prometheus`
- `project-x-app` (Flask `/metrics` endpoint through `host.docker.internal:80`)
- `node-exporter`

The `ApplicationDown` alert rule evaluates `up{job="project-x-app"} == 0` and waits one minute before firing. Alertmanager is configured to send email notifications for firing and resolved states.

The Grafana dashboard contains panels for application HTTP request rate, EC2 memory usage and EC2 CPU usage. Application availability is also checked through Prometheus's `up` metric and the alert rule.

## Validation performed

The project evidence records the following checks:

- Python application tests passed.
- Docker image build and version injection tested.
- GitHub Actions CI/CD deployment completed successfully.
- Live `/health` endpoint returned HTTP 200.
- `/api/status` reported the deployed commit SHA and production environment.
- Prometheus targets for the application, Node Exporter and Prometheus reported `UP`.
- `project_x_http_requests_total` returned application request counters.
- The `ApplicationDown` rule loaded and was healthy.
- Alertmanager health endpoint returned HTTP 200.
- A controlled application interruption produced an ApplicationDown alert and a resolved email notification after recovery.
- Ansible idempotency and failed-release rollback evidence were saved.

See the `evidence/` directory for screenshots and command output. Email firing and resolved screenshots should be retained as separate evidence files.

## Repository layout

```text
project-x-devops/
├── .github/workflows/deploy.yml
├── ansible/
│   ├── install-docker.yml
│   ├── deploy-app.yml
│   ├── deploy-monitoring.yml
│   └── inventory.ini
├── app/
│   ├── app.py
│   ├── static/
│   └── templates/
├── docs/
│   └── architecture.md
├── evidence/
├── monitoring/
│   ├── alertmanager/alertmanager.yml.template
│   └── prometheus/
│       ├── prometheus.yml
│       └── alerts.yml
├── scripts/deploy.sh
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
├── tests/test_app.py
├── Dockerfile
├── docker-compose.yml
└── requirements.txt
```

Private runtime files and generated state are intentionally excluded from version control: `.env`, Terraform state and generated `monitoring/alertmanager/alertmanager.yml`.

## Setup outline

Prerequisites: AWS CLI credentials, Terraform 1.5+, Ansible, Docker, Python 3.12, an EC2 key pair, GitHub repository access and a registered self-hosted GitHub Actions runner.

1. Clone the repository and create a Python virtual environment.
2. Install dependencies with `pip install -r requirements.txt` and validate using `python -m pytest -v`.
3. Configure AWS credentials outside the repository.
4. Initialise Terraform with `terraform -chdir=terraform init`.
5. Review the plan with the current trusted IP: `terraform -chdir=terraform plan -var="ssh_cidr=YOUR_PUBLIC_IP/32"`.
6. Apply only after reviewing the plan.
7. Update `ansible/inventory.ini` with the EC2 host and private key path. Install the collection with `ansible-galaxy collection install community.docker`.
8. Create the private `.env` and generated Alertmanager configuration using `monitoring/alertmanager/alertmanager.yml.template` as a guide. Keep these files out of Git.
9. Run the Ansible playbooks in this order: `install-docker.yml`, `deploy-app.yml`, `deploy-monitoring.yml`.
10. Before the first CI/CD release on a fresh server, tag the working Ansible image as a bootstrap release and write that tag to `/opt/project-x/current-image`. The deploy script requires a known-good previous image for rollback.
11. Configure `DEPLOY_HOST`, `DEPLOY_USER` and `DEPLOY_SSH_KEY` as GitHub repository secrets; start the self-hosted runner; push a tested commit to `main`.

The running demonstration environment was already provisioned and deployed. These steps describe the setup path; review and adapt account-specific values before reuse.

## Security considerations

- Never commit `.env`, SSH private keys, Terraform state, `.tfvars` containing secrets, or the generated Alertmanager configuration.
- Use GitHub repository secrets for deployment credentials.
- Restrict SSH and Grafana ingress to trusted IP addresses.
- The current design uses HTTP for the public application and Grafana; it does not configure TLS termination.
- The self-hosted runner has access to the deployment environment. Keep it secured and online only when needed.

## Limitations and scope boundaries

- One Flask application on one EC2 instance; no multi-tenant deployment service.
- No Kubernetes/EKS, load balancer, autoscaling or managed database.
- No HTTPS/TLS configuration in the current implementation.
- No EC2 IAM instance role/profile is declared in the current Terraform files.
- Grafana is available on a restricted public port; Prometheus and Alertmanager are bound to EC2 loopback.
- The alert rule detects application scrape failure; it is not a general-purpose host or infrastructure incident management system.

## Cleanup

After assessment and evidence collection, inspect the Terraform plan before destroying the Project X resources:

```bash
terraform -chdir=terraform destroy -var="ssh_cidr=YOUR_PUBLIC_IP/32"
```

Approve only after confirming the plan targets the Project X resources. Do not destroy unrelated Academy lab instances. EC2, EBS storage and public IPv4 resources can incur charges while provisioned.

## Project information

**Repository:** https://github.com/anthonynzedevops-sketch/project-x-devops
**Project:** Project X — An End-to-End Automated Deployment, Monitoring and Recovery Platform
