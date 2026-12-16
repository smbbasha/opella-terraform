# opella-terraform

Azure infrastructure for the Opella DevOps challenge: a reusable, tested VNet
module, used to build a dev and a prod environment with a Linux VM and private
Blob storage, deployed through a GitHub Actions pipeline.

```mermaid
flowchart LR
  subgraph rg["rg-opella-{env}-{region}"]
    subgraph vnet["vnet-opella-{env}-{region}  (modules/network)"]
      subgraph wl["snet-workload  x.x.0.0/24"]
        vm["vm-opella-...-01<br/>no public IP, Entra SSH login"]
      end
      subgraph pe["snet-private-endpoints  x.x.1.0/25"]
        pep["private endpoint (blob)"]
      end
    end
    st[("st...  Blob storage<br/>no keys, no public access")]
    log["log-opella-...<br/>Log Analytics"]
    dns["privatelink.blob.core.windows.net"]
  end
  vm -- "managed identity<br/>Storage Blob Data Contributor" --> pep --> st
  st -. "diagnostics" .-> log
  dns -. "linked" .- vnet
  vm -- "egress: NAT gateway (prod)<br/>default outbound (dev)" --> internet((Internet))
```

| | |
|---|---|
| Plan output | [dev/eastus](docs/plans/dev-eastus.txt) (27 to add), [prod/eastus](docs/plans/prod-eastus.txt) (31 to add) |
| VNet module | [modules/network](modules/network) - 8 tests, generated docs |
| Pipeline | [.github/workflows](.github/workflows) - CI, deploy (dev then prod with approval), nightly drift check |
| Live test | dev deployed to Azure, verified and destroyed - [results](#tested-on-azure) |

## How this answers the brief

| Ask | Where |
|---|---|
| Reusable VNet module | [`modules/network`](modules/network): subnets map, NSG per subnet, optional NAT gateway, route table, private DNS, flow logs, DDoS link, VNet encryption |
| Optional security features | All off by default, switched on by input. Default outbound access is off for every subnet |
| Outputs, and why | [Module README](modules/network/README.md#why-these-outputs) and [root outputs](#outputs) |
| Information needed to use it | Generated input/output tables in every module README ([how](#documentation)) |
| Tested module | `terraform test` with mocked providers: 29 tests across the root and four modules |
| Multiple environments | `environments/dev/eastus.tfvars`, `environments/prod/eastus.tfvars` |
| VM + another resource | Linux VM and private Blob storage; the VM reaches storage with its managed identity |
| Folder structure for more envs/regions | One configuration, one tfvars file per environment and region ([layout](#layout)) |
| Resource groups vs subscriptions | [Below](#resource-groups-or-subscriptions) |
| Naming and labels | `<type>-<workload>-<env>-<region>` plus six tags on everything ([naming](#naming-and-tags)) |
| Enforcing labels | Variable validation, merged tag map, and an Azure Policy assignment ([enforcement](#enforcing-tags)) |
| Avoid repeating values | Names, tags and subnet ranges are derived; a tfvars file holds only what differs |
| GitHub pipeline + release lifecycle | [Pipeline](#pipeline-and-release-lifecycle) |
| Clean code: tools and processes | [Keeping the code clean](#keeping-the-code-clean) |

## Quick start

```bash
az login
terraform init

export TF_VAR_subscription_id="<subscription-id>"
export TF_VAR_tenant_id="<tenant-id>"
export TF_VAR_admin_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"

terraform plan -var-file=environments/dev/eastus.tfvars -out=tfplan
terraform apply tfplan
```

PowerShell: `$env:TF_VAR_subscription_id = "..."`, and so on. Nothing about your
subscription is stored in the repo; without the variables, Terraform prompts.

Run `terraform destroy -var-file=environments/dev/eastus.tfvars` to remove it.

State is local when you run it by hand. The pipeline keeps one remote state
file per environment and region ([below](#pipeline-and-release-lifecycle)). To
work on dev and prod from the same laptop, use one workspace per target
(`terraform workspace new dev-eastus`) so the local states don't mix.

## Layout

```
.
├── main.tf                               one configuration for every environment
├── locals.tf                             naming, tags and subnet ranges, derived
├── variables.tf                          inputs, with validation
├── policy.tf                             tag inheritance policy
├── outputs.tf
├── environments/
│   ├── dev/eastus.tfvars                 only what differs per environment/region
│   └── prod/eastus.tfvars
├── modules/
│   ├── network/                          the reusable VNet module
│   ├── linux_vm/
│   ├── storage_account/
│   └── web_app/                          optional private App Service, off by default
├── tests/                                tests for the whole configuration
├── docs/plans/                           plan output for each target
└── .github/                              CI, deploy and drift workflows, CODEOWNERS
```

**Adding a region** is one file: `environments/prod/westeurope.tfvars` with
`location = "westeurope"` and a new address range. The pipeline discovers
targets from this folder, so no workflow changes are needed. **Adding an
environment** works the same way.

Why one configuration plus tfvars, rather than a folder per environment: the
environments can't drift apart in structure, every change is reviewed once, and a
tfvars file is short enough to compare side by side. Each target still gets its
own state file, so applying dev can never touch prod.

### Address plan

Every environment and region gets its own /22, so they can be peered later
without renumbering:

| Target       | VNet         | snet-workload | snet-private-endpoints |
|--------------|--------------|---------------|------------------------|
| dev/eastus   | 10.10.0.0/22 | 10.10.0.0/24  | 10.10.1.0/25           |
| prod/eastus  | 10.20.0.0/22 | 10.20.0.0/24  | 10.20.1.0/25           |
| next region  | 10.x0.4.0/22 | ...           | ...                    |

Subnets are carved from the range in `locals.tf`, so a tfvars file only picks
the /22. `x.x.2.0/24` is used by the optional web app; `x.x.3.0/24` is free (for
example for Azure Bastion).

## Resource groups or subscriptions

This repo puts each environment and region in **its own resource group**. That
fits a single free-tier subscription and still separates lifecycle, access and
cost reporting per environment.

For a real platform I would use **one subscription per environment** (at least
prod separate from non-prod):

- **Blast radius:** a bad role assignment, policy or quota problem in dev can't reach prod.
- **Access:** RBAC at subscription level is simpler and harder to get wrong than per resource group.
- **Policy:** prod can have stricter Azure Policy (deny public IPs, require private endpoints) without breaking dev.
- **Quotas and limits:** dev load tests don't consume prod's vCPU quota or API limits.
- **Cost:** billing and budgets map cleanly to a subscription.

This lines up with Azure landing zones (management groups, then a subscription
per workload and environment). Nothing in the code assumes a shared
subscription: each environment's subscription is just an input, set per GitHub
environment in the pipeline.

## Naming and tags

Names follow `<type>-<workload>-<environment>-<region code>`, the Cloud Adoption
Framework abbreviations: `rg-opella-dev-eus`, `vnet-opella-dev-eus`,
`vm-opella-dev-eus-01`, `nsg-workload-opella-dev-eus`. Storage accounts can't
contain hyphens, so they become `stopelladeveus` plus a 4-character random suffix
for global uniqueness.

Every resource carries six tags:

| Tag           | Source                    | Why                                  |
|---------------|---------------------------|--------------------------------------|
| `environment` | derived                   | filtering, policy, cost              |
| `region`      | derived                   | multi-region views                   |
| `workload`    | derived                   | grouping across subscriptions        |
| `managed-by`  | derived (`terraform`)     | spot resources created by hand       |
| `owner`       | tfvars, **required**      | who to call                          |
| `cost-center` | tfvars, **required**      | chargeback                           |

### Enforcing tags

1. **At plan time:** `var.tags` fails validation without a non-empty `owner` and
   `cost-center`, and keys must be kebab-case.
2. **In code:** every resource uses the same `local.tags`, so there's no place to forget one.
3. **In Azure:** `policy.tf` assigns the built-in policy *Inherit a tag from the
   resource group if missing* for `environment`, `owner` and `cost-center`. It
   tags things Terraform doesn't create directly (the NIC behind a private
   endpoint, for example) and anything made by hand in the portal. Its identity
   gets **Tag Contributor**, the least privilege that works.
4. **At org level (recommended, not deployed here):** *Require a tag on resource
   groups* with a deny effect on the management group. It's left out because it
   would apply to every resource group in the subscription.

## Outputs

| Output | Why |
|---|---|
| `resource_group_name`, `location` | Starting point for any CLI or portal work on the environment |
| `tags` | Shows the final labels without opening the portal |
| `vnet_id`, `subnets` | Needed to peer the network or add resources to it |
| `nat_gateway_public_ip` | Egress IP to allow-list at partners (prod) |
| `vm_name`, `vm_private_ip`, `vm_principal_id` | Connect to the VM; grant its identity more access |
| `storage_account_name`, `storage_blob_endpoint` | Use the storage with `--auth-mode login` from inside the VNet |
| `log_analytics_workspace_id` | Wire more diagnostics or dashboards into the same workspace |
| `web_app_default_hostname` | Only when the optional web app is on |

## Security choices

- **Nothing public:** the VM has no public IP; storage has public network access
  off and is reached through a private endpoint; NSGs deny all other inbound traffic.
- **No shared secrets:** storage account keys and SAS are disabled. The VM uses its
  managed identity for storage, and people sign in to the VM with Entra ID.
  Password login is disabled. The pipeline signs in to Azure with OIDC, so there
  are no client secrets.
- **Defense in depth on storage:** TLS 1.2, infrastructure encryption,
  versioning, soft delete, change feed, and access logs to Log Analytics.
- **VM:** Trusted Launch (Secure Boot + vTPM), auto-shutdown in dev.
- **Guard rails:** subscription and tenant are required inputs, so a plan can't
  land in the wrong subscription. Prod has a delete lock. The provider refuses to
  delete a resource group that still has unmanaged resources.

Checkov runs clean. The few checks that don't fit (for example customer-managed
keys, or encryption at host, which needs a subscription feature flag) are skipped
inline next to the resource, each with its reason.

## Tested on Azure

Besides the mocked tests, dev was applied from this repo to a real subscription
(East US), checked, and destroyed again:

| Check | Result |
|---|---|
| `terraform apply` (dev/eastus) | 27 resources created |
| VM | running (`Standard_D2as_v4`), **0 public IPs**, password login disabled |
| Trusted Launch / Entra login | Secure Boot + vTPM on; `AADSSHLoginForLinux` provisioned |
| Storage settings | public network access disabled, shared keys disabled, TLS 1.2, no anonymous access |
| Blob endpoint from the internet | **HTTP 403** |
| Private endpoint + DNS | connection approved; `<account>.blob.core.windows.net` resolves to `10.10.1.4` inside the VNet |
| VM → Blob, managed identity, no keys | from the VM: upload **201**, read-back returned the content |
| Tags and policy | all six tags on the resource group; three tag-inheritance policy assignments |
| Drift | a second `terraform plan` right after apply: **no changes** |
| `terraform destroy` | 27 resources destroyed, nothing left behind |

The VM-to-storage check ran on the VM through `az vm run-command`: it took a
token from the instance metadata endpoint for the VM's managed identity, then
wrote and read a blob over the private endpoint.

## Pipeline and release lifecycle

```mermaid
flowchart LR
  pr["Pull request"] --> checks["fmt · validate · test<br/>tflint · checkov · docs"]
  checks --> plans["plan every target<br/>(summary on the PR)"]
  plans --> review["review + CODEOWNERS"]
  review --> merge["merge to main"]
  merge --> pdev["plan dev"] --> adev["apply dev<br/>(saved plan)"]
  adev --> pprod["plan prod"] --> gate{"approval<br/>(prod environment)"} --> aprod["apply prod<br/>(saved plan)"]
  nightly["nightly drift check"] -. "plan, fail if not empty" .-> plans
```

| Workflow | Trigger | What it does |
|---|---|---|
| [`ci.yml`](.github/workflows/ci.yml) | PR, push to main | fmt, validate, `terraform test` (root + 4 modules), tflint, Checkov (results in the Security tab), regenerate docs, plan every target |
| [`deploy.yml`](.github/workflows/deploy.yml) | merge to main | plan, then apply dev; plan prod, wait for approval, then apply |
| [`drift.yml`](.github/workflows/drift.yml) | weekdays 05:00 UTC | plan every target and fail if Azure no longer matches the code |
| [`_terraform.yml`](.github/workflows/_terraform.yml) | called by the others | init with remote state, plan or apply one target |

The lifecycle, step by step:

1. **Branch and PR.** All changes go through a pull request into a protected `main`.
2. **Automated checks.** Formatting, validation, tests, lint and security scan
   must pass, and docs are regenerated.
3. **Plan on the PR.** A plan for every target shows the real impact on dev
   *and* prod before anyone approves.
4. **Review.** CODEOWNERS makes the platform team a required reviewer; changes
   under `environments/prod/` always need them.
5. **Merge, then dev.** The merge plans and applies dev automatically.
6. **Promote to prod.** The prod plan is produced next and waits on the `prod`
   GitHub environment, which requires a reviewer. The apply uses that exact
   saved plan, so what was approved is what runs.
7. **Watch for drift.** A nightly plan flags any change made outside Terraform.
8. **Roll back** by reverting the PR; the same pipeline applies the previous state.

When the modules are shared by more teams, they move to their own repositories
and are versioned with git tags (`source = "git::https://...//modules/network?ref=v1.2.0"`),
so environments upgrade module versions deliberately.

### Turning the pipeline on

The checks run on any fork with no setup. Plans and applies switch on once these
exist:

1. **Remote state:** a storage account with a `tfstate` container. Give the
   pipeline identity *Storage Blob Data Contributor* on it.
2. **Identity:** an Entra app registration with federated credentials for this
   repository's environments (OIDC, no secrets). It needs *Contributor* and *Role
   Based Access Control Administrator* (limited to the roles this stack assigns)
   on the target subscription.
3. **GitHub environments:** `dev-plan`, `dev`, `prod-plan` and `prod`. Add required
   reviewers to `prod`.
4. **Variables** (repository level, or per environment to use a different
   subscription for prod):

   | Variable | Value |
   |---|---|
   | `AZURE_CLIENT_ID` | app registration client ID |
   | `AZURE_TENANT_ID` | tenant ID |
   | `AZURE_SUBSCRIPTION_ID` | target subscription |
   | `TFSTATE_RESOURCE_GROUP`, `TFSTATE_STORAGE_ACCOUNT`, `TFSTATE_CONTAINER` | remote state location |
   | `ADMIN_SSH_PUBLIC_KEY` | public key for the VM admin user |

## Keeping the code clean

| Tool or process | What it catches | Where |
|---|---|---|
| `terraform fmt` | formatting | CI, pre-commit |
| `terraform validate` + input validation | type errors, bad values before they reach Azure | CI, every plan |
| `terraform test` (mocked providers) | behaviour regressions in modules, without cloud cost | CI, pre-commit |
| tflint + azurerm ruleset | invalid SKUs, deprecated syntax, naming, undocumented variables | CI, pre-commit |
| Checkov | security misconfiguration | CI (SARIF to the Security tab), pre-commit |
| terraform-docs | READMEs out of date with the code | CI regenerates, pre-commit |
| pre-commit | runs all of the above before a commit leaves the laptop | `.pre-commit-config.yaml` |
| Dependabot | outdated providers and actions | weekly PRs |
| CODEOWNERS + branch protection | unreviewed changes, especially to prod | `.github/CODEOWNERS` |
| PR template | plans not looked at, secrets in diffs | `.github/pull_request_template.md` |
| Nightly drift check | manual changes in the portal | `drift.yml` |
| Pinned versions + lock file | "works on my machine" provider differences | `versions.tf`, `.terraform.lock.hcl` |

```bash
pip install pre-commit && pre-commit install   # once
pre-commit run --all-files                     # any time
```

## Documentation

Every module README has an input/output table generated by
[terraform-docs](https://terraform-docs.io) from the variable and output
descriptions, between `BEGIN_TF_DOCS` and `END_TF_DOCS`. The `docs` job in CI
regenerates them on each pull request and pushes the result to the branch, and
the pre-commit hook does the same locally. The descriptions in the code are the
single source of truth.

## Tests

```bash
terraform init -backend=false && terraform test                      # whole configuration (9)
cd modules/network && terraform init -backend=false && terraform test   # VNet module (8)
```

| Suite | Tests | Covers |
|---|---:|---|
| `tests/` | 9 | naming, tags and tag policy, derived subnets, optional web app, prod settings, rejected inputs |
| `modules/network` | 8 | NSG per subnet, outbound default, NAT and route table only when asked, encryption, DNS links, subnet-outside-VNet guard, invalid input |
| `modules/linux_vm` | 4 | no public IP, password auth off, Trusted Launch, Entra login, auto-shutdown, input checks |
| `modules/storage_account` | 4 | no keys, no public access, TLS, versioning, private endpoint, logs, input checks |
| `modules/web_app` | 4 | HTTPS/TLS, no public or basic-auth access, VNet routing, zone redundancy guard |

All tests use `mock_provider`, so they run in seconds, in CI, with no Azure account.

## Cost and free tier

Dev is kept cheap: LRS storage, no NAT gateway, a 64 GB P6 disk and auto-shutdown
at 19:00 UTC. Prod is sized for production (a zonal VM, ZRS storage, NAT gateway).

### B-series is not available on this subscription

The plan was to run dev on **Standard_B1s**, the VM size included in the Azure
free tier. On the free-trial subscription used to build this, Azure doesn't
offer **any** B-series size in East US:

```
$ az vm list-skus --location eastus --size Standard_B --all     --query "[].{size:name, restriction:restrictions[0].reasonCode}" -o table
Size                 Restriction
-------------------  ---------------------------
Standard_B1s         NotAvailableForSubscription
Standard_B1ms        NotAvailableForSubscription
Standard_B2s         NotAvailableForSubscription
Standard_B2ats_v2    NotAvailableForSubscription
Standard_B2pts_v2    NotAvailableForSubscription
...
```

The same applies to Dv5, so the sizes in the tfvars files come from the list
the subscription *is* allowed to use, and have quota:

| Environment | Size | vCPU / RAM | Why |
|---|---|---|---|
| dev | `Standard_D2as_v4` | 2 / 8 GB | smallest available x86 size with Premium SSD and Trusted Launch |
| prod | `Standard_D2s_v4` | 2 / 8 GB | available in all three zones; Dv5 is restricted |

It's a one-line change per environment (`vm.size`). On a pay-as-you-go
subscription, B1s or B2ats_v2 in dev would bring the VM back into the free tier.
To check a subscription before applying:

```bash
az vm list-skus --location eastus --resource-type virtualMachines --all   --query "[?restrictions==\`[]\`].name" -o tsv
```

Regular costs in dev, apart from the VM: the private endpoint (about US$7 a
month) and Log Analytics ingestion.

## Reference

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.6.0, < 2.0.0 |
| azurerm | ~> 4.20 |
| random | ~> 3.6 |

## Providers

| Name | Version |
|------|---------|
| azurerm | 4.81.0 |
| random | 3.9.1 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| network | ./modules/network | n/a |
| storage | ./modules/storage_account | n/a |
| vm | ./modules/linux_vm | n/a |
| web_app | ./modules/web_app | n/a |

## Resources

| Name | Type |
|------|------|
| [azurerm_application_insights.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/application_insights) | resource |
| [azurerm_log_analytics_workspace.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/log_analytics_workspace) | resource |
| [azurerm_management_lock.resource_group](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_lock) | resource |
| [azurerm_resource_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |
| [azurerm_resource_group_policy_assignment.inherit_tag](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group_policy_assignment) | resource |
| [azurerm_role_assignment.policy_tag_contributor](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_role_assignment.vm_blob_access](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_role_assignment.web_app_telemetry](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [random_string.suffix](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/string) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| address_space | VNet address space. Must be a /22 or larger; subnets are carved from the first block (see locals.tf). | `list(string)` | n/a | yes |
| admin_ssh_public_key | SSH public key for the VM admin user. Pass it as TF_VAR_admin_ssh_public_key. | `string` | n/a | yes |
| environment | Deployment environment. | `string` | n/a | yes |
| location | Azure region (short name), e.g. eastus. | `string` | n/a | yes |
| subscription_id | Subscription to deploy into. | `string` | n/a | yes |
| tags | Business tags. owner and cost-center are mandatory; environment, region, workload and managed-by are added automatically. | `map(string)` | n/a | yes |
| tenant_id | Entra ID tenant that owns the subscription. | `string` | n/a | yes |
| enable_delete_lock | CanNotDelete lock on the resource group. Use it in prod; it blocks terraform destroy until removed. | `bool` | `false` | no |
| log_retention_days | Retention for the Log Analytics workspace. | `number` | `30` | no |
| nat_gateway_enabled | Send outbound traffic through a NAT gateway with a static IP. When off, subnets fall back to Azure's default outbound access. | `bool` | `false` | no |
| storage | Settings for the blob storage account. | ```object({ replication_type = optional(string, "LRS") containers = optional(set(string), ["data"]) soft_delete_days = optional(number, 7) })``` | `{}` | no |
| vm | Settings for the workload VM. | ```object({ size = optional(string, "Standard_B1s") zone = optional(string) admin_username = optional(string, "azureuser") os_disk = optional(object({ storage_account_type = optional(string, "Premium_LRS") size_gb = optional(number, 64) }), {}) auto_shutdown = optional(object({ enabled = optional(bool, true) time = optional(string, "1900") timezone = optional(string, "UTC") }), {}) })``` | `{}` | no |
| vm_admin_principal_ids | Entra users or groups allowed to sign in to the VM as admin. | `set(string)` | `[]` | no |
| web_app | Optional private Linux App Service with VNet integration. Off by default. | ```object({ enabled = optional(bool, false) sku_name = optional(string, "B1") worker_count = optional(number, 1) zone_balancing_enabled = optional(bool, false) health_check_path = optional(string, "/healthz") app_settings = optional(map(string), {}) application_stack = optional(object({ python_version = optional(string) node_version = optional(string) dotnet_version = optional(string) docker_image_name = optional(string) docker_registry_url = optional(string) }), { python_version = "3.12" }) })``` | `{}` | no |
| workload | Short workload name used in every resource name. | `string` | `"opella"` | no |

## Outputs

| Name | Description |
|------|-------------|
| location | Region this environment runs in. |
| log_analytics_workspace_id | Workspace receiving diagnostics, to wire up more resources or dashboards. |
| nat_gateway_public_ip | Static egress IP to allow-list at third parties. Null when the NAT gateway is off. |
| resource_group_name | Resource group holding the whole environment. Handy for az CLI commands and cost views. |
| storage_account_name | Storage account name, e.g. for az storage commands with --auth-mode login. |
| storage_blob_endpoint | Blob endpoint. Resolves to the private endpoint from inside the VNet. |
| subnets | Subnet IDs, names and ranges, for anyone adding resources to this network. |
| tags | Tags applied to every resource, to check the labelling at a glance. |
| vm_name | Name of the workload VM. |
| vm_principal_id | Managed identity of the VM, for granting it access to more resources. |
| vm_private_ip | Private IP of the VM. It has no public IP. |
| vnet_id | VNet ID, needed to peer this environment with a hub or another region. |
| web_app_default_hostname | Hostname of the optional web app, or null when it is off. |
<!-- END_TF_DOCS -->
