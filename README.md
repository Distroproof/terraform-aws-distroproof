# terraform-aws-distroproof

Connect your AWS account to [Distroproof](https://distroproof.com) so it can test your Linux packages on throwaway EC2 VMs in **your** account.

It works like GitHub Actions OIDC: Distroproof is an OpenID Connect identity provider (`https://app.distroproof.com/oidc`). This module creates that provider in your account and an IAM role that trusts only your Distroproof team. For each test, Distroproof gets short-lived credentials with `sts:AssumeRoleWithWebIdentity`, launches one tagged VM per tested system, and the VM terminates itself when the test is done. No access keys are created or stored.

Full guide: <https://distroproof.com/aws/>

## Usage

```hcl
module "distroproof" {
  source  = "Distroproof/distroproof/aws"
  version = "~> 1.0"

  # Copy the subject from the Distroproof panel.
  distroproof_subject = "team:01example"

  allowed_regions        = ["us-east-1"]
  allowed_instance_types = ["t3.small", "t3.medium", "t4g.small", "t4g.medium"]
}

output "distroproof_role_arn" {
  value = module.distroproof.role_arn
}
```

Until the module is listed on the Terraform Registry, use the GitHub source:

```hcl
module "distroproof" {
  source = "github.com/Distroproof/terraform-aws-distroproof?ref=v1.0.0"

  distroproof_subject = "team:01example"
}
```

Run `terraform apply` and paste the `role_arn` output into the Distroproof panel.

### More than one team in an account

An AWS account can have only **one** OIDC provider per URL. The first module (or CloudFormation stack) creates it; every further one sets `create_oidc_provider = false` and its own `role_name`:

```hcl
module "distroproof_release_team" {
  source = "github.com/Distroproof/terraform-aws-distroproof?ref=v1.0.0"

  distroproof_subject  = "team:01other"
  role_name            = "DistroproofTestRunnerRelease"
  create_oidc_provider = false
}
```

## What the role can do

| Permission | Scope |
|---|---|
| `ec2:RunInstances` (instance) | Only with the request tag `distroproof:managed=true`, an instance type from `allowed_instance_types`, IMDSv2 required (`ec2:MetadataHttpTokens=required`), in `allowed_regions` |
| `ec2:RunInstances` (volume) | Only with the request tag `distroproof:managed=true`, in `allowed_regions` |
| `ec2:RunInstances` (image) | Images owned by the official publishers below and your own account (or any image with `restrict_image_owners = false`), in `allowed_regions` |
| `ec2:RunInstances` (subnet, security group, network interface) | In `allowed_regions` (the default VPC unless you choose a subnet and security group in Distroproof) |
| `ec2:CreateTags` | Only as part of `RunInstances` (`ec2:CreateAction`), so existing resources can never be tagged |
| `ec2:TerminateInstances`, `ec2:GetConsoleOutput` | Only instances tagged `distroproof:managed=true` |
| `ec2:Describe*` (instances, images, instance types and offerings, subnets, VPCs, security groups, regions, availability zones) | Read only, in `allowed_regions` |
| `ssm:GetParameter(s)` | Only AWS public parameters `/aws/service/*` (latest official image IDs) |

There is **no** `iam:PassRole` (VMs cannot get an instance profile), no key pairs, no SSM commands, no access to other instances, data or services. Sessions last at most one hour.

### Official image owners (`restrict_image_owners = true`)

| Owner | Images |
|---|---|
| `amazon` | Amazon Linux |
| `099720109477` | Canonical: Ubuntu |
| `136693071363` | Debian |
| `125523088429` | Fedora and CentOS Stream |
| `764336703387` | AlmaLinux |
| `792107900819` | Rocky Linux |
| `013907871322` | SUSE: SLES |
| `309956199498` | Red Hat: RHEL |
| your account | your own images |

These IDs are for the commercial AWS regions. Set `restrict_image_owners = false` to test on golden images shared with you from another account.

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|:-:|
| `distroproof_subject` | Your team's subject from the Distroproof panel, `team:<id>`. | `string` | | yes |
| `create_oidc_provider` | Create the OIDC provider for `https://app.distroproof.com/oidc`. Set `false` if the account already has it. | `bool` | `true` | no |
| `role_name` | Name of the IAM role. | `string` | `"DistroproofTestRunner"` | no |
| `allowed_regions` | Regions where test VMs may run. | `list(string)` | `["us-east-1"]` | no |
| `allowed_instance_types` | Instance types Distroproof may launch (`*g` types are Graviton, arm64). | `list(string)` | `["t3.small", "t3.medium", "t4g.small", "t4g.medium"]` | no |
| `restrict_image_owners` | Allow only images from the official owners above and your account. | `bool` | `true` | no |
| `tags` | Extra tags for the role and the provider. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|---|---|
| `role_arn` | ARN of the role. Paste it into the Distroproof panel. |
| `role_name` | Name of the role. |
| `oidc_provider_arn` | ARN of the OIDC provider the role trusts. |

## Notes

- **Thumbprints.** AWS verifies `app.distroproof.com` against its own library of trusted root CAs, so the provider is created without `thumbprint_list` (optional since AWS provider 5.81.0).
- **Network.** Test VMs need outbound HTTPS to `app.distroproof.com` and to the distribution's package mirrors. By default they use the default VPC of the region.
- **Revoke.** `terraform destroy` (or deleting the role) cuts Distroproof off immediately; running test VMs still terminate themselves.
- **Costs.** EC2 usage is billed to you by AWS. Distroproof's fee per tested system is in the [terms of service](https://distroproof.com/terms/#aws).

## Requirements

| Name | Version |
|---|---|
| terraform / OpenTofu | >= 1.5.0 |
| hashicorp/aws | >= 5.81.0 |

## Tests

`terraform test` (or `tofu test`) plans the module offline with dummy credentials; nothing is created.

## License

Apache-2.0. See [LICENSE](LICENSE).
