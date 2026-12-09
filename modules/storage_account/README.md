# storage_account

Blob storage that is private by default:

- no account keys or SAS (Entra ID only), no anonymous access, no public network
- private endpoint for the blob service (optional input)
- TLS 1.2, infrastructure encryption, versioning, change feed, soft delete
- read/write/delete logs to Log Analytics (optional input)
- containers are created through Azure Resource Manager, so Terraform works
  even though the data plane is closed to the internet

```hcl
module "storage" {
  source = "./modules/storage_account"

  name                = "stopelladeveusab12"
  resource_group_name = "rg-opella-dev-eus"
  location            = "eastus"
  containers          = ["data"]

  private_endpoint = {
    subnet_id            = module.network.subnet_ids["private_endpoints"]
    private_dns_zone_ids = [module.network.private_dns_zone_ids["privatelink.blob.core.windows.net"]]
  }
}
```

Tests: `terraform init -backend=false && terraform test`

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.6.0 |
| azurerm | >= 4.20, < 5.16 |

## Providers

| Name | Version |
|------|---------|
| azurerm | >= 4.20, < 5.16 |

## Resources

| Name | Type |
|------|------|
| [azurerm_monitor_diagnostic_setting.blob](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_private_endpoint.blob](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |
| [azurerm_storage_account.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_account) | resource |
| [azurerm_storage_container.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_container) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| location | Azure region. | `string` | n/a | yes |
| name | Storage account name: 3-24 lowercase letters and digits, globally unique. | `string` | n/a | yes |
| resource_group_name | Resource group for every resource in this module. | `string` | n/a | yes |
| containers | Private blob containers to create. | `set(string)` | `[]` | no |
| diagnostics | Send blob read/write/delete logs to this Log Analytics workspace. Null skips diagnostics. | ```object({ log_analytics_workspace_id = string })``` | `null` | no |
| private_endpoint | Private endpoint for the blob service. Leave null only if public access is handled some other way. | ```object({ subnet_id = string private_dns_zone_ids = list(string) })``` | `null` | no |
| replication_type | Redundancy. LRS is enough for dev; use ZRS or GZRS in prod. | `string` | `"LRS"` | no |
| soft_delete_days | How long deleted blobs and containers can be recovered. | `number` | `7` | no |
| tags | Tags applied to every resource in this module. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| container_names | Names of the containers created. |
| id | Resource ID of the storage account, for role assignments. |
| name | Name of the storage account. |
| primary_blob_endpoint | Blob endpoint. Resolves to the private endpoint from inside the VNet. |
| private_endpoint_ip | Private IP of the blob private endpoint, or null when none was created. |
<!-- END_TF_DOCS -->
