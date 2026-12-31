mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { name = "us-east-1" }
  }
  mock_data "aws_subnets" {
    defaults = { ids = ["subnet-12345678"] }
  }
}
variables {
  account  = "123456789012"
  backend  = "Development"
  networks = { main = { id = "vpc-12345678", subnets = ["subnet-12345678"] } }
}
run "development" {
  command = plan
  assert {
    condition     = aws_ssm_parameter.hosting.name == "/rscoder/development/hosting" && jsondecode(aws_iam_role.dispatch.assume_role_policy).Statement[0].Condition.ArnEquals["aws:PrincipalArn"] == "arn:aws:iam::386128822572:role/rscoder-development-orchestrator"
    error_message = "Development dispatch must trust only its worker."
  }
}
run "production" {
  command = plan
  variables { backend = "Production" }
  assert {
    condition     = aws_ssm_parameter.hosting.name == "/rscoder/production/hosting" && aws_iam_role.host.name == "rscoder-production-hosting-ec2-host" && jsondecode(aws_iam_role.inspect.assume_role_policy).Statement[0].Condition.ArnEquals["aws:PrincipalArn"] == "arn:aws:iam::578577428029:role/rscoder-production-broker"
    error_message = "Production must have separate names and trust."
  }
}
run "wrong_account" {
  command = plan
  variables { account = "888888888888" }
  expect_failures = [data.aws_caller_identity.current]
}
run "wrong_network" {
  command = plan
  variables {
    networks = { main = { id = "vpc-12345678", subnets = ["subnet-abcdef12"] } }
  }
  expect_failures = [aws_security_group.workspace]
}
