# Identity-provider client secrets live in Secrets Manager, never tfvars.
# Terraform still stores provider configuration in state: encrypt and restrict it.
data "aws_secretsmanager_secret_version" "entra" {
  count     = var.entra_pending ? 0 : 1
  secret_id = var.entra_secret_arn
}
data "aws_secretsmanager_secret_version" "onelogin" {
  count     = var.enable_onelogin ? 1 : 0
  secret_id = var.onelogin_secret_arn
}
locals {
  enabled_identity_providers = toset(concat(var.entra_pending ? [] : ["Entra"], var.enable_onelogin ? ["OneLogin"] : []))
  apps_zone_id               = var.apps_hosted_zone_id != "" ? var.apps_hosted_zone_id : var.hosted_zone_id
  idps = merge(var.entra_pending ? {} : { Entra = jsondecode(data.aws_secretsmanager_secret_version.entra[0].secret_string) },
  var.enable_onelogin ? { OneLogin = jsondecode(data.aws_secretsmanager_secret_version.onelogin[0].secret_string) } : {})
}
resource "aws_cognito_user_pool" "employees" {
  name                = "${var.name}-employees"
  deletion_protection = "ACTIVE"
  user_pool_tier      = "PLUS"
  admin_create_user_config { allow_admin_create_user_only = true }
  user_pool_add_ons { advanced_security_mode = "ENFORCED" }
  lifecycle { prevent_destroy = true }
}
resource "aws_cognito_identity_provider" "company" {
  for_each      = local.enabled_identity_providers
  user_pool_id  = aws_cognito_user_pool.employees.id
  provider_name = each.value
  provider_type = "OIDC"
  provider_details = {
    oidc_issuer               = local.idps[each.value].issuer
    client_id                 = local.idps[each.value].client_id
    client_secret             = local.idps[each.value].client_secret
    authorize_scopes          = "openid email profile"
    attributes_request_method = "GET"
  }
  attribute_mapping = { email = "email", name = "name" }
  lifecycle {
    precondition {
      condition = each.key != "Entra" || alltrue([
        for value in [local.idps[each.key].issuer, local.idps[each.key].client_id, local.idps[each.key].client_secret] :
        trimspace(value) != "" && !strcontains(value, "ENTRA_SECRET_")
      ])
      error_message = "Replace the Entra placeholders in Secrets Manager before enabling sign-in."
    }
  }
}
resource "aws_cognito_user_pool_client" "alb" {
  name                                 = "${var.name}-alb"
  user_pool_id                         = aws_cognito_user_pool.employees.id
  generate_secret                      = true
  supported_identity_providers         = var.entra_pending ? ["COGNITO"] : [for provider in aws_cognito_identity_provider.company : provider.provider_name]
  explicit_auth_flows                  = var.entra_pending ? ["ALLOW_REFRESH_TOKEN_AUTH"] : null
  allowed_oauth_flows_user_pool_client = !var.entra_pending
  allowed_oauth_flows                  = var.entra_pending ? null : ["code"]
  allowed_oauth_scopes                 = var.entra_pending ? null : ["openid", "email", "profile"]
  callback_urls                        = var.entra_pending ? null : ["https://${var.domain}/oauth2/idpresponse"]
  logout_urls                          = var.entra_pending ? null : ["https://${var.domain}/signed-out"]
  prevent_user_existence_errors        = "ENABLED"
}
resource "aws_cognito_user_pool_domain" "employees" {
  domain       = "${var.name}-${local.account}"
  user_pool_id = aws_cognito_user_pool.employees.id
}
resource "aws_acm_certificate" "ingress" {
  domain_name               = var.domain
  subject_alternative_names = ["*.${var.apps_domain}"]
  validation_method         = "DNS"
  tags                      = { Name = "${var.name}-acm" }
  lifecycle { create_before_destroy = true }
}
resource "aws_route53_record" "validation" {
  for_each        = { for record in aws_acm_certificate.ingress.domain_validation_options : record.domain_name => record }
  zone_id         = each.key == var.domain ? var.hosted_zone_id : local.apps_zone_id
  name            = each.value.resource_record_name
  type            = each.value.resource_record_type
  records         = [each.value.resource_record_value]
  ttl             = 60
  allow_overwrite = true
}
resource "aws_acm_certificate_validation" "ingress" {
  certificate_arn         = aws_acm_certificate.ingress.arn
  validation_record_fqdns = [for record in aws_route53_record.validation : record.fqdn]
}
