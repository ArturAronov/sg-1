# Set up SG-1 in the AWS Console

This guide uses the **AWS website UI** to deploy SG-1 at **https://sg1.executivecentre.net**. You do not need AWS CLI, Terraform, CloudShell, SSH, or a terminal on your computer. You will select settings, copy IDs, upload files, and start the application through console buttons.

**No AWS changes were made while preparing this guide.** The creation, configuration and release actions below are instructions for a future deployment and can incur charges.

Use **account `949519472813` — The Executive Centre (Central) Ltd**, in **Asia Pacific (Singapore), `ap-southeast-1`**. Check the account menu and region selector before starting. IAM and Route 53 are global services.

**Reuse first:** before every Create action, look for a suitable existing resource. Keep its ID and existing name. Use **`prd-sg1-xxx`** for new resources. Reusing a resource means checking its configuration and ownership, not merely finding a similar name. The runtime retains its fixed log paths and generated `sg1-app-*` workload names; keep those application-defined formats.

## How to follow this guide

Use the console search box at the top of AWS to open the service named in each step. Keep a private worksheet of the IDs and ARNs you collect. An **ARN** is AWS's full address for a resource; copy it from the resource's details page.

Some steps include JSON to paste into an AWS form. JSON is configuration, not a terminal command. Replace each `REPLACE_...` value in a private copy before saving it. Keep quotes, commas and brackets intact. Secret values belong in the company vault and Secrets Manager, never in this document or chat.

The application scripts still automate image building and installation, but **you start them through CodeBuild and Systems Manager UI**. You do not run the scripts on your own computer. The small console-support files listed below must be included in the reviewed repository revision before you start a release.

Do not mix this manual console deployment with a Terraform deployment managing the same resources. If an existing resource is owned by Terraform or CloudFormation, its owner must agree how it will be managed before you edit it. This console route does **not** require creating a Terraform state bucket.

### Checklist

- [ ] [1. Sign in and record what already exists](#1-sign-in-and-record-what-already-exists).
- [ ] [2. Select or create the network](#2-select-or-create-the-network).
- [ ] [3. Select or create the security groups](#3-select-or-create-the-security-groups).
- [ ] [4. Select or create the two databases](#4-select-or-create-the-two-databases).
- [ ] [5. Select or create storage and application settings](#5-select-or-create-storage-and-application-settings).
- [ ] [6. Prepare image repositories, logs and app discovery](#6-prepare-image-repositories-logs-and-app-discovery).
- [ ] [7. Configure the service roles](#7-configure-the-service-roles).
- [ ] [8. Finish private endpoints, DNS restrictions and upload scanning](#8-finish-private-endpoints-dns-restrictions-and-upload-scanning).
- [ ] [9. Register or reuse company Microsoft sign-in](#9-register-or-reuse-company-microsoft-sign-in).
- [ ] [10. Configure Cognito](#10-configure-cognito).
- [ ] [11. Select or request the HTTPS certificate](#11-select-or-request-the-https-certificate).
- [ ] [12. Select or launch the private EC2 server](#12-select-or-launch-the-private-ec2-server).
- [ ] [13. Configure the load balancer](#13-configure-the-load-balancer).
- [ ] [14. Add the SG-1 DNS records](#14-add-the-sg-1-dns-records).
- [ ] [15. Set the first administrator](#15-set-the-first-administrator).
- [ ] [16. Complete and upload the deployment details](#16-complete-and-upload-the-deployment-details).
- [ ] [17. Build and publish using CodeBuild](#17-build-and-publish-using-codebuild).
- [ ] [18. Install using Systems Manager](#18-install-using-systems-manager).
- [ ] [19. Verify the deployment](#19-verify-the-deployment).

## 1. Sign in and record what already exists

1. Open the AWS Console and complete your normal company sign-in and MFA.
2. Open the account menu. Confirm **`949519472813`**. Select **Asia Pacific (Singapore)** in the region menu.
3. Confirm you can open VPC, EC2, RDS, S3, IAM, Cognito, CodeBuild, Systems Manager and Route 53. If access is denied, ask the AWS administrator for the necessary console access using the [permission reference](infrastructure/aws/docs/IAM.md). Keep the account's MFA protection enabled.
4. Have the company DNS owner and Microsoft Entra administrator available for the domain and sign-in steps.
5. Open **Billing and Cost Management → Budgets**. Reuse a suitable budget and its alerts. If missing, create a monthly cost budget named **`prd-sg1-budget`**, using the company-approved amount and alert recipients. An alert does not stop spending.

This architecture includes two Multi-AZ databases, a private EC2 server, an ALB, NAT gateways, private endpoints, Cognito Plus, scanning and running generated apps. Review those recurring charges in the [AWS Pricing Calculator](https://calculator.aws/) before creating resources.

### Existing settings already checked

Read-only inspection on **27 November 2026** found:

| Item                      | Verified observation                                                                             | Action                                                                      |
| ------------------------- | ------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------- |
| Company domain            | Existing public `executivecentre.net` zone, ID **`Z1XGLINX435DU2`**                              | Reuse it. Do not register another domain or create a duplicate zone.        |
| Public DNS delegation     | Public nameservers match that zone                                                               | Keep the existing delegation.                                               |
| SG-1 DNS names            | Neither `sg1.executivecentre.net` nor `*.apps.executivecentre.net` appeared among its 50 records | Recheck before adding records.                                              |
| Singapore VPCs            | Eight existing VPCs; none named for SG-1                                                         | Review suitability and ownership before selecting one.                      |
| Singapore security groups | 113 groups; searching all properties for `sg1` found no match                                    | Existing groups are present, but none has been confirmed suitable for SG-1. |
| Other resources           | Buckets, certificates, roles, secrets and build projects were not fully inventoried              | Inspect the console before creating them. Unknown does not mean missing.    |

The company production VPC **`etg-corp-prd-172.31.8.0`**, ID **`vpc-0d5da56a`**, exists. It is **not preselected** for this deployment: SG-1's DNS restrictions apply across its entire VPC, and that production network serves other workloads.

### Reuse worksheet

For each resource below, write down **existing or new**, its ID/ARN, its owner, and the reason it is suitable. Do not rename shared resources to match the new naming convention.

| Resource                                       | Where to inspect                                                                           |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------ |
| VPC, subnets, route tables, NAT and endpoints  | VPC → Your VPCs → select VPC → Resource map; also Endpoints                                |
| Security groups and their rules                | EC2 → Security Groups → select group → Inbound rules / Outbound rules                      |
| Databases and database subnet/parameter groups | RDS → Databases / Subnet groups / Parameter groups                                         |
| Private file bucket                            | S3 → Buckets → select bucket → Properties / Permissions                                    |
| Certificates                                   | Certificate Manager → List certificates → inspect names, region and status                 |
| IAM roles/policies and attached workloads      | IAM → Roles / Policies → inspect permissions and trust relationships                       |
| Company sign-in configuration                  | Cognito → User pools; Entra → App registrations                                            |
| Secrets                                        | Secrets Manager → inspect names and owners; retrieve values privately only when authorized |
| Release project and source connection          | CodeBuild → Build projects; Developer Tools → Settings → Connections                       |

**Check:** You have the right account and region, a budget owner, and a reuse worksheet. No resource should be duplicated simply to give it a new name. Resources already managed by another deployment need their owner's agreement before reuse or modification.

## 2. Select or create the network

A **VPC** is a private network. A **subnet** is one part of that network. An **Availability Zone (AZ)** is one AWS location within the region. This setup needs public and private subnets in two different AZs.

**Reuse:** choose an existing dedicated network only if it already meets the requirements below. Keep its existing subnets, NAT gateways, routes and IDs. Because the DNS firewall is VPC-wide, a shared company VPC requires an approved isolation design before selection.

**If missing:** open **VPC → Create VPC → VPC and more**. Set:

| Field                            | Value                                                              |
| -------------------------------- | ------------------------------------------------------------------ |
| Name tag auto-generation         | On; enter `prd-sg1`                                                |
| IPv4 CIDR                        | `10.84.0.0/16`, after the network owner confirms no overlap        |
| IPv6                             | None                                                               |
| Tenancy                          | Default                                                            |
| Availability Zones               | 2                                                                  |
| Public subnets                   | 2                                                                  |
| Private subnets                  | 2                                                                  |
| NAT gateways                     | One managed public NAT gateway per AZ                              |
| VPC endpoints                    | None at this step; reuse/create the restricted endpoints in step 8 |
| DNS resolution and DNS hostnames | Both enabled                                                       |

Review the preview and click **Create VPC**. Wait for completion. This uses the [AWS VPC creation wizard](https://docs.aws.amazon.com/vpc/latest/userguide/create-vpc.html).

In **Resource map**, record the VPC ID, two public subnet IDs and two private subnet IDs. Label them **Public A, Public B, Private A, Private B**, keeping A/B aligned by AZ. For each private subnet, open its **Route table** tab and record that route table ID too.

**Check:** Public subnets have an internet-gateway route. Each private subnet has an outbound NAT route; NAT gateways are Available. Private subnet public-IP auto-assignment is disabled. VPC DNS resolution and hostnames are enabled. The trusted server will use Private A; generated apps will use both private subnets.

## 3. Select or create the security groups

Security groups are network allowlists. Reuse an existing group only after comparing **both inbound and outbound rules**, its VPC and its attached workloads. A group used for an unrelated company app is not automatically suitable for SG-1.

Keep these six roles separate. For a suitable existing group, record its ID under the corresponding role. If missing, open **EC2 → Security Groups → Create security group**, choose the selected VPC and use the new name below. Create all missing groups first so they can reference each other's IDs.

| Role                   | New group name           |
| ---------------------- | ------------------------ |
| Public entry point     | `prd-sg1-sg-alb`         |
| Trusted SG-1 server    | `prd-sg1-sg-control`     |
| Generated apps         | `prd-sg1-sg-apps`        |
| SG-1 database          | `prd-sg1-sg-rds-control` |
| Generated-app database | `prd-sg1-sg-rds-apps`    |
| Private AWS endpoints  | `prd-sg1-sg-endpoints`   |

For **new groups**, start with no inbound rules and remove the automatically added **All traffic → `0.0.0.0/0`** outbound rule. Then use **Edit inbound rules / Edit outbound rules → Add rule** to enter the tables below. Select **Custom TCP** for the numeric ports. For group sources/destinations, select the actual `sg-...` ID from your worksheet.

### Inbound rules

| Group            | TCP port | Source        |
| ---------------- | -------- | ------------- |
| ALB              | 80       | `0.0.0.0/0`   |
| ALB              | 443      | `0.0.0.0/0`   |
| Control          | 42069    | ALB group     |
| Control          | 8081     | ALB group     |
| Apps             | 8080     | Control group |
| Control database | 5432     | Control group |
| Apps database    | 5432     | Control group |
| Apps database    | 5432     | Apps group    |
| Endpoints        | 443      | Control group |
| Endpoints        | 443      | Apps group    |

### Outbound rules

| Group                        | TCP port | Destination                                                                            |
| ---------------------------- | -------- | -------------------------------------------------------------------------------------- |
| ALB                          | 42069    | Control group                                                                          |
| ALB                          | 8081     | Control group                                                                          |
| ALB                          | 443      | `0.0.0.0/0`, for Cognito authentication                                                |
| Control                      | 443      | `0.0.0.0/0`, for approved AWS/provider HTTPS traffic                                   |
| Control                      | 8080     | Apps group                                                                             |
| Control                      | 5432     | Control database group                                                                 |
| Control                      | 5432     | Apps database group                                                                    |
| Apps                         | 5432     | Apps database group                                                                    |
| Apps                         | 443      | Endpoints group                                                                        |
| Apps                         | 443      | Singapore S3 managed prefix list; add this after step 8 creates/reuses the S3 endpoint |
| Database and endpoint groups | —        | No additional initiating outbound connections required                                 |

Return traffic is tracked by security groups. Do not add broad outbound rules to make return traffic work. Do not add SSH, public PostgreSQL, unrestricted app egress, or a permissive extra group. For reused groups, do not remove rules needed by existing attached workloads; if the group cannot satisfy SG-1's boundaries without affecting them, it is not suitable for this role.

**Check:** The IDs are recorded, all six roles have the intended rules, and generated apps cannot initiate traffic to the control server or its database. The [network reference](infrastructure/aws/docs/NETWORK.md) contains the implementation's full isolation details.

## 4. Select or create the two databases

SG-1 needs **two separate PostgreSQL instances**. Reuse existing SG-1 instances only after confirming their data ownership, initial database names, credentials, TLS and network boundaries. Do not point this deployment at another application's production database.

1. In **RDS → Subnet groups**, reuse a suitable group covering Private A and Private B. If missing, choose **Create DB subnet group**, name it **`prd-sg1-rds-subnets`**, choose the selected VPC and add both private subnets/AZs.
2. In **RDS → Parameter groups**, reuse a suitable PostgreSQL 17 parameter group, or create **`prd-sg1-rds-parameters`**, family **`postgres17`**, type **DB Parameter Group**. Edit **`rds.force_ssl`** to **`1`**.
3. Open **RDS → Databases → Create database → Standard create** and create each missing instance with these settings:

| Field                                                 | SG-1 database                         | Generated-app database                |
| ----------------------------------------------------- | ------------------------------------- | ------------------------------------- |
| Engine                                                | PostgreSQL 17                         | PostgreSQL 17                         |
| Template                                              | Production                            | Production                            |
| Availability                                          | Multi-AZ DB **instance** with standby | Multi-AZ DB **instance** with standby |
| DB instance identifier                                | `prd-sg1-rds-control`                 | `prd-sg1-rds-apps`                    |
| Master username                                       | `sg1admin`                            | `sg1admin`                            |
| Credentials management                                | Managed in AWS Secrets Manager        | Managed in AWS Secrets Manager        |
| Instance class                                        | `db.t4g.medium`                       | `db.t4g.medium`                       |
| Storage                                               | Encrypted gp3, 30 GiB                 | Encrypted gp3, 30 GiB                 |
| Storage autoscaling maximum                           | 200 GiB                               | 200 GiB                               |
| VPC / subnet group                                    | Selected VPC / private subnet group   | Same                                  |
| Public access                                         | **No**                                | **No**                                |
| Security group                                        | Control database group only           | Apps database group only              |
| Port                                                  | 5432                                  | 5432                                  |
| Initial database name, under Additional configuration | **`sg1`**                             | **`sg1_apps`**                        |
| Parameter group                                       | The PostgreSQL 17 group above         | Same                                  |
| Automated backup retention                            | 35 days                               | 35 days                               |
| Automatic minor upgrades                              | Enabled                               | Enabled                               |
| Deletion protection                                   | Enabled                               | Enabled                               |
| Log exports                                           | PostgreSQL and upgrade                | PostgreSQL and upgrade                |

Do not choose Aurora or a Multi-AZ DB **cluster**; the current application expects ordinary PostgreSQL DB instances. Deselect any default security group the wizard adds. Use company-approved maintenance/backup windows and review the price before clicking **Create database**. See [RDS console creation](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_CreateDBInstance.html).

Wait for both instances to become **Available**. On each instance's details page, copy its **Endpoint hostname** (without `https://` or `:5432`) and the ARN of its **RDS-managed master secret**. Do not copy the password into the worksheet. Keep the control and apps values clearly labelled.

**Check:** Both instances are private, encrypted and Multi-AZ, with the correct group and initial database name. A newly created instance uses the SSL-enforcing parameter group. If a reused instance requires a reboot to apply a parameter change, schedule it with its owner rather than restarting it without a plan.

## 5. Select or create storage and application settings

### Private application bucket

Reuse a compatible SG-1 bucket, preserving its existing objects and name. If missing, open **S3 → Create bucket**:

| Field               | Value                                    |
| ------------------- | ---------------------------------------- |
| Bucket type         | General purpose                          |
| Region              | Singapore                                |
| New bucket name     | `prd-sg1-s3-949519472813-ap-southeast-1` |
| Object Ownership    | Bucket owner enforced; ACLs disabled     |
| Block Public Access | All four settings enabled                |
| Bucket Versioning   | Enabled                                  |
| Default encryption  | SSE-S3                                   |

In **Management → Lifecycle rules**, reuse or create **`prd-sg1-build-source-expiry`** scoped only to prefix **`builds/`**. Expire current versions after one day and noncurrent versions after one day. Do not apply that rule to uploads, releases or the entire bucket.

Record the actual bucket name. The private S3 folders have distinct purposes: `uploads/`, `builds/`, `releases/`, and `config/console/`. They are not public website folders. The quarantine bucket policy is added after the scanner role exists in step 8.

### Application settings secret

Reuse the existing SG-1 settings secret and its encryption key if one exists. Do not replace an established key or remove fields such as `SG1_DATABASE_PASSWORD`.

For a new installation:

1. On your computer, open [generate-key.html](scripts/aws/generate-key.html) in a browser. Click **Generate a new key**. This helper works offline and creates 32 random bytes encoded as Base64. Use **Show key** to copy it, and save it in the company vault before closing the page.
2. Open **Secrets Manager → Store a new secret → Other type of secret**.
3. Choose **Plaintext** and paste this JSON, replacing only the key value:

```json
{
  "SG1_CREDENTIALS_KEY": "REPLACE_WITH_GENERATED_BASE64_KEY",
  "SG1_BOOTSTRAP_SUBJECTS": ""
}
```

4. Keep the default Secrets Manager encryption key and name the secret **`prd-sg1-config`**. Do not enable automatic rotation for this application key.
5. Store it and record its **Secret ARN**. The empty administrator subject intentionally prevents application boot until step 15.

**Check:** The bucket remains private and versioned. The settings secret has a recoverable encryption key. The RDS master secrets remain separate. Do not put credentials into the application bucket or deployment manifest.

## 6. Prepare image repositories, logs and app discovery

### ECR repositories

Open **Amazon ECR → Private registry → Repositories**. Reuse the existing compatible **`prd-sg1-api`** and **`prd-sg1-web`** repositories. If missing, create each as **Private**, with **immutable image tags**, **AES-256 encryption** and **scan on push**.

The release workflow requires **basic scanning**. Check the registry's scanning configuration with its owner; do not switch an existing account-wide enhanced-scanning policy just for this guide. Enhanced scanning requires a compatible application implementation before rollout. See [ECR basic scanning](https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-scanning-basic.html).

The trusted API/init image must come from the repository named `<deployment-prefix>-api`. With this guide's prefix, keep **`prd-sg1-api`**. An unrelated application's repository is not a substitute. If retaining an existing SG-1 deployment prefix, keep its repositories, role/policy names and manifest prefix consistent.

Copy each **Repository URI**. For the new names, these are:

- `949519472813.dkr.ecr.ap-southeast-1.amazonaws.com/prd-sg1-api`
- `949519472813.dkr.ecr.ap-southeast-1.amazonaws.com/prd-sg1-web`

### CloudWatch logs

In **CloudWatch → Logs → Log groups**, reuse or create these groups. Set retention to **30 days**; do not shorten a reused group's company-required retention.

| Log group                        | Purpose                                      |
| -------------------------------- | -------------------------------------------- |
| `/sg1/prd-sg1/control`           | Website, API, gateway, worker and migrations |
| `/aws/ecs/prd-sg1`               | Generated applications                       |
| `/aws/codebuild/prd-sg1`         | Generated-app builds                         |
| `/aws/codebuild/prd-sg1-publish` | Trusted platform releases                    |

RDS creates its export groups under `/aws/rds/instance/prd-sg1-rds-control/` and `/aws/rds/instance/prd-sg1-rds-apps/`. Set PostgreSQL/upgrade group retention there too when the groups appear.

### ECS and Cloud Map

1. Open **ECS → Clusters**. Reuse a compatible SG-1 cluster or create **`prd-sg1-apps`** with **Fargate** infrastructure and **Container Insights** enabled. Record its ARN.
2. Open **AWS Cloud Map → Namespaces**. Reuse a suitable SG-1 private DNS namespace, or create **`prd-sg1.internal`**, with **DNS discovery inside a VPC** and the selected VPC. Record its namespace ID (`ns-...`) and ARN.

Do not manually create generated-app services or task definitions. SG-1's worker creates those after a project is created. The trusted platform itself runs on EC2, not as a service in this cluster.

**Check:** Both repository URIs, the cluster ARN and the namespace ID/ARN are recorded, and the log groups exist.

## 7. Configure the service roles

An IAM role gives an AWS service specific permissions. An AWS administrator should perform this section in the **IAM UI**. Reuse a role only if its trust, permissions and existing workload ownership are suitable. Do not attach a human administrator role to the application.

### Copying a supplied JSON policy into the UI

The policy templates below match the application's current requirements. They contain the confirmed account, Singapore region and new `prd-sg1` prefix. Open each file in a text editor, replace every `REPLACE_...` value with the recorded **actual** ID/ARN or bucket name, then copy the JSON into AWS. Where a compatible reused resource has a different name, its corresponding ARN must be updated consistently too.

To add a role policy: **IAM → Roles → select role → Add permissions → Create inline policy → JSON**, paste, review, give it the listed name, and save. Review the permissions summary and any validation findings before saving. These templates still require account-specific review and live acceptance. Reused resources encrypted with customer-managed KMS keys also need the relevant role/key-policy permissions; preserve their encryption rather than replacing the keys to fit an example.

| Role / policy                       | Configuration                                                                                                                                                                                                                                                                                                                                                            |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `prd-sg1-build-boundary` **policy** | **IAM → Policies → Create policy → JSON**; use [console-build-boundary.json.example](infrastructure/aws/docs/policies/console-build-boundary.json.example). Save as `prd-sg1-build-boundary`; record its ARN. This is the ceiling for per-project build-role permissions, not a policy to attach to the EC2 server.                                                      |
| `prd-sg1-task-execution` role       | Trusted service **`ecs-tasks.amazonaws.com`**, source account `949519472813`; inline policy [console-task-execution.json.example](infrastructure/aws/docs/policies/console-task-execution.json.example), named `prd-sg1-task-execution`. Record the role ARN.                                                                                                            |
| `prd-sg1-control` role              | **Create role → AWS service → EC2**; attach **AmazonSSMManagedInstanceCore**. Add [console-control.json.example](infrastructure/aws/docs/policies/console-control.json.example) as inline policy `prd-sg1-control`. Fill the settings/RDS secret ARNs, namespace ARN, bucket and execution-role ARN. The EC2 wizard creates the instance profile used in step 12.        |
| `prd-sg1-malware-scanner` role      | Custom trust for **`malware-protection-plan.guardduty.amazonaws.com`**, source account `949519472813`; inline policy [console-malware-scanner.json.example](infrastructure/aws/docs/policies/console-malware-scanner.json.example), named `prd-sg1-malware-scanner`. Record its ARN.                                                                                     |
| `prd-sg1-publisher` role            | Custom trust for **`codebuild.amazonaws.com`**, source account `949519472813`, source project ARN **`arn:aws:codebuild:ap-southeast-1:949519472813:project/prd-sg1-publish`**. Add [console-publisher.json.example](infrastructure/aws/docs/policies/console-publisher.json.example), named `prd-sg1-publisher`. Source-connection permissions are completed in step 17. |

For the custom-trust roles, choose **IAM → Roles → Create role → Custom trust policy**. Use this structure, replacing the service principal with the one in the table:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "Service": "REPLACE_SERVICE_PRINCIPAL" },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": { "aws:SourceAccount": "949519472813" }
      }
    }
  ]
}
```

For the **publisher role only**, also add `"ArnEquals": {"aws:SourceArn": "arn:aws:codebuild:ap-southeast-1:949519472813:project/prd-sg1-publish"}` alongside `StringEquals` inside `Condition`. Use the actual ARN if reusing a different reviewed publisher project and keep the control-role publisher denial aligned with it.

Do not attach the project build boundary to the publisher: platform releases and untrusted generated builds have different permissions. The control policy explicitly prevents starting/stopping the trusted publisher project. Generated application tasks have **no task IAM role**; the execution role is for ECS to fetch images, logs and the relevant database secret.

**Check:** Roles have the intended service trust, the JSON contains no placeholders, the EC2 role has SSM access, and neither the publisher nor generated build roles can retrieve the platform's database/settings secrets. See the [IAM reference](infrastructure/aws/docs/IAM.md) for the full privilege boundaries.

## 8. Finish private endpoints, DNS restrictions and upload scanning

### Private AWS service endpoints

Open **VPC → Endpoints** and filter to the selected VPC. Reuse a matching healthy endpoint, checking its subnets, security group, private DNS and policy. Do not create a second private-DNS endpoint for the same service in the VPC.

For each missing interface endpoint, choose **Create endpoint → AWS services**, select the service below, the selected VPC, **Private A and Private B**, and the **Endpoints security group**. Enable **Private DNS**. Keep the normal service endpoint policy unless a reviewed company policy is already required.

| Service                                       | New endpoint Name tag         |
| --------------------------------------------- | ----------------------------- |
| `com.amazonaws.ap-southeast-1.ecr.api`        | `prd-sg1-vpce-ecr-api`        |
| `com.amazonaws.ap-southeast-1.ecr.dkr`        | `prd-sg1-vpce-ecr-dkr`        |
| `com.amazonaws.ap-southeast-1.logs`           | `prd-sg1-vpce-logs`           |
| `com.amazonaws.ap-southeast-1.secretsmanager` | `prd-sg1-vpce-secretsmanager` |
| `com.amazonaws.ap-southeast-1.ssm`            | `prd-sg1-vpce-ssm`            |
| `com.amazonaws.ap-southeast-1.ssmmessages`    | `prd-sg1-vpce-ssmmessages`    |

For **S3**, reuse/create **`com.amazonaws.ap-southeast-1.s3`**, type **Gateway**, Name tag **`prd-sg1-vpce-s3`**, associated with **both private route tables**. In its **Policy** editor, use [console-s3-endpoint-policy.json.example](infrastructure/aws/docs/policies/console-s3-endpoint-policy.json.example), replacing the bucket name and control-role ARN. Do not replace it with unrestricted access to every S3 bucket.

Under **VPC → Managed prefix lists**, find **`com.amazonaws.ap-southeast-1.s3`**, copy its `pl-...` ID, and add the final **Apps outbound TCP 443 → that prefix list** rule from step 3.

### DNS Firewall

Use a dedicated SG-1 VPC, or obtain the approved shared-network isolation design before this step. In **VPC → DNS Firewall → Domain lists**, reuse compatible lists or create:

- **`prd-sg1-allowed`** with the following domains, one per line.
- **`prd-sg1-default-deny`** containing `*.`.

```text
*.amazonaws.com.
*.amazoncognito.com.
amazonlinux.com.
*.amazonlinux.com.
github.com.
*.githubusercontent.com.
api.openai.com.
api.anthropic.com.
api.z.ai.
api.moonshot.ai.
prd-sg1.internal.
*.prd-sg1.internal.
```

In **DNS Firewall → Rule groups**, reuse/create **`prd-sg1-egress`**. Add priority **100 ALLOW** for the allowed list, with DNS redirection handling **Trust redirection domain**; add priority **200 BLOCK** for the default-deny list, response **NODATA**. Associate it with the selected VPC at priority **101**, with mutation protection enabled. In the VPC's DNS Firewall configuration, keep **fail open disabled**.

Compare the resulting rules against [dns-firewall.tf](infrastructure/aws/dns-firewall.tf). Do not remove the block rule to troubleshoot a failed lookup.

### GuardDuty upload scanning and bucket policy

1. Open **GuardDuty → Malware Protection for S3**. Reuse an existing protection plan covering this bucket's **`uploads/`** prefix. If missing, enable protection for the application bucket, choose only **`uploads/`**, enable **tagging of scanned objects**, and select the existing **Malware scanner role** from step 7.
2. In **S3 → application bucket → Permissions → Bucket policy → Edit**, use [console-s3-bucket-policy.json.example](infrastructure/aws/docs/policies/console-s3-bucket-policy.json.example), filling the actual bucket name and scanner-role ARN. It requires HTTPS and denies downloads of uploads until the clean scan tag exists. For a reused bucket, merge with its approved existing policy; do not overwrite unrelated controls.
3. Wait until the protection plan is **Active** and check that tagging is enabled. Do not manually mark files clean.

See [GuardDuty console setup](https://docs.aws.amazon.com/guardduty/latest/ug/enable-malware-protection-s3-bucket.html) and [required scanner permissions](https://docs.aws.amazon.com/guardduty/latest/ug/malware-protection-s3-iam-policy-prerequisite.html).

**Check:** All endpoints are Available, private DNS is enabled, the S3 route/policy and apps prefix-list rule are present, DNS Firewall is associated and fail-closed, and upload protection is Active. The trusted server still needs its NAT HTTPS route for services not covered by these endpoints.

## 9. Register or reuse company Microsoft sign-in

Work with the Microsoft Entra administrator. Reuse the existing SG-1 app/client if its tenant, callback and ownership match; do not create another client secret unnecessarily.

If missing, in **Microsoft Entra admin center → App registrations → New registration**:

| Field              | Value                                                                                   |
| ------------------ | --------------------------------------------------------------------------------------- |
| Name               | `prd-sg1-entra`                                                                         |
| Supported accounts | Accounts in this organizational directory only                                          |
| Redirect URI type  | Web                                                                                     |
| Redirect URI       | `https://prd-sg1-949519472813.auth.ap-southeast-1.amazoncognito.com/oauth2/idpresponse` |

Record **Directory (tenant) ID** and **Application (client) ID**. Under **Certificates & secrets**, create a client secret only if no suitable current secret is available. Save its **Value**, not its Secret ID, privately in the company vault. Record its expiry and renewal owner.

In the matching **Enterprise application**, require assignment, assign the initial administrator, enforce company MFA, and confirm the required email/name claims are available. See [Microsoft app registration](https://learn.microsoft.com/en-us/entra/identity-platform/quickstart-register-app).

If an existing AWS secret stores this app's credentials, reuse it. Otherwise use **Secrets Manager → Store a new secret → Other type of secret**, name **`prd-sg1-entra`**, with these values:

| Key             | Value                                                   |
| --------------- | ------------------------------------------------------- |
| `issuer`        | `https://login.microsoftonline.com/YOUR_TENANT_ID/v2.0` |
| `client_id`     | Application (client) ID                                 |
| `client_secret` | Client secret Value                                     |

Do not use the Entra `common` or `organizations` issuer. Keep OneLogin disabled for this setup.

**Check:** An assigned company administrator can use the tenant, the client secret is recoverable privately, and the Web callback is exact. This is the **Cognito callback**; it is different from the ALB callback below.

## 10. Configure Cognito

Open **Amazon Cognito → User pools**. Reuse a compatible SG-1 pool and client, retaining their IDs and existing users. If missing, create a user pool **`prd-sg1-employees`** with a **Traditional web application** client named **`prd-sg1-alb`**. This application type generates a client secret; do not choose a public/no-secret SPA client.

Set the pool's **feature plan to Plus**, enable deletion protection, disable self-service sign-up, and enable enforced threat protection. Employees will federate through Entra; do not enable a separate employee-password sign-up flow. Employee MFA is enforced by Entra.

In the pool's **Domain** settings, choose/reuse the Cognito prefix **`prd-sg1-949519472813`**. For parity with the existing infrastructure, use **Hosted UI (classic)** branding when offered.

In **Social and external providers / Identity providers → Add identity provider → OpenID Connect**, configure:

| Field                    | Value                                                                   |
| ------------------------ | ----------------------------------------------------------------------- |
| Provider name            | **`Entra`**, with this capitalization                                   |
| Client ID / secret       | The Entra application ID and secret Value, entered privately            |
| Issuer                   | Tenant-specific `https://login.microsoftonline.com/YOUR_TENANT_ID/v2.0` |
| Discovery                | Use the issuer's OIDC discovery endpoints                               |
| Authorized scopes        | `openid email profile`                                                  |
| Attribute request method | GET                                                                     |
| Attribute mapping        | `email` → `email`; `name` → `name`                                      |

In **App clients → `prd-sg1-alb` → Login pages / Managed login configuration → Edit**, set:

| Field                | Value                                                    |
| -------------------- | -------------------------------------------------------- |
| Identity provider    | **Entra only**                                           |
| Allowed callback URL | **`https://sg1.executivecentre.net/oauth2/idpresponse`** |
| Allowed sign-out URL | `https://sg1.executivecentre.net/signed-out`             |
| OAuth flow           | Authorization code grant                                 |
| OIDC scopes          | `openid`, `email`, `profile`                             |

Record the **User pool ID**, **User pool ARN**, **App client ID** and **Cognito domain URL**. Keep the client secret out of the worksheet and manifest. See [Cognito app-client configuration](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-settings-client-apps.html) and [domain/login configuration](https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pools-managed-login.html).

**Check:** The Cognito-to-Entra callback in step 9 and the ALB callback here are both correct. The client has a secret and uses Entra, code grant and the three required scopes.

## 11. Select or request the HTTPS certificate

In **Certificate Manager** in Singapore, inspect existing certificates first. Reuse an **Issued** certificate only if it covers **both** `sg1.executivecentre.net` and `*.apps.executivecentre.net` and its owner approves use. A certificate for `*.executivecentre.net` covers `sg1.executivecentre.net`, but not the extra level in `<slug>.apps.executivecentre.net`.

If missing, choose **Request certificate → Request a public certificate**:

- Domain name: **`sg1.executivecentre.net`**.
- Additional domain name: **`*.apps.executivecentre.net`**.
- Validation: **DNS validation**.
- Name tag: **`prd-sg1-acm`**.

After requesting, open its details and choose **Create records in Route 53** for the validation names, using the existing **`executivecentre.net` zone `Z1XGLINX435DU2`**. Reuse matching validation records; do not delete them after issuance.

**Check:** Status is **Issued**, both names are covered, and you recorded its ARN. Do not change the company's registrar nameservers or create another root hosted zone.

## 12. Select or launch the private EC2 server

Reuse an existing dedicated SG-1 server only if its platform, role, disks, network and deployment ownership match. Otherwise open **EC2 → Instances → Launch instances**:

| Field                                   | Value                                                                                                                |
| --------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| Name                                    | `prd-sg1-ec2`                                                                                                        |
| AMI                                     | Amazon Linux 2023, **64-bit x86**                                                                                    |
| Instance type                           | `t3.medium`                                                                                                          |
| Key pair                                | Proceed without a key pair; use Systems Manager                                                                      |
| VPC / subnet                            | Selected VPC / **Private A**                                                                                         |
| Auto-assign public IP                   | **Disable**                                                                                                          |
| Security group                          | Existing **Control group only**                                                                                      |
| Storage                                 | Encrypted gp3, **40 GiB**; uncheck **Delete on termination** for the root volume                                     |
| Advanced details → IAM instance profile | The `prd-sg1-control` EC2 role/profile                                                                               |
| Metadata access                         | Enabled; **IMDSv2 required**; response hop limit **2**                                                               |
| User data                               | Use the file chooser to upload [user-data.sh](infrastructure/aws/user-data.sh), or paste its file contents unchanged |

Do not put secrets, Git credentials or provider keys into User data. The file installs Docker, Compose, jq and PostgreSQL tooling and creates the protected `/opt/sg1` directory; it does not contain the application secret values.

Launch and wait for instance status checks to pass. In **Systems Manager → Fleet Manager / Managed nodes**, confirm the same instance ID appears **Online**. Record that ID. If it does not appear, check its instance profile, initialization, endpoints and NAT route; do not open SSH or assign a public IP.

**Check:** The server is private, has the correct role/group and appears Online in Systems Manager. Reused servers must have the equivalent bootstrap tools before the installation step.

## 13. Configure the load balancer

### Target groups

In **EC2 → Target Groups**, reuse compatible SG-1 groups or create these two. Choose **Instances**, the selected VPC, protocol **HTTP** and the named port. Register the private SG-1 EC2 instance, keeping the per-target port the same.

| Name              | Port  | Health-check path | Success code |
| ----------------- | ----- | ----------------- | ------------ |
| `prd-sg1-web`     | 42069 | `/signed-out`     | 200          |
| `prd-sg1-gateway` | 8081  | `/__sg1_health`   | 200          |

They will be unhealthy until the application is installed. Do not point the web target group at the API's private container port.

### ALB and listeners

In **EC2 → Load Balancers**, reuse a dedicated compatible SG-1 ALB or choose **Create load balancer → Application Load Balancer**:

| Field                 | Value                                                               |
| --------------------- | ------------------------------------------------------------------- |
| Name                  | `prd-sg1-alb`                                                       |
| Scheme / address type | Internet-facing / IPv4                                              |
| Network mapping       | Selected VPC; **Public A and Public B**                             |
| Security groups       | ALB group only                                                      |
| HTTP 80 listener      | Redirect to HTTPS 443, status HTTP 301                              |
| HTTPS 443 certificate | The Issued ACM certificate from step 11                             |
| TLS security policy   | `ELBSecurityPolicy-TLS13-1-2-2021-06`                               |
| HTTPS default action  | Fixed response **404**, content type `text/plain`, body `Not found` |

After creation, open **Attributes → Edit**: enable deletion protection and dropping invalid HTTP headers, and set idle timeout to **120 seconds**. Record the **ALB ARN** and **DNS name**.

### HTTPS routing and sign-in

Select the ALB's **HTTPS:443 listener → Rules → Add rule**. Add the rows below. Host and path conditions in the same row must **both** match; multiple path values in one row are alternatives. Smaller priority numbers run first.

| Priority | Host condition               | Path condition                                  | Actions, in order                              |
| -------- | ---------------------------- | ----------------------------------------------- | ---------------------------------------------- |
| 5        | `sg1.executivecentre.net`    | `/signed-out`                                   | Forward to web target group                    |
| 10       | `sg1.executivecentre.net`    | `/`, `/build/*`, `/settings/*`, `/app-access/*` | Authenticate with Cognito, then forward to web |
| 11       | `sg1.executivecentre.net`    | `/api/*`, `/login`                              | Authenticate with Cognito, then forward to web |
| 15       | `sg1.executivecentre.net`    | None                                            | Forward to web                                 |
| 20       | `*.apps.executivecentre.net` | None                                            | Forward to gateway                             |
| Default  | —                            | —                                               | Fixed 404                                      |

For both authentication actions, choose the existing Cognito pool, app client and domain from step 10. Set **scope** `openid email profile`, **session cookie name** **`__Host-SG1AuthSession`**, **session timeout** **3600 seconds**, and unauthenticated requests to **Authenticate**. Authentication must run before forwarding. The public rule at priority 15 is needed for project viewer pages/static assets; access to generated apps is still enforced by the gateway.

See [ALB Cognito authentication](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/listener-authenticate-users.html) and [listener action types](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/rule-action-types.html).

**Check:** ALB status is Active, ports 80/443 are present, unmatched hosts get 404, and only the two employee rules perform Cognito authentication. Do not remove sign-in rules to troubleshoot an unavailable application target.

## 14. Add the SG-1 DNS records

Open **Route 53 → Hosted zones → `executivecentre.net` (`Z1XGLINX435DU2`)**. Recheck for existing records before adding anything.

For each missing name, choose **Create record**:

| Field                             | Platform record                                | Generated-app record |
| --------------------------------- | ---------------------------------------------- | -------------------- |
| Record name, relative to the zone | **`sg1`**                                      | **`*.apps`**         |
| Type                              | A                                              | A                    |
| Alias                             | On                                             | On                   |
| Route traffic to                  | Alias to Application and Classic Load Balancer | Same                 |
| Region                            | Singapore                                      | Singapore            |
| Load balancer                     | The actual SG-1 ALB                            | The same ALB         |
| Routing policy                    | Simple                                         | Simple               |
| Evaluate target health            | Yes                                            | Yes                  |

Click **Create records**. If an A, AAAA or CNAME for a required hostname already belongs to another application, resolve ownership with the DNS owner instead of overwriting it.

You are adding subdomains to the existing company domain. You do **not** register `sg1.executivecentre.net` separately. Keep the existing NS/SOA, mail records and unrelated application records.

**Check:** The zone lists both A aliases with the SG-1 ALB destination. Open **https://sg1.executivecentre.net**: HTTPS and company sign-in should work, but the final application response can still be unavailable before installation. This is expected at this step.

## 15. Set the first administrator

1. Visit **https://sg1.executivecentre.net/** and complete company Microsoft sign-in with the assigned initial administrator. The final page can show an unavailable-target error because the app is not installed yet.
2. In **Cognito → User pools → the SG-1 pool → Users**, open the newly federated user. Copy its **`sub`** attribute. Use this immutable UUID-like value, not its email, username, Entra object ID or client ID.
3. Open **Secrets Manager → the SG-1 settings secret → Retrieve secret value → Edit**. Set **`SG1_BOOTSTRAP_SUBJECTS`** to that exact `sub`.
4. Preserve **`SG1_CREDENTIALS_KEY`** and all other existing fields. Save a new secret version.

If no Cognito user appears, federation did not complete; resolve the sign-in error first. Administrator bootstrapping applies only when that identity is first created in SG-1. It does not silently elevate an existing demoted/deactivated account.

**Check:** The settings secret has the backed-up encryption key and the approved administrator's real Cognito subject. Never start the app with a guessed subject or placeholder.

## 16. Complete and upload the deployment details

The application needs a small JSON file telling it which console-created resources to use. It contains resource addresses, not secret values.

1. Open [deployment.console.json.example](scripts/aws/deployment.console.json.example) in your editor and save a private copy as **`deployment.json`**. In TextEdit, use **Format → Make Plain Text**, save UTF-8, and make sure the name is not `deployment.json.txt`.
2. Fill every `REPLACE_...` value using the table below. Preserve the JSON field names. If you reused a compatible resource with a different name/ID, use its actual value rather than the new-resource example.

| JSON field                                                  | Copy from                                                                       |
| ----------------------------------------------------------- | ------------------------------------------------------------------------------- |
| `SG1_ALB_ARN`                                               | EC2 → Load Balancers → SG-1 ALB → Details → ARN                                 |
| `SG1_COGNITO_ISSUER`                                        | Keep the URL prefix; replace `REPLACE_USER_POOL_ID` with Cognito's User pool ID |
| `SG1_COGNITO_CLIENT_ID`                                     | Cognito → App clients → App client ID                                           |
| `SG1_COGNITO_DOMAIN`                                        | Cognito → Domain; use its actual full HTTPS domain                              |
| `SG1_S3_BUCKET`                                             | The actual application bucket name                                              |
| `SG1_ECS_CLUSTER_ARN`                                       | ECS → Clusters → SG-1 cluster → ARN                                             |
| `SG1_DISCOVERY_NAMESPACE_ID` / `SG1_DISCOVERY_NAMESPACE`    | Cloud Map → namespace details → ID and actual name                              |
| `SG1_TASK_SECURITY_GROUP`                                   | The **Apps** security group's ID                                                |
| `SG1_TASK_SUBNETS`                                          | Private A and B IDs separated by a comma, without spaces                        |
| `SG1_TASK_EXECUTION_ROLE_ARN`                               | IAM → task-execution role → ARN                                                 |
| `SG1_BUILD_BOUNDARY_ARN`                                    | IAM → project build-boundary policy → ARN                                       |
| `SG1_CONFIG_SECRET_ARN`                                     | Secrets Manager → application settings secret → ARN                             |
| `SG1_CONTROL_RDS_SECRET_ARN` / `SG1_PROJECT_RDS_SECRET_ARN` | Each RDS instance's managed master secret ARN; keep control/apps distinct       |
| `SG1_CONTROL_RDS_HOST` / `SG1_PROJECT_RDS_HOST`             | Each RDS endpoint hostname, without scheme or port                              |
| `SG1_CONTROL_RDS_IDENTIFIER` / `SG1_PROJECT_RDS_IDENTIFIER` | Actual DB instance identifiers                                                  |
| `SG1_API_REPOSITORY` / `SG1_WEB_REPOSITORY`                 | ECR repository URIs, without an image tag or digest                             |
| `SG1_INSTANCE_ID`                                           | EC2 → Instances → SG-1 instance ID                                              |
| Log groups                                                  | The actual groups from step 6                                                   |

Keep `SG1_DEPLOYMENT_PROFILE` as **`production`**, `SG1_ENTRA_PENDING` as the JSON boolean **`false`**, and `SG1_IDENTITY_PROVIDERS` as **`Entra`**. Keep the separate browser origins: `https://sg1.executivecentre.net` and `https://{slug}.apps.executivecentre.net`. The literal `{slug}` is intentional.

3. In **S3 → application bucket**, create folders **`config`**, then **`console`** if missing. Open `config/console/`, choose **Upload → Add files**, select `deployment.json`, and upload privately.
4. Confirm its object key is **`config/console/deployment.json`**. Do not upload `.env`, credentials, provider keys or Terraform state with it.

**Check:** All placeholders are filled, JSON uses straight double quotes, IDs/ARNs match the worksheet, and the file is in the correct private bucket/key. The build will reject a manifest with the wrong region or pending sign-in configuration.

## 17. Build and publish using CodeBuild

**Repository prerequisite:** the release owner must put the reviewed changes, including [buildspec.console.yaml](scripts/aws/buildspec.console.yaml) and the console publishing support in [publish.sh](scripts/aws/publish.sh), into the source repository before using this workflow. CodeBuild builds a committed revision, not the uncommitted files on your Mac. This guide does not commit or push code for you.

Reuse an existing trusted SG-1 release project if its source, role and build settings match. It is separate from the per-project builds SG-1 creates for generated apps.

### Source connection

In **Developer Tools → Settings → Connections**, reuse the approved GitHub connection for this repository. If missing, create a **GitHub App connection** named **`prd-sg1-github`**, with the repository owner's approval and installation access limited to the SG-1 repository. Record the connection ARN.

In **IAM → `prd-sg1-publisher` role**, add inline policy **`prd-sg1-source`** from [console-source-connection.json.example](infrastructure/aws/docs/policies/console-source-connection.json.example), replacing the connection ARN. This grants connection-token access only to that connection; do not grant access to unrelated repositories/connections. See [CodeBuild source-connection permissions](https://docs.aws.amazon.com/codebuild/latest/userguide/multiple-access-tokens.html).

### Build project

Open **CodeBuild → Build projects → Create build project** and set:

| Field                          | Value                                                                                        |
| ------------------------------ | -------------------------------------------------------------------------------------------- |
| Project name                   | `prd-sg1-publish`                                                                            |
| Source provider                | GitHub, using the approved connection and SG-1 repository                                    |
| Source version                 | The reviewed full Git commit ID supplied by the release owner                                |
| Git clone depth                | Full                                                                                         |
| Webhooks / automatic PR builds | Off for this trusted release project                                                         |
| Environment                    | Managed image; Ubuntu; Standard; **`aws/codebuild/standard:7.0`**; Linux EC2 compute, x86-64 |
| Privileged mode                | Enabled, for the trusted platform image build                                                |
| VPC configuration              | None; this builder does not run inside the app VPC                                           |
| Service role                   | Existing **`prd-sg1-publisher`** role                                                        |
| Build specification            | Use a buildspec file: **`scripts/aws/buildspec.console.yaml`**                               |
| Artifacts                      | No artifacts; the script publishes its private release bundle to S3                          |
| CloudWatch logs                | Enabled; existing group **`/aws/codebuild/prd-sg1-publish`**                                 |
| Concurrent build limit         | 1                                                                                            |

Under **Environment → Additional configuration → Environment variables**, add these **Plaintext, non-secret** values:

| Name                    | Value                              |
| ----------------------- | ---------------------------------- |
| `SG1_DEPLOYMENT_BUCKET` | The actual application bucket name |
| `SG1_DEPLOYMENT_KEY`    | `config/console/deployment.json`   |

The CodeBuild environment provides its AWS region and service-role credentials; do not add access keys or provider secrets. Review any proposed automatic service-role changes rather than allowing a shared role's permissions to expand unnoticed. See [CodeBuild project creation UI](https://docs.aws.amazon.com/codebuild/latest/userguide/create-project.html).

Save the project, click **Start build**, confirm the reviewed source version, and wait for **Succeeded**. The build runs the existing publisher, checks image scan results for zero HIGH/CRITICAL findings, resolves immutable image digests and uploads the release. If it fails, inspect **Build logs**; do not bypass scanning or substitute an unreviewed image.

Record the build's printed **revision**, **Release SHA-256**, and **Console source** JSON. In S3, open `releases/REVISION/` and confirm it contains:

- `release.tar.gz`
- `compose.aws.yaml`
- `configure.py`
- `boot.sh`
- `rds-ca.pem`
- `deployment.json`
- `release.json`

The extra files support Systems Manager's S3-folder download. The tarball remains the checksum-verified source used for installation. Release publication can partly upload files before a failure, so use only a **Succeeded** build and its recorded checksum.

**Check:** The build succeeded for the intended commit, both ECR images have completed clean basic scans, and the complete private release folder exists. Do not make S3 objects public to download them.

## 18. Install using Systems Manager

Open **Systems Manager → Run Command → Run command**. Select the AWS-managed document **`AWS-RunRemoteScript`**. This uses the console to download and run the application installer on the private server; no terminal session is needed.

Set these fields:

| Field             | Value                                                             |
| ----------------- | ----------------------------------------------------------------- |
| Source Type       | **S3**                                                            |
| Source Info       | The exact **Console source** JSON printed by the successful build |
| Working Directory | **`/opt/sg1`**                                                    |
| Execution Timeout | **1800** seconds                                                  |
| Targets           | Choose instances manually; select the exact SG-1 instance ID only |
| Rate control      | One target; no broad tag-based target selection                   |

The **Source Info** format for the new bucket is:

```json
{
  "path": "https://prd-sg1-s3-949519472813-ap-southeast-1.s3.ap-southeast-1.amazonaws.com/releases/REPLACE_REVISION/"
}
```

In the UI's **Command Line** field, paste the following installer expression, replacing `REPLACE_SHA256` with the checksum from the successful build. This is an application-installation parameter for the managed document, not an AWS resource-creation command:

```text
cloud-init status --wait && printf '%s  release.tar.gz\n' 'REPLACE_SHA256' | sha256sum --check && tar --no-same-owner -xzf release.tar.gz && bash boot.sh
```

Keep command output in the Systems Manager console; no extra public output bucket is needed. Review the selected instance and source/checksum, then click **Run**. The node's instance role reads the private folder; the URL is not a public download link. See [running scripts from S3 through the console](https://docs.aws.amazon.com/systems-manager/latest/userguide/integration-s3.html).

Open the command invocation's **Output**. Require all of these:

- The download succeeded.
- Cloud initialization completed successfully.
- **`release.tar.gz: OK`** appeared before extraction/installation.
- The boot script completed and reported **Control plane is healthy**.
- The command status is **Success**.

The script fetches secrets using the EC2 role, pulls digest-pinned images, runs migrations, grants the restricted runtime database role and starts the application. It uses `compose.aws.yaml`; it does not expose the development stack. Do not print or copy the generated server `.env` files.

**Check:** Installation succeeded on the single intended private server. If it fails, review the specific command output and CloudWatch logs before retrying. A failed command can have already run migrations; it is not evidence that nothing changed.

## 19. Verify the deployment

Use the AWS Console and browser for these checks:

| Check                 | Where / expected result                                                                                                               |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| Server                | EC2: Running and status checks passing; Systems Manager: Online; no public IP                                                         |
| Load balancer         | EC2 → Load Balancers: Active; HTTPS certificate correct                                                                               |
| Web/gateway health    | EC2 → Target Groups → each group → Targets: **Healthy**                                                                               |
| Databases             | RDS: both Available, private, encrypted, protected, with intended backups                                                             |
| Website               | Open **https://sg1.executivecentre.net**; complete company sign-in                                                                    |
| Initial administrator | Correct account and intended privileges in SG-1                                                                                       |
| Unauthorized employee | Unassigned Entra user cannot enter; a new assigned SG-1 user has no department/project access until granted                           |
| Generated app         | Create one disposable project; CodeBuild → clean ECR scan → Fargate service succeeds; its origin is `<slug>.apps.executivecentre.net` |
| Sharing               | Member-only app rejects unauthorized users, including direct app addresses; explicitly public viewers work at `/projects/...`         |
| File uploads          | A harmless test upload stays private and becomes downloadable only after a clean GuardDuty tag; wrong-project access fails            |
| Failure handling      | Failed build, cancellation and image rollback behave correctly without losing existing app data                                       |
| Operations            | Billing alerts reach their owner; logs, backup restoration, key recovery and employee offboarding have owners                         |

Check sign-out and the real ALB `__Host-SG1AuthSession` cookies using the [browser security checklist](infrastructure/aws/docs/COOKIE_SECURITY.md). Complete the [full live acceptance checklist](infrastructure/aws/README.md#mandatory-acceptance-checklist--do-not-skip), including workload isolation and recovery, before admitting sensitive data.

The control plane has one EC2 server. Multi-AZ databases do not make that server highly available. Membership-management screens are not implemented; use the controlled onboarding/offboarding procedure in [application access](infrastructure/aws/docs/APP_ACCESS.md).

## Troubleshooting in the UI

| Problem                              | Where to look / what to check                                                                                                    |
| ------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------- |
| Access denied                        | Correct console account/role and MFA. Ask the administrator for the exact required permission; keep MFA enabled.                 |
| Expected resource is missing         | Region is Singapore and account is `949519472813`; remove accidental console filters.                                            |
| Security group cannot be selected    | Correct VPC and group role; do not attach a group from another application merely because its name looks similar.                |
| Database connection fails            | RDS status, initial database name, private subnet/group, secret ARN, and SSL parameter.                                          |
| Certificate stays pending            | ACM validation CNAMEs are in the existing authoritative zone and both requested names are covered.                               |
| Microsoft callback mismatch          | Entra redirects to the Cognito `/oauth2/idpresponse`; Cognito redirects to `https://sg1.executivecentre.net/oauth2/idpresponse`. |
| CodeBuild source download fails      | Source connection is Available, scoped to the repository, and the publisher role can use that connection.                        |
| CodeBuild cannot find buildspec      | The support files are committed to the reviewed source revision; the path is `scripts/aws/buildspec.console.yaml`.               |
| Image scan fails                     | ECR findings and CodeBuild logs. Fix/review a new source revision; do not disable the gate.                                      |
| Server not listed in Systems Manager | EC2 role/profile, AmazonSSMManagedInstanceCore, initialization, private endpoints and outbound HTTPS/NAT.                        |
| S3 installer download fails          | Correct successful release prefix, EC2 role S3 permissions, and restricted S3 endpoint policy.                                   |
| HTTP 502/503 after installation      | Target group health and CloudWatch → `/sg1/prd-sg1/control`; redact secrets before sharing diagnostics.                          |
| Upload stays quarantined             | GuardDuty protection plan Active, prefix `uploads/`, tagging enabled, scanner-role permissions; do not add a clean tag manually. |

## Later releases, records and ongoing charges

For a new application release, use **CodeBuild → `prd-sg1-publish` → Start build** with a reviewed commit, then repeat the Systems Manager installation with that successful release's source JSON and checksum. Preserve the encryption key, settings fields, databases and files. Database migrations require backup/compatibility review; selecting an older image does not reverse a schema change.

Record the IDs and ARNs, source commit, build ID, release checksum, installation command ID, and acceptance results in the company's deployment record. Keep secrets in the vault. For manual console changes, update the worksheet and deployment manifest before the next release. Do not later apply the parallel Terraform configuration to these resources without an owner-reviewed adoption plan.

AWS keeps billing for infrastructure and running generated apps after the browser is closed. Stopping EC2 alone does not remove RDS, NAT, endpoints, storage or Fargate charges. Retirement needs a reviewed retention/backup/cleanup plan; this guide does not include a blanket deletion action.
