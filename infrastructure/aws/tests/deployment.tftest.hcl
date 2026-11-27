# Offline provider mocks: no credentials, secret retrieval or AWS resources.
mock_provider "aws" {
  mock_resource "aws_acm_certificate_validation" {
    defaults = { certificate_arn = "arn:aws:acm:ap-southeast-1:123456789012:certificate/00000000-0000-4000-8000-000000000001" }
  }
  mock_resource "aws_lb" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-southeast-1:123456789012:loadbalancer/app/fixture/0000000000000001" }
  }
  mock_resource "aws_lb_listener" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-southeast-1:123456789012:listener/app/fixture/0000000000000001/0000000000000002" }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-southeast-1:123456789012:targetgroup/fixture/0000000000000001" }
  }
  mock_resource "aws_cognito_user_pool" {
    defaults = { arn = "arn:aws:cognito-idp:ap-southeast-1:123456789012:userpool/ap-southeast-1_fixture" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_vpc" {
    defaults = { enable_dns_support = true, enable_dns_hostnames = true }
  }
  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-00000000000000001", availability_zone = "ap-southeast-1a" }
  }
  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-00000000000000001" }
  }
  mock_data "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"issuer\":\"https://identity.example.test\",\"client_id\":\"fixture-client\",\"client_secret\":\"fixture-not-a-real-secret\"}" }
  }
}

variables {
  vpc_id                  = "vpc-00000000000000001"
  public_subnet_ids       = ["subnet-00000000000000001", "subnet-00000000000000002"]
  private_subnet_ids      = ["subnet-00000000000000003", "subnet-00000000000000004"]
  private_route_table_ids = ["rtb-00000000000000001"]
  hosted_zone_id          = "ZFIXTURE"
  entra_secret_arn        = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:fixture/entra-abcdef"
}

override_data {
  target = data.aws_subnet.private["subnet-00000000000000004"]
  values = { vpc_id = "vpc-00000000000000001", availability_zone = "ap-southeast-1b" }
}

override_resource {
  target          = aws_acm_certificate.ingress
  override_during = plan
  values = {
    arn = "arn:aws:acm:ap-southeast-1:123456789012:certificate/00000000-0000-4000-8000-000000000001"
    domain_validation_options = [
      { domain_name = "sg1.executivecentre.net", resource_record_name = "_platform.sg1.executivecentre.net", resource_record_type = "CNAME", resource_record_value = "platform.fixture.acm-validations.aws" },
      { domain_name = "*.apps.executivecentre.net", resource_record_name = "_app.apps.executivecentre.net", resource_record_type = "CNAME", resource_record_value = "app.fixture.acm-validations.aws" }
    ]
  }
}

run "entra_only_shared_domain" {
  command = plan
  assert {
    condition     = length(data.aws_secretsmanager_secret_version.onelogin) == 0 && length(aws_cognito_identity_provider.company) == 1
    error_message = "Default deployment must not retrieve or configure OneLogin."
  }
  assert {
    condition     = output.deployment.AWS_REGION == "ap-southeast-1" && output.deployment.SG1_PUBLIC_URL == "https://sg1.executivecentre.net" && output.deployment.SG1_APP_ORIGIN == "https://{slug}.apps.executivecentre.net" && output.deployment.SG1_IDENTITY_PROVIDERS == "Entra"
    error_message = "Default region, shared app origins, and Entra-only output must match runtime configuration."
  }
  assert {
    condition = (
      output.deployment.SG1_AWS_PREFIX == "prd-sg1" &&
      aws_s3_bucket.files.bucket == "prd-sg1-s3-123456789012-ap-southeast-1" &&
      output.deployment.SG1_CONTROL_RDS_IDENTIFIER == "prd-sg1-rds-control" &&
      output.deployment.SG1_PROJECT_RDS_IDENTIFIER == "prd-sg1-rds-apps" &&
      aws_cloudwatch_log_group.rds["control-postgresql"].name == "/aws/rds/instance/prd-sg1-rds-control/postgresql" &&
      aws_cloudwatch_log_group.rds["apps-postgresql"].name == "/aws/rds/instance/prd-sg1-rds-apps/postgresql"
    )
    error_message = "The release manifest and RDS log destinations must match the prd-sg1 resource names."
  }
  assert {
    condition     = aws_route53_record.app["*.apps.executivecentre.net"].zone_id == "ZFIXTURE"
    error_message = "App DNS must use the platform zone by default."
  }
  assert {
    condition     = one([for action in aws_lb_listener_rule.employees["pages"].action : one(action.authenticate_cognito).session_cookie_name if action.type == "authenticate-cognito"]) == "__Host-SG1AuthSession"
    error_message = "The ALB authentication cookie must retain its host prefix."
  }
  assert {
    condition     = aws_vpc_security_group_egress_rule.alb_auth_https.from_port == 443 && aws_vpc_security_group_egress_rule.alb_auth_https.to_port == 443
    error_message = "ALB authentication requires outbound HTTPS."
  }
  assert {
    condition = (
      output.deployment.SG1_DEPLOYMENT_PROFILE == "production" &&
      alltrue([for db in aws_db_instance.postgres : db.multi_az && db.allocated_storage == 30 && db.backup_retention_period == 35]) &&
      length(aws_vpc_endpoint.interface) == 6 &&
      alltrue([for endpoint in aws_vpc_endpoint.interface : length(endpoint.subnet_ids) == 2])
    )
    error_message = "The default must retain production database and interface endpoint availability."
  }
  assert {
    condition = (
      aws_route53_resolver_firewall_rule_group_association.egress.priority > 100 &&
      aws_route53_resolver_firewall_rule_group_association.egress.priority < 9900 &&
      alltrue([for domain in aws_route53_resolver_firewall_domain_list.allowed.domains : endswith(domain, ".")]) &&
      alltrue([for domain in aws_route53_resolver_firewall_domain_list.blocked.domains : endswith(domain, ".")])
    )
    error_message = "DNS Firewall association priority must be in 101..9899 and domains must carry trailing dots to match AWS normalization."
  }
}

run "verify_rendered_iam_policies" {
  command = plan
  override_resource {
    target          = aws_s3_bucket.files
    override_during = plan
    values          = { arn = "arn:aws:s3:::prd-sg1-s3-123456789012-ap-southeast-1" }
  }
  override_resource {
    target          = aws_secretsmanager_secret.settings
    override_during = plan
    values          = { arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:prd-sg1-config-abcdef" }
  }
  override_resource {
    target          = aws_db_instance.postgres["control"]
    override_during = plan
    values          = { master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:rds-control-abcdef" }] }
  }
  override_resource {
    target          = aws_db_instance.postgres["apps"]
    override_during = plan
    values          = { master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:rds-apps-abcdef" }] }
  }
  override_resource {
    target          = aws_ecr_repository.platform["api"]
    override_during = plan
    values          = { arn = "arn:aws:ecr:ap-southeast-1:123456789012:repository/prd-sg1-api" }
  }
  override_resource {
    target          = aws_ecr_repository.platform["web"]
    override_during = plan
    values          = { arn = "arn:aws:ecr:ap-southeast-1:123456789012:repository/prd-sg1-web" }
  }
  override_resource {
    target          = aws_iam_policy.build_boundary
    override_during = plan
    values          = { arn = "arn:aws:iam::123456789012:policy/prd-sg1-build-boundary" }
  }
  override_resource {
    target          = aws_iam_role.execution
    override_during = plan
    values          = { arn = "arn:aws:iam::123456789012:role/prd-sg1-task-execution" }
  }
  override_resource {
    target          = aws_service_discovery_private_dns_namespace.apps
    override_during = plan
    values          = { arn = "arn:aws:servicediscovery:ap-southeast-1:123456789012:namespace/ns-fixture" }
  }
  override_resource {
    target          = aws_cloudwatch_log_group.control
    override_during = plan
    values          = { arn = "arn:aws:logs:ap-southeast-1:123456789012:log-group:/sg1/prd-sg1/control" }
  }
  assert {
    condition = (
      strcontains(aws_iam_role_policy.malware.policy, "events:ListTargetsByRule") &&
      strcontains(aws_iam_role_policy.malware.policy, "events:ManagedBy") &&
      !strcontains(aws_iam_role_policy.control.policy, ":operation/*") &&
      !strcontains(aws_iam_role_policy.control.policy, ":build/")
    )
    error_message = "GuardDuty and control-plane IAM policies must use valid actions and supported AWS resource ARNs."
  }
}

run "mvp_uses_smaller_databases_and_preserves_app_endpoints" {
  command = plan
  variables {
    deployment_profile = "mvp"
    db_instance_class  = "db.t4g.micro"
    instance_type      = "t3.small"
  }
  assert {
    condition = (
      output.deployment.SG1_DEPLOYMENT_PROFILE == "mvp" &&
      aws_instance.control.instance_type == "t3.small" &&
      alltrue([for db in aws_db_instance.postgres : (
        db.instance_class == "db.t4g.micro" && !db.multi_az && db.allocated_storage == 20 &&
        db.backup_retention_period == 1 && db.storage_encrypted && db.deletion_protection && !db.publicly_accessible
      )])
    )
    error_message = "The MVP must use smaller private databases and preserve encryption and deletion protection."
  }
  assert {
    condition = (
      toset(keys(aws_vpc_endpoint.interface)) == toset(["ecr.api", "ecr.dkr", "logs", "secretsmanager"]) &&
      alltrue([for endpoint in aws_vpc_endpoint.interface : (
        endpoint.subnet_ids == toset(["subnet-00000000000000003"]) && endpoint.private_dns_enabled
      )])
    )
    error_message = "The MVP must keep the four task interface endpoints in the first private subnet."
  }
}

run "onelogin_opt_in" {
  command = plan
  variables {
    enable_onelogin     = true
    onelogin_secret_arn = "arn:aws:secretsmanager:ap-southeast-1:123456789012:secret:fixture/onelogin-abcdef"
  }
  assert {
    condition     = length(data.aws_secretsmanager_secret_version.onelogin) == 1 && length(aws_cognito_identity_provider.company) == 2 && output.deployment.SG1_IDENTITY_PROVIDERS == "Entra,OneLogin"
    error_message = "Explicit opt-in must configure both providers."
  }
}

run "stage_mvp_without_entra" {
  command = plan
  variables {
    deployment_profile = "mvp"
    entra_pending      = true
    entra_secret_arn   = ""
  }
  assert {
    condition = (
      output.deployment.SG1_ENTRA_PENDING &&
      output.deployment.SG1_IDENTITY_PROVIDERS == "" &&
      length(data.aws_secretsmanager_secret_version.entra) == 0 &&
      length(aws_cognito_identity_provider.company) == 0 &&
      !aws_cognito_user_pool_client.alb.allowed_oauth_flows_user_pool_client &&
      aws_cognito_user_pool_client.alb.explicit_auth_flows == toset(["ALLOW_REFRESH_TOKEN_AUTH"])
    )
    error_message = "Staging must avoid reading the Entra secret and block sign-in."
  }
  assert {
    condition = (
      length(aws_lb_listener_rule.employees) == 0 &&
      length(aws_lb_listener_rule.signed_out) == 0 &&
      length(aws_lb_listener_rule.viewers) == 0 &&
      length(aws_lb_listener_rule.apps) == 0 &&
      one(one(aws_lb_listener.https.default_action).fixed_response).status_code == "503"
    )
    error_message = "The staged HTTPS listener must have only its fixed maintenance response."
  }
}

run "reject_entra_placeholders_on_activation" {
  command = plan
  override_data {
    target = data.aws_secretsmanager_secret_version.entra[0]
    values = { secret_string = "{\"issuer\":\"https://login.microsoftonline.com/ENTRA_SECRET_1/v2.0\",\"client_id\":\"ENTRA_SECRET_2\",\"client_secret\":\"ENTRA_SECRET_3\"}" }
  }
  expect_failures = [aws_cognito_identity_provider.company["Entra"]]
}

run "onelogin_requires_secret" {
  command = plan
  variables { enable_onelogin = true }
  expect_failures = [var.onelogin_secret_arn]
}

run "reject_overlapping_app_namespace" {
  command = plan
  variables { apps_domain = "sg1.executivecentre.net" }
  expect_failures = [var.apps_domain]
}
