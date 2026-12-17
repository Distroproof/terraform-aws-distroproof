variable "distroproof_subject" {
  description = "Your team's subject, exactly as the Distroproof panel shows it (for example team:01abc). Only tokens Distroproof issues for this team can assume the role."
  type        = string

  validation {
    condition     = can(regex("^team:[A-Za-z0-9_-]+$", var.distroproof_subject))
    error_message = "distroproof_subject must look like team:<id>, copied from the Distroproof panel."
  }
}

variable "create_oidc_provider" {
  description = "Create the IAM OIDC provider for https://app.distroproof.com/oidc. An AWS account can have only one provider per URL: set false when it already exists (for example from another team's module or stack); the role then trusts the existing provider."
  type        = bool
  default     = true
}

variable "role_name" {
  description = "Name of the IAM role Distroproof assumes. Use a different name for each Distroproof team in the same account."
  type        = string
  default     = "DistroproofTestRunner"

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.role_name))
    error_message = "role_name must be a valid IAM role name (1-64 characters)."
  }
}

variable "allowed_regions" {
  description = "Regions where Distroproof may launch and manage test VMs."
  type        = list(string)
  default     = ["us-east-1"]

  validation {
    condition     = length(var.allowed_regions) > 0
    error_message = "allowed_regions needs at least one region."
  }
}

variable "allowed_instance_types" {
  description = "Instance types Distroproof may launch. t4g and other *g types are Graviton (arm64)."
  type        = list(string)
  default     = ["t3.small", "t3.medium", "t4g.small", "t4g.medium"]

  validation {
    condition     = length(var.allowed_instance_types) > 0
    error_message = "allowed_instance_types needs at least one instance type."
  }
}

variable "restrict_image_owners" {
  description = "Limit launches to images owned by Amazon, Canonical, Debian, Fedora/CentOS, AlmaLinux, Rocky Linux, SUSE, Red Hat and this account. Set false to also allow images shared with you by other accounts (golden images)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Extra tags for the role and the OIDC provider."
  type        = map(string)
  default     = {}
}
