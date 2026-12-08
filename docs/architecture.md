# Project X Architecture

## 1. Component architecture

```mermaid
flowchart TB
    DEV[Developer] -->|git push to main| GH[GitHub Repository]
    GH -->|push trigger| GA[GitHub Actions Workflow]
    GA --> RUNNER[Self-hosted Linux Runner]
    RUNNER --> TEST[Pytest]
    TEST -->|pass| BUILD[Build Docker image tagged with commit SHA]
    TEST -->|fail| STOP[Stop workflow; no deployment]
    BUILD --> TRANSFER[Transfer image archive and deploy script over SSH]
    TRANSFER --> EC2[AWS EC2 - Ubuntu 24.04]
    TF[Terraform] -. provisions .-> EC2
    TF --> ROLE[EC2 IAM role]
    TF --> PROFILE[EC2 instance profile]
    ROLE -->|included in| PROFILE
    PROFILE -->|attached to| EC2
    ROLE --> SSM[AmazonSSMManagedInstanceCore]
    ANS[Ansible] -. configures .-> EC2
    EC2 --> APP[Project X Flask container]
    APP --> WEB[Dashboard and API :80]
    APP --> HEALTH[/health]
    APP --> METRICS[/metrics]
    PROM[Prometheus :9090 loopback] -->|scrapes| METRICS
    NODE[Node Exporter :9100] -->|host metrics| PROM
    PROM -->|evaluates ApplicationDown| RULE[Alert rule]
    RULE --> AM[Alertmanager :9093 loopback]
    AM --> EMAIL[Email firing / resolved notifications]
    PROM -->|Prometheus data source| GRAF[Grafana :3000 restricted]
    APP -->|deployment health check| DEPLOY[Deployment script]
    DEPLOY -->|new release healthy| CURRENT[Record new image tag]
    DEPLOY -->|new release unhealthy| ROLLBACK[Restore previous image]
    ROLLBACK --> APP
```

## 2. Deployment sequence

1. Code is pushed to `main`.
2. GitHub Actions starts on the registered self-hosted runner.
3. Pytest runs. If tests fail, the workflow stops before the build/deploy stages.
4. Docker builds `project-x-app:<commit-sha>` and sets `APP_VERSION` to that commit SHA.
5. The image archive and `scripts/deploy.sh` are transferred to EC2 over SSH.
6. EC2 loads the image and executes the deployment script.
7. The script checks `/health`. A healthy release is recorded as current.
8. An unhealthy release is replaced with the previous known-good image. The workflow receives a non-zero result for the failed release even if rollback succeeds.

## 3. Monitoring and recovery flow

```mermaid
flowchart LR
    APP[Flask application] -->|/metrics| PROM[Prometheus]
    NODE[Node Exporter] --> PROM
    PROM --> RULE{up for project-x-app = 0?}
    RULE -->|No| OK[Application healthy]
    RULE -->|Yes for 1 minute| FIRING[ApplicationDown fires]
    FIRING --> AM[Alertmanager]
    AM --> MAIL[Critical email notification]
    RESTORE[Application restarted / recovered] --> PROM
    PROM -->|up returns to 1| RESOLVE[Alert resolves]
    RESOLVE --> AM
    AM --> RESOLVED[Resolved email notification]
    PROM --> GRAF[Grafana dashboards]
```

## 4. Network exposure

| Port | Service | Intended exposure |
|---:|---|---|
| 22 | SSH | Restricted to trusted public IP CIDR |
| 80 | Flask application | Public HTTP |
| 3000 | Grafana | Restricted to trusted public IP CIDR |
| 9090 | Prometheus | EC2 loopback only |
| 9093 | Alertmanager | EC2 loopback only |
| 9100 | Node Exporter | Internal Docker network |
| 5000 | Flask application container | Container port; published on EC2 host port 80 |

## 5. Implementation notes

- Terraform provisions the EC2 instance, security group, EC2 IAM role and instance profile. The role has the AWS-managed AmazonSSMManagedInstanceCore policy attached.
- Ansible configures Docker and deploys the app and monitoring stack.
- CI/CD deployment uses commit-SHA image tags and SSH from the self-hosted runner.
- Docker's `unless-stopped` policy and the release rollback script provide different recovery behaviours: container restart after process exit versus rollback of an unhealthy new release.
- Prometheus application availability is evaluated with `up{job="project-x-app"} == 0`, using a one-minute `for` duration.
