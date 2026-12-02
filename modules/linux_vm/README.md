# linux_vm

Linux VM for private use:

- no public IP; SSH keys only (password login disabled)
- Trusted Launch (Secure Boot + vTPM), managed boot diagnostics
- system-assigned managed identity
- optional Entra ID SSH login, with admin access granted to Entra users or groups
- optional daily auto-shutdown (on by default, useful in dev)

```hcl
module "vm" {
  source = "./modules/linux_vm"

  name                 = "vm-opella-dev-eus-01"
  resource_group_name  = "rg-opella-dev-eus"
  location             = "eastus"
  subnet_id            = module.network.subnet_ids["workload"]
  admin_ssh_public_key = var.admin_ssh_public_key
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
| [azurerm_dev_test_global_vm_shutdown_schedule.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/dev_test_global_vm_shutdown_schedule) | resource |
| [azurerm_linux_virtual_machine.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/linux_virtual_machine) | resource |
| [azurerm_network_interface.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_interface) | resource |
| [azurerm_role_assignment.admin_login](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_virtual_machine_extension.entra_login](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_machine_extension) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| admin_ssh_public_key | SSH public key for the admin user (OpenSSH format). | `string` | n/a | yes |
| location | Azure region. | `string` | n/a | yes |
| name | VM name, also used as the host name, e.g. vm-opella-dev-eus-01. | `string` | n/a | yes |
| resource_group_name | Resource group for every resource in this module. | `string` | n/a | yes |
| subnet_id | Subnet for the VM's NIC. The VM never gets a public IP. | `string` | n/a | yes |
| admin_principal_ids | Entra object IDs (users or groups) given 'Virtual Machine Administrator Login' on this VM. | `set(string)` | `[]` | no |
| admin_username | Local admin user. Only SSH keys are accepted; password login is disabled. | `string` | `"azureuser"` | no |
| auto_shutdown | Shut the VM down every day at a fixed time. Saves money in dev; set enabled = false in prod. | ```object({ enabled = optional(bool, true) time = optional(string, "1900") timezone = optional(string, "UTC") })``` | `{}` | no |
| entra_login_enabled | Install the Entra ID SSH login extension so people sign in with their Entra account instead of shared keys. | `bool` | `true` | no |
| os_disk | OS disk settings. 64 GB Premium SSD matches the free-tier P6 allowance. | ```object({ storage_account_type = optional(string, "Premium_LRS") size_gb = optional(number, 64) })``` | `{}` | no |
| size | VM size. Standard_B1s is free-tier eligible where the subscription allows it. | `string` | `"Standard_B1s"` | no |
| source_image | Marketplace image. | ```object({ publisher = string offer = string sku = string version = string })``` | ```{ "offer": "ubuntu-24_04-lts", "publisher": "Canonical", "sku": "server", "version": "latest" }``` | no |
| tags | Tags applied to every resource in this module. | `map(string)` | `{}` | no |
| zone | Availability zone (1, 2 or 3). Null lets Azure choose. | `string` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| admin_username | Local admin user name. |
| id | Resource ID of the VM. |
| name | Name of the VM. |
| principal_id | Object ID of the VM's managed identity, for granting it access to other resources. |
| private_ip_address | Private IP of the VM. It has no public IP; reach it from inside the VNet, Bastion or VPN. |
<!-- END_TF_DOCS -->
