# terraform-aws-eks-platform

A production-shaped Amazon EKS platform built with modular Terraform: a
multi-AZ VPC with private worker nodes, an EKS control plane with secrets
encryption and full control-plane logging, a managed node group, core
add-ons, and IAM Roles for Service Accounts (IRSA) so workloads get
least-privilege AWS permissions instead of inheriting the node role.

Built and maintained by **Ayomide Olaniran Timothy**
([@Ayomide9ja](https://github.com/Ayomide9ja)), AWS Cloud / DevOps Engineer.

## Why this exists

Standing up EKS by hand (or with one giant `main.tf`) tends to produce the
same mistakes: nodes in public subnets, a wide-open API endpoint, every pod
sharing the node's IAM permissions, and state in a local file. This repo is
the small, reviewable version of the platform I would actually hand to a
team: three single-purpose modules, secure defaults, remote state, and CI
that checks formatting, validity and lint on every change.

## Architecture

```mermaid
flowchart TB
    subgraph VPC["VPC (10.0.0.0/16, 3 AZs)"]
        subgraph PUB["Public subnets"]
            NAT["NAT gateway(s)"]
            ELB["Internet-facing load balancers<br/>(kubernetes.io/role/elb)"]
        end
        subgraph PRIV["Private subnets"]
            CP["EKS control plane ENIs<br/>private endpoint"]
            NG["Managed node group<br/>ON_DEMAND, 2–6 nodes"]
            ILB["Internal load balancers<br/>(kubernetes.io/role/internal-elb)"]
        end
        IGW["Internet gateway"]
    end
    KMS["KMS key<br/>secrets envelope encryption"]
    OIDC["IAM OIDC provider"]
    IRSA["IRSA role per workload<br/>pinned to namespace + service account"]
    CW["CloudWatch Logs<br/>api / audit / authenticator /<br/>controllerManager / scheduler"]

    IGW --- PUB
    PRIV --> NAT --> IGW
    CP --- NG
    CP --> KMS
    CP --> CW
    CP --> OIDC --> IRSA
```

## Layout

| Path | What it does |
| --- | --- |
| `main.tf` | Root module: wires the child modules, holds one worked IRSA example |
| `modules/vpc` | VPC, public/private subnets across 2–3 AZs, NAT, route tables, EKS subnet-discovery tags, locked-down default security group |
| `modules/eks` | Cluster + node IAM roles, KMS secrets encryption, control-plane logging, managed node group, `vpc-cni` / `kube-proxy` / `coredns` add-ons, OIDC provider |
| `modules/irsa` | One IAM role for one Kubernetes service account, trust pinned to audience + exact `system:serviceaccount:<ns>:<name>` subject |
| `examples/dev` | Example `terraform.tfvars` for a cheaper dev environment |
| `backend.hcl.example` | Partial S3 backend configuration template (no account values in git) |
| `.github/workflows/terraform.yml` | CI: `terraform fmt -check`, `init -backend=false` + `validate`, TFLint (terraform + AWS rulesets) |

## Usage

Prerequisites: Terraform >= 1.6, AWS credentials for the target account,
and an S3 bucket for state (versioning + default encryption on, public
access blocked).

```bash
cp backend.hcl.example backend.hcl        # fill in your state bucket
cp examples/dev/terraform.tfvars.example terraform.tfvars

terraform init -backend-config=backend.hcl
terraform plan
terraform apply

# Configure kubectl (private endpoint by default: run from inside the VPC,
# over VPN, or set endpoint_public_access with a restricted CIDR list)
aws eks update-kubeconfig --name <cluster_name> --region <aws_region>
```

Annotate a workload's service account to use its IRSA role:

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: s3-reader
  namespace: app
  annotations:
    eks.amazonaws.com/role-arn: <example_irsa_role_arn output>
```

## Key decisions

- **Private by default.** Nodes and the API endpoint live in private
  subnets; `endpoint_public_access` defaults to `false` and, when enabled,
  takes an explicit CIDR allow-list. The example file uses a documentation
  IP (`203.0.113.10/32`) — replace it, never use `0.0.0.0/0`.
- **IRSA over node permissions.** The node role carries only worker, CNI
  and ECR-pull policies. Each workload gets its own role scoped to what it
  needs (the example reads one prefix of one bucket).
- **One NAT gateway per AZ in prod, one total in dev.**
  `single_nat_gateway` makes the cost/resilience trade-off explicit
  instead of accidental.
- **Subnet carving with `cidrsubnet`.** Public and private subnets are
  derived from the VPC CIDR, so changing the CIDR or AZ count does not
  mean hand-editing six subnet blocks.
- **Autoscaler-friendly node group.** Terraform sets `desired_size` once,
  then `ignore_changes` hands it to the autoscaler so plans stop fighting
  it.
- **Partial backend configuration.** State location is supplied at
  `init` time from a git-ignored `backend.hcl`; the repo itself contains
  no account IDs, bucket names or credentials.
- **Everything tagged.** Provider `default_tags` plus per-resource `Name`
  tags keep cost allocation and console archaeology sane.

## Cost notes

The always-on costs are the EKS control plane, NAT gateway(s) (the main
reason dev uses one), worker nodes and CloudWatch log ingestion for all
five control-plane log types. For a throwaway dev cluster, reduce
`node_instance_types`, set `single_nat_gateway = true`, and consider
trimming `enabled_cluster_log_types` in `modules/eks`.

## Validation

```bash
terraform fmt -check -recursive
terraform init -backend=false && terraform validate
tflint --init && tflint --recursive
```

The same checks run in GitHub Actions on every push and pull request.
`terraform plan` requires real AWS credentials and is intentionally not
run in CI here; in a team setup I would add it behind OIDC federation
with a read-only plan role.

## License

MIT — see [LICENSE](LICENSE).
