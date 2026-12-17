provider "aws" {
  region = "us-east-1"
}

module "distroproof" {
  source = "github.com/Distroproof/terraform-aws-distroproof?ref=v1.0.0"

  # Copy the subject from the Distroproof panel.
  distroproof_subject = "team:01example"

  allowed_regions        = ["us-east-1", "eu-central-1"]
  allowed_instance_types = ["t3.small", "t3.medium", "t4g.small", "t4g.medium"]
}

output "role_arn" {
  description = "Paste this into the Distroproof panel."
  value       = module.distroproof.role_arn
}
