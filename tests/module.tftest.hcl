# Offline tests: plan only with dummy credentials and no AWS calls, nothing is
# created. Run with `terraform test` or `tofu test`.

# The policy documents render locally; the two account lookups are overridden.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}

override_data {
  target = data.aws_caller_identity.current
  values = {
    account_id = "111122223333"
  }
}

override_data {
  target = data.aws_partition.current
  values = {
    partition = "aws"
  }
}

variables {
  distroproof_subject = "team:01example"
}

run "creates_provider_and_role" {
  command = plan

  assert {
    condition     = length(aws_iam_openid_connect_provider.distroproof) == 1
    error_message = "The OIDC provider should be created by default."
  }
  assert {
    condition     = aws_iam_openid_connect_provider.distroproof[0].url == "https://app.distroproof.com/oidc"
    error_message = "Wrong issuer URL."
  }
  assert {
    condition     = aws_iam_role.distroproof.name == "DistroproofTestRunner" && aws_iam_role.distroproof.max_session_duration == 3600
    error_message = "Wrong role name or session duration."
  }
  assert {
    condition     = strcontains(aws_iam_role_policy.distroproof.policy, "\"ec2:Owner\"") && !strcontains(aws_iam_role_policy.distroproof.policy, "iam:PassRole")
    error_message = "Image owners must be restricted by default and PassRole never granted."
  }
}

run "any_image_owner" {
  command = plan

  variables {
    restrict_image_owners = false
  }

  assert {
    condition     = !strcontains(aws_iam_role_policy.distroproof.policy, "\"ec2:Owner\"")
    error_message = "ec2:Owner should not be set when restrict_image_owners is false."
  }
}

run "existing_provider" {
  command = plan

  variables {
    create_oidc_provider = false
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.distroproof) == 0
    error_message = "No provider should be created."
  }
  assert {
    condition     = output.oidc_provider_arn == "arn:aws:iam::111122223333:oidc-provider/app.distroproof.com/oidc"
    error_message = "The role should trust the existing provider."
  }
  assert {
    condition     = jsondecode(aws_iam_role.distroproof.assume_role_policy).Statement[0].Condition.StringEquals["app.distroproof.com/oidc:sub"] == "team:01example"
    error_message = "The trust policy must pin the team subject."
  }
}

run "rejects_bad_subject" {
  command = plan

  variables {
    distroproof_subject = "repo:acme/*"
  }

  expect_failures = [var.distroproof_subject]
}
