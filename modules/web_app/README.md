# web_app

Optional Linux App Service, locked down for private use:

- no public network access; reachable through a private endpoint
- outbound traffic routed through a delegated subnet (VNet integration)
- HTTPS only, TLS 1.2+, FTP and basic-auth publishing disabled
- access restrictions default to Deny on both the app and SCM site
- system-assigned managed identity
- diagnostic logs sent to Log Analytics

Switched on from the root with `web_app = { enabled = true }`.

Tests: `terraform init -backend=false && terraform test`

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.6.0 |
| azurerm | >= 4.20, < 5.17 |

## Providers

| Name | Version |
|------|---------|
| azurerm | >= 4.20, < 5.17 |

## Resources

| Name | Type |
|------|------|
| [azurerm_linux_web_app.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/linux_web_app) | resource |
| [azurerm_monitor_diagnostic_setting.web_app](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_private_endpoint.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |
| [azurerm_service_plan.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/service_plan) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| application_insights_connection_string | Application Insights connection string. | `string` | n/a | yes |
| application_stack | Runtime. Exactly one of python_version, node_version, dotnet_version or docker_image_name. | ```object({ python_version = optional(string) node_version = optional(string) dotnet_version = optional(string) docker_image_name = optional(string) docker_registry_url = optional(string) })``` | n/a | yes |
| integration_subnet_id | Subnet delegated to Microsoft.Web/serverFarms for outbound VNet integration. | `string` | n/a | yes |
| location | Azure region. | `string` | n/a | yes |
| log_analytics_workspace_id | Workspace that receives the diagnostic logs. | `string` | n/a | yes |
| name | Name of the web app. Must be globally unique. | `string` | n/a | yes |
| private_dns_zone_ids | Private DNS zone(s) for privatelink.azurewebsites.net. | `list(string)` | n/a | yes |
| private_endpoint_subnet_id | Subnet that holds the private endpoint NIC. | `string` | n/a | yes |
| resource_group_name | Resource group for every resource in this module. | `string` | n/a | yes |
| service_plan_name | Name of the App Service plan. | `string` | n/a | yes |
| sku_name | App Service plan SKU. | `string` | n/a | yes |
| app_settings | Application settings. Use Key Vault references for secrets. | `map(string)` | `{}` | no |
| diagnostic_log_categories | App Service log categories sent to Log Analytics. | `list(string)` | ```[ "AppServiceHTTPLogs", "AppServiceConsoleLogs", "AppServiceAppLogs", "AppServiceAuditLogs", "AppServiceIPSecAuditLogs", "AppServicePlatformLogs" ]``` | no |
| health_check_path | Health probe path. | `string` | `"/healthz"` | no |
| minimum_tls_version | Lowest TLS version accepted by the app and its SCM site. | `string` | `"1.2"` | no |
| public_network_access_enabled | Allow traffic from the internet. | `bool` | `false` | no |
| tags | Tags applied to every resource. | `map(string)` | `{}` | no |
| worker_count | Number of plan instances. | `number` | `1` | no |
| zone_balancing_enabled | Spread instances across availability zones. | `bool` | `false` | no |

## Outputs

| Name | Description |
|------|-------------|
| default_hostname | Default hostname of the web app. |
| id | Resource ID of the web app. |
| name | Name of the web app. |
| principal_id | Object ID of the system-assigned managed identity. |
| private_endpoint_ip | Private IP address of the web app's private endpoint. |
| service_plan_id | Resource ID of the App Service plan. |
<!-- END_TF_DOCS -->
