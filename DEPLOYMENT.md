# SG-1 deployment log

## Current status

**The Osaka AWS deployment was rolled back at the user's request.** The prerequisite stack, dedicated network, Terraform state bucket, and staged CloudShell files were removed. The live AWS verification is recorded at the end of this log. The default AWS deployment region and domain have since been switched to **Singapore (`ap-southeast-1`)** and **`executivecentre.net`** (`sg1.executivecentre.net` / `*.apps.executivecentre.net`). The ignored local Terraform inputs refer to the deleted Osaka infrastructure.

## 2026-11-10 · AWS preflight

- The AWS Console showed account `380657650122` and identity `arturaronov`. Regional inspection used Osaka (`ap-northeast-3`). Confirm the temporary provisioning role and publisher identity before using AWS from a terminal.
- Route 53 public zone `Z0849771N94SXUD2LAHI` is authoritative for `chickensoup.dev`. All four name servers matched the `.dev` parent delegation. The zone showed only its NS and SOA records. Use this zone for `sg1.chickensoup.dev` and `*.apps.chickensoup.dev`.
- Osaka's only VPC, `vpc-061f197cd87ac71b5`, had three public subnets across three Availability Zones, all on route table `rtb-059fcfd3104a13d5b` with an internet-gateway default route. No NAT gateway was visible. SG-1 needs a dedicated VPC before the module can apply its VPC-wide DNS Firewall and restricted S3 endpoint.
- The account's S3 bucket inventory and Osaka's Secrets Manager inventory were empty. Osaka ECR registry scanning was **Basic**.
- The clean `master` checkout matched the local `origin/master` reference at `e67c7b4`. The local AWS CLI could not reach STS from the sandbox, Terraform was absent from `PATH`, and the sandbox blocked the Docker daemon. Docker Buildx was installed. Live Terraform and release publishing require an approved terminal or runner.

## 2026-11-10 · Pilot sizing and cost review

The existing Terraform layout is too expensive for the requested pilot. Published Osaka on-demand rates use 730 hours per month in the estimates below. USD figures exclude tax, credits and usage charges unless specified.

| Existing cost driver | Estimate |
| --- | ---: |
| Two Multi-AZ PostgreSQL `db.t4g.medium` instances and 30 GB gp3 per instance | $311.48/month |
| Application Load Balancer with two public IPv4 addresses, before traffic-based LCU charges | $25.04/month |
| One managed NAT gateway with one public IPv4 address, before $0.062/GB processing and transfer | $48.91/month |
| **Subtotal for those three items** | **$385.43/month** |
| One continuously running x86 Fargate app at the current 0.5 vCPU and 1 GB | $22.49/month |
| Six to nine continuously running apps at that size | $135–202/month |

The subtotal excludes the EC2 control host and EBS, six interface endpoints across two AZs, logs, storage and scans, secrets, DNS Firewall, builds, model calls and other usage. In the current code, provisioning a project builds and deploys a starter app and leaves its Fargate service running, even before anyone shares the app. Light traffic does not reduce the billed time of a running task.

Sources: [Osaka RDS price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonRDS/current/ap-northeast-3/index.csv), [Osaka load balancer price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AWSELB/current/ap-northeast-3/index.csv), [Osaka EC2 price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/ap-northeast-3/index.csv), [Osaka Fargate price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonECS/current/ap-northeast-3/index.csv), [public IPv4 and NAT pricing](https://aws.amazon.com/vpc/pricing/).

### Proposed small AWS pilot

1. Keep Entra through Cognito/ALB, HTTPS, separate platform and app origins, member-only access, scan gates, upload quarantine, and private execution for generated apps. Keep the control and app PostgreSQL instances separate. Evaluate two single-AZ `db.t4g.micro` instances, each with 20 GB gp3, for $42.02/month in DB compute and base storage. Single-AZ databases lose automatic Multi-AZ failover. Keep encryption and deletion protection.
2. Compare a small, maintained NAT instance for control-plane HTTPS against a managed NAT gateway. A NAT instance needs patching, monitoring and a documented replacement procedure. Keep the control host private and verify that task security groups, endpoint policies and DNS Firewall still prevent arbitrary task egress. For the pilot, evaluate placing the required ECR API, ECR Docker, CloudWatch Logs and Secrets Manager interface endpoints in one AZ and using the existing outbound route for the control host's SSM traffic. This trades endpoint and NAT redundancy for lower fixed costs. [AWS NAT comparison](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-comparison.html)
3. Test a `t3.small` control host with 40 GB gp3, estimated at $23.70/month, with the actual Compose stack. Benchmark generated apps at 0.25 vCPU and 0.5 GB (about $11.25/month per continuously running app at current rates) before changing the default. Limit initial validation to one disposable project. For several intermittent projects, design app start and pause behavior before opening project creation. Preserve stored data and access controls across a pause.
4. The two small RDS instances, ALB, small control host and a `t4g.nano` NAT instance with a public IPv4 address and 8 GB gp3 total **about $99/month before four interface endpoints or any apps**. The regional comparison below includes those endpoints. If the ceiling is below the resulting estimate, assess a different MVP architecture and validate its generated-code isolation before provisioning.

### 2026-11-10 · MVP region selection

The user chose to stay in Osaka after reviewing this comparison. The comparison uses the same proposed pilot in each region for 730 hours per month, with two single-AZ PostgreSQL `db.t4g.micro` instances and 20 GB gp3 each, a `t3.small` control host with 40 GB gp3, a `t4g.nano` NAT instance with 8 GB gp3 and one public IPv4 address, a public ALB with two public IPv4 addresses, and four interface endpoints in one AZ.

| Region | Modeled fixed cost, USD/month | Each small app running full time |
| --- | ---: | ---: |
| Singapore (`ap-southeast-1`) | $137.08 | $11.25 |
| Osaka (`ap-northeast-3`) | $140.00 | $11.25 |
| Tokyo (`ap-northeast-1`) | $140.00 | $11.25 |

Singapore saves $2.92/month, mainly because interface endpoints cost $0.013 per endpoint-hour in Singapore and $0.014 in Osaka and Tokyo. The small PostgreSQL and Fargate rates are identical across the three regions. The current Linux CodeBuild size also has the same list price of $0.005 per build minute in all three. The estimates exclude traffic and ALB capacity charges, builds, storage and logs outside the listed disks, scans, DNS Firewall usage, model calls, and tax. The smaller task size still needs testing. [AWS CodeBuild price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/CodeBuild/current/region_index.json)

Sources: [AWS Singapore EC2 price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/ap-southeast-1/index.csv), [AWS Singapore RDS price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonRDS/current/ap-southeast-1/index.csv), [AWS Singapore ALB price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AWSELB/current/ap-southeast-1/index.csv), [AWS Singapore Fargate price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonECS/current/ap-southeast-1/index.csv), [Singapore endpoint rates](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonVPC/current/ap-southeast-1/index.csv), [Osaka endpoint rates](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonVPC/current/ap-northeast-3/index.csv), [Tokyo endpoint rates](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonVPC/current/ap-northeast-1/index.csv).

Use Osaka for the MVP's Terraform region, Entra secret and Cognito callback. Use the Osaka inventory above for Gate A and verify the selected DB classes and service quotas there. The Route 53 hosted zone and its public delegation are global. This update changed the deployment log only.

### Database recovery by environment

- **MVP.** Database backups are optional. An MVP without backups must use disposable data because a storage failure or an accidental write can make it unrecoverable. This is a separate decision from state-bucket versioning and infrastructure deletion protection. If the MVP uses RDS, short retention can fit within the regional backup storage allowance. Skipping backups does not remove the RDS instance or disk charges. [RDS backup storage allowance](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_WorkingWithAutomatedBackups.html)
- **Production.** Require automated database backups, approved retention, and a successful restore rehearsal against the agreed recovery objectives. The existing Terraform production default retains 35 days of backups and requires a final snapshot.

### Gates and remaining inputs

- **Gate A — prerequisites.** Review the pilot layout, recurring costs, and availability tradeoffs. Identify the network and operations owner, approved AWS roles and terminal/runner, and the Entra owner and initial administrator. Approve the dedicated network, encrypted versioned S3 state bucket with native locking, scoped roles, and the Entra setup. Enter real credentials privately. OneLogin remains optional and disabled.
- **Gate B — infrastructure.** Review and approve the saved Terraform plan from the clean deployment revision and scoped identity. Record the resource, IAM, network, DNS and cost changes before applying.
- **Gate C — release.** Bootstrap the administrator using the Cognito subject. Approve the release and SSM installation. Verify digest-pinned images and record the release checksum.
- **Gate D — acceptance.** Verify live Entra sign-in, host-only cookies, member-only versus public access, quarantine and clean uploads, and app builds and isolation. Before production onboarding, verify database and host recovery.

The user authorized automatic fixes for bugs found during live deployment. Record each fix, revision, verification result, and deployment outcome in this file. Obtain separate approval for changes outside the reviewed deployment scope, including additional charges and security or destructive infrastructure changes.

No cloud changes, code changes, plan, release or live tests were performed in the sizing review. See [the AWS setup runbook](infrastructure/aws/docs/SETUP.md) for the execution steps.

## 2026-11-10 · Deployment started locally

- Added an opt-in `mvp` Terraform profile and [Osaka input template](infrastructure/aws/mvp.tfvars.example). It selects a `t3.small` control host and two `db.t4g.micro` PostgreSQL instances. The MVP uses single-AZ RDS with 20 GB per instance and one day of automated backup retention within the published regional allowance. Short retention also avoids the outage AWS documents when switching between zero and nonzero retention. The default production profile retains Multi-AZ and 35 days. [AWS RDS retention behavior](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_WorkingWithAutomatedBackups.BackupRetention.html)
- Kept four task interface endpoints in the first private subnet for the MVP, with SSM reaching AWS over the private control host's outbound NAT path. Production retains six endpoints across the supplied private subnets. Both profiles keep the restricted S3 endpoint, DNS Firewall, private control and application workloads, database separation and encryption, and deletion protection.
- Added the profile to the deployment manifest and the post-apply metadata check. Older manifests are validated as production. Added offline coverage for the two infrastructure profiles. Kept the current 0.5 vCPU and 1 GB app task size pending live measurement.
- Downloaded the repository-pinned Terraform 1.13.5 to a temporary directory and verified its published SHA-256 checksum. Used the cached, lockfile-pinned AWS provider to validate offline. Terraform formatting, configuration validation, all five mocked Terraform tests, shell syntax, and five mocked post-apply check cases passed. The default sandbox could not start the provider, so offline validation ran outside the sandbox with the remote backend disabled.
- These changes are local and uncommitted. No AWS resources were provisioned, no live Terraform plan was created, and no release was published. The live prerequisites and role remain open.

### Gate A prerequisite scope

| Item | Proposed Osaka prerequisite |
| --- | --- |
| Network | A new `sg1-prod` VPC in account `380657650122`, with DNS support and hostnames enabled. Proposed CIDR `10.84.0.0/16`, subject to the network owner's overlap check. Use public `10.84.0.0/24` and private `10.84.10.0/24` in `ap-northeast-3a`, plus public `10.84.1.0/24` and private `10.84.11.0/24` in `ap-northeast-3b`. Use an internet gateway for public routes. Only the first private subnet needs a NAT route because it hosts the control plane. |
| Outbound NAT | For the lowest priced reviewed layout, use one `t4g.nano` NAT instance with 8 GB encrypted gp3 in the first public subnet. Limit forwarding to TCP 443 from the control subnet, with no inbound Internet traffic or SSH. Give a public IPv4 only to the NAT appliance. This requires an explicit exception to the runbook's public EC2 IP restriction, plus a patching and replacement owner. The managed alternative is one public NAT gateway in the same subnet. Either option gives the MVP a single-AZ outbound dependency. |
| State | Create an Osaka state bucket, proposed name `sg1-prod-state-380657650122-ap-northeast-3` subject to availability. Block public access, enforce TLS, encrypt and version the bucket, and scope state access to `sg1/production.tfstate` and its `.tflock` object. |
| Identity | Identify the temporary provisioning role, release publisher and secret operator. The Entra owner registers the approved pilot app and privately populates the Osaka Secrets Manager entry `sg1-prod/entra`. The proposed Entra callback is `https://sg1-prod-380657650122.auth.ap-northeast-3.amazoncognito.com/oauth2/idpresponse`. Identify the initial SG-1 administrator now and retrieve their immutable Cognito subject after federation. |
| DNS | Reuse verified zone `Z0849771N94SXUD2LAHI`. The application ALB aliases and ACM records belong in the Gate B plan. |

At 730 hours per month, the proposed NAT instance costs about **$8.36/month** including IPv4 and disk, plus applicable transfer and CPU charges. The managed gateway costs about **$48.91/month** including IPv4, plus processing and transfer. With one continuously running app at its current size, the modeled MVP is **about $162.49/month** with the NAT instance or **$203.04/month** with the managed gateway, before the usage charges excluded above. Six to nine continuously running projects would add **$135–202/month** to the corresponding base before usage. Start live validation with one disposable project.

After Gate A, fill an ignored `mvp.tfvars` from the template and `backend.hcl` from the reviewed state settings. Confirm the temporary role and account, initialize the approved S3 backend, and save a plan with `terraform -chdir=infrastructure/aws plan -var-file=mvp.tfvars -out=mvp.tfplan`. Review a redacted plan and cost summary at Gate B.

## 2026-11-10 · Continued deployment and AWS access

- The user directed work to continue without additional approval requests. Keep the deployment gates as verification checkpoints for the chosen Osaka MVP. Private Entra entry and AWS sign-in still require their respective account owners.
- The local AWS CLI profile `personal` authenticated to account `380657650122` as IAM user `artur`. A temporary session for that user received IAM denials for CloudFormation, VPC inspection and VPC creation dry-run, S3 inventory, and Secrets Manager inventory. The local session files were removed. The other working local profile pointed to a different account.
- Osaka CloudShell authenticated as the account root. Its role inventory showed no scoped operator role for this deployment. The console session was used for read-only checks. CloudShell also confirmed that PostgreSQL 17 with gp3 is orderable on `db.t4g.micro` in Osaka.
- Prepared [the Osaka prerequisite CloudFormation template](infrastructure/aws/mvp-prerequisites.yaml). It declares the dedicated VPC and four subnets, a burst-capped `t4g.nano` NAT appliance with IMDSv2 and an encrypted volume, and the retained, encrypted, versioned, TLS-only state bucket. The NAT appliance accepts TCP 443 only from the first private subnet. The second private subnet uses the application's private endpoints once Terraform creates them. The CloudFormation stack has no IAM resources. No billable SG-1 resources were created.
- The template passed AWS CloudFormation linting for Osaka and the embedded NAT setup passed `bash -n`. Its resource creation and forwarding behavior still need live verification.

The AWS account owner needs to make a temporary scoped provisioning session available in account `380657650122`. The role must cover the prerequisite stack and underlying EC2 and S3 operations, the Terraform state access, and the reviewed Terraform provisioning permissions. See [operator IAM scopes](infrastructure/aws/docs/IAM.md). The Entra owner still needs to privately create the tenant app and populate `sg1-prod/entra` before the platform Terraform plan can run. The initial administrator completes federation after the platform infrastructure is up.

Once the scoped session is available, verify its account and ARN using STS. Create and inspect the `sg1-mvp-prerequisites` change set in Osaka using the local template, then execute it. Verify stack completion, look for `SG1_NAT_READY` in the NAT instance's boot diagnostics, and test outbound HTTPS from the control subnet. Verify the state bucket's policy and use the stack outputs to fill the Terraform inputs above.

## 2026-11-10 · Osaka foundation provisioned

- After the user directed end-to-end execution, used the authenticated AWS CloudShell session in account `380657650122` for the network and state bootstrap. Confirmed the caller was the existing console root session. Kept IAM changes and hourly resources out of this change set.
- Made NAT opt-in in [the prerequisite template](infrastructure/aws/mvp-prerequisites.yaml). Linted the revised template for Osaka, verified the transferred template's SHA-256, and checked the `osaka-network-state` change set before executing it. Stack `sg1-mvp-prerequisites` reached `CREATE_COMPLETE` with `EnableNat=false`.
- Verified that the state bucket has all public-access blocks enabled, AES256 encryption, versioning, and a TLS-only policy. Both private route tables have only their VPC-local route. Both private subnets have public IPv4 assignment disabled. The stack contains no EC2 instances or IAM resources.
- Saved the verified outputs into ignored, mode-0600 `infrastructure/aws/backend.hcl` and `infrastructure/aws/mvp.tfvars`. Terraform's state key is `sg1/production.tfstate` with native S3 locking. The Entra secret ARN is pending. No Terraform plan, image push, application deployment, or DNS change has occurred.
- Opened the Microsoft Entra admin center in the in-app browser. Microsoft requires an interactive sign-in to an authorized work or school tenant. The tab is available for sign-in. Use the tenant-specific application and the callback documented above once authenticated.
- Verified the Docker daemon and Buildx AMD64 support. Both Linux AMD64 release builds passed with cache-only output. Terraform formatting, deployment script syntax, and the ignored input files' permissions also passed their local checks.

| Verified AWS output | Value |
| --- | --- |
| VPC | `vpc-03a41dc2729f0737a` |
| Public subnets, Osaka 3a and 3b | `subnet-07b2c4321f1f83ca8`, `subnet-0af7c5d7733dacb8c` |
| Private subnets, Osaka 3a and 3b | `subnet-0637f56791857c5a9`, `subnet-05fb0b15327c8553a` |
| Private route tables, Osaka 3a and 3b | `rtb-0716a5c04874503fc`, `rtb-0732f17c8d31c1fdb` |
| Terraform state bucket | `sg1-prod-state-380657650122-ap-northeast-3` |

Resume cloud provisioning through the existing prerequisite stack when scoped AWS access is available. The Entra staging steps below supersede the requirement to supply the real secret before the infrastructure plan.

## 2026-11-10 · Entra placeholders retained for staging

- Left [the Entra example](scripts/aws/entra.json.example) unchanged. `ENTRA_SECRET_1` is the tenant ID in the issuer URL, `ENTRA_SECRET_2` is the application client ID, and `ENTRA_SECRET_3` is the client secret value. The user will enter the real values privately after staging.
- Set `entra_pending=true` in the Osaka MVP inputs. In this mode Terraform creates the Cognito pool, domain and inactive OAuth client without reading the Entra secret or registering an IdP. HTTPS serves a fixed 503 on every path, with no forwarding rules. The regular configuration requires real Entra values, rejects the literal placeholders, and restores authenticated employee routing.
- The AWS verification script checks the staged Cognito client and HTTPS listener. The release boot script requires the updated activation manifest. The initial administrator's Cognito subject is required before the first application boot, so that account creation can assign the intended privileges.
- Configuration validation, all seven offline Terraform cases, shell syntax, and four mocked AWS verification cases passed. This included rejecting placeholder values during activation and rejecting a staged listener that forwards traffic.
- Ran a live Terraform plan in Osaka CloudShell using the live S3 backend and native state locking. The first attempt found a missing unpacked Linux checksum in the AWS provider lockfile. Generated the signed `linux_amd64` checksum with Terraform's provider lock command, kept AWS provider 6.72.0 pinned, and added the verified hash to the repository.
- The retried plan succeeded with **88 to add, 0 to change, and 0 to destroy**. The saved plan showed an HTTPS 503 response, zero forwarding rules, and zero external identity providers. It includes three new scoped IAM runtime roles for the control host, ECS task execution, and GuardDuty malware scanning. The plan ran under the existing CloudShell console session. Applying it requires a scoped provisioning session with IAM permissions. NAT and the platform stack were left unapplied. The saved plan remains private in the temporary CloudShell directory and can be regenerated from the checked inputs.

Once infrastructure staging and release publishing are done, the user creates the tenant app with the Osaka callback above and privately populates `sg1-prod/entra` using the example field names. Set the real `entra_secret_arn` in the ignored MVP inputs and set `entra_pending=false`. Apply the activation plan, export a fresh manifest, complete initial Entra federation, and configure the approved administrator's Cognito subject and encryption key before boot. Then run live sign-in, access and upload checks.

## 2026-11-10 · Apply access rechecked

- Confirmed the saved Osaka plan is still available in private CloudShell storage and still shows 88 additions with no changes or deletions. The prerequisite stack is `CREATE_COMPLETE` with NAT disabled.
- The local `personal` AWS profile still authenticates as IAM user `artur` and is denied VPC inspection. CloudShell still authenticates as the account root. A scoped provisioning session can apply directly. Applying from the browser requires action-time confirmation for creating the `sg1-prod-control`, `sg1-prod-task-execution`, and `sg1-prod-malware-scanner` IAM roles and their policies.
- The proposed apply and NAT update would bring the staged platform to about US$140/month in fixed charges before usage. The staged HTTPS listener remains locked until Entra activation. No resources changed during this access recheck.

## 2026-11-10 · AWS rollback requested

- The user requested reversal of the AWS changes. Verified that the agent-created Osaka stack `sg1-mvp-prerequisites` is still `CREATE_COMPLETE`, with NAT disabled. The dedicated VPC has zero network interfaces and zero endpoints.
- The retained state bucket `sg1-prod-state-380657650122-ap-northeast-3` contains only one Terraform plan lock version and its delete marker. It contains no Terraform state or application data, and has zero incomplete multipart uploads.
- The rollback scope is the prerequisite stack and its dedicated network, the retained bucket and those two lock entries, and the SG-1 files staged in CloudShell. The existing AWS console session is the account root. Permanent deletion through the browser is pending action-time confirmation. The AWS inventory checks were read-only.

## 2026-11-10 · AWS rollback completed

- The user confirmed the AWS rollback. Deleted the agent-created `sg1-mvp-prerequisites` stack in account `380657650122`, region `ap-northeast-3`, through the existing CloudShell session. CloudFormation reported `DELETE_COMPLETE`.
- Verified the retained state bucket still had exactly the two recorded lock entries. Removed that lock version and delete marker by version ID, verified that the bucket was empty, and deleted it.
- Removed the verified SG-1 upload archive, Terraform plan directory, and CloudFormation staging directory from CloudShell.
- The final AWS checks returned zero matching SG-1 VPCs, zero matching state buckets, and zero staged CloudShell paths. The original default VPC and the `chickensoup.dev` NS and SOA records were present. CloudFormation retains the historical record of the deleted stack.
