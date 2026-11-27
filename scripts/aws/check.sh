#!/bin/bash
set -euo pipefail
# Read-only AWS checks; uses the deploying operator's identity, not a generated app.
config=${1:-infrastructure/aws/deployment.json}
test -f "$config" || { echo "Export: terraform -chdir=infrastructure/aws output -json deployment > infrastructure/aws/deployment.json" >&2; exit 1; }
region=$(jq -r .AWS_REGION "$config")
account=$(jq -r .SG1_AWS_ACCOUNT_ID "$config")
test "$(aws sts get-caller-identity --query Account --output text)" = "$account" || { echo "Wrong AWS account" >&2; exit 1; }
bucket=$(jq -r .SG1_S3_BUCKET "$config")
aws s3api get-public-access-block --region "$region" --bucket "$bucket" | jq -e '.PublicAccessBlockConfiguration | .BlockPublicAcls and .IgnorePublicAcls and .BlockPublicPolicy and .RestrictPublicBuckets' >/dev/null
aws s3api get-bucket-encryption --region "$region" --bucket "$bucket" | jq -e '.ServerSideEncryptionConfiguration.Rules | length > 0' >/dev/null
aws s3api get-bucket-versioning --region "$region" --bucket "$bucket" | jq -e '.Status == "Enabled"' >/dev/null
prefix=$(jq -r .SG1_AWS_PREFIX "$config")
profile=$(jq -er 'if has("SG1_DEPLOYMENT_PROFILE") then .SG1_DEPLOYMENT_PROFILE else "production" end
  | select(. == "production" or . == "mvp")' "$config")
for suffix in control apps; do
  # Use exported identifiers; older manifests used <prefix>-control/apps.
  if [[ "$suffix" == control ]]; then
    identifier=$(jq -r --arg fallback "$prefix-$suffix" '.SG1_CONTROL_RDS_IDENTIFIER // $fallback' "$config")
  else
    identifier=$(jq -r --arg fallback "$prefix-$suffix" '.SG1_PROJECT_RDS_IDENTIFIER // $fallback' "$config")
  fi
  aws rds describe-db-instances --region "$region" --db-instance-identifier "$identifier" | jq -e --arg profile "$profile" '
    .DBInstances[0] |
    .DBInstanceStatus == "available" and .PubliclyAccessible == false and .StorageEncrypted and .DeletionProtection and
    (if $profile == "mvp" then .MultiAZ == false and .BackupRetentionPeriod >= 1
     else .MultiAZ and .BackupRetentionPeriod >= 7 end)' >/dev/null
done
pool=$(jq -r '.SG1_COGNITO_ISSUER | split("/")[-1]' "$config")
client=$(jq -r .SG1_COGNITO_CLIENT_ID "$config")
pending=$(jq -er 'if has("SG1_ENTRA_PENDING") then .SG1_ENTRA_PENDING else false end | select(type == "boolean") | tostring' "$config")
if [[ "$pending" == true ]]; then
  aws cognito-idp describe-user-pool-client --region "$region" --user-pool-id "$pool" --client-id "$client" |
    jq -e '.UserPoolClient | (.AllowedOAuthFlowsUserPoolClient // false) == false and .ExplicitAuthFlows == ["ALLOW_REFRESH_TOKEN_AUTH"]' >/dev/null
  alb=$(jq -er .SG1_ALB_ARN "$config")
  listener=$(aws elbv2 describe-listeners --region "$region" --load-balancer-arn "$alb" |
    jq -er '[.Listeners[] | select(.Protocol == "HTTPS")] | select(length == 1) | .[0].ListenerArn')
  aws elbv2 describe-rules --region "$region" --listener-arn "$listener" |
    jq -e '.Rules | length == 1 and (.[0] | .IsDefault and (.Actions | length == 1 and .[0].Type == "fixed-response" and .[0].FixedResponseConfig.StatusCode == "503"))' >/dev/null
else
  providers=$(jq -ce '.SG1_IDENTITY_PROVIDERS | split(",") | select(index("Entra") != null and all(.[]; . == "Entra" or . == "OneLogin"))' "$config")
  aws cognito-idp describe-user-pool-client --region "$region" --user-pool-id "$pool" --client-id "$client" |
    jq -e --argjson expected "$providers" '(.UserPoolClient.SupportedIdentityProviders | sort) == ($expected | sort)' >/dev/null
fi
instance=$(jq -r .SG1_INSTANCE_ID "$config")
aws ec2 describe-instances --region "$region" --instance-ids "$instance" | jq -e '.Reservations[0].Instances[0] | .MetadataOptions.HttpTokens == "required" and .PublicIpAddress == null' >/dev/null
printf 'AWS account, private encrypted S3/RDS, identity configuration, and private IMDSv2 EC2 checks passed.\n'
printf 'Still required: live sign-in, upload/scan/download, isolation, build/deploy/cancel/rollback, and recovery checks in infrastructure/aws/README.md.\n'
