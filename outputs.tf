output "resource_group_name" {
  description = "Resource group holding the whole environment. Handy for az CLI commands and cost views."
  value       = azurerm_resource_group.this.name
}

output "location" {
  description = "Region this environment runs in."
  value       = azurerm_resource_group.this.location
}

output "tags" {
  description = "Tags applied to every resource, to check the labelling at a glance."
  value       = local.tags
}

output "vnet_id" {
  description = "VNet ID, needed to peer this environment with a hub or another region."
  value       = module.network.vnet_id
}

output "subnets" {
  description = "Subnet IDs, names and ranges, for anyone adding resources to this network."
  value       = module.network.subnets
}

output "nat_gateway_public_ip" {
  description = "Static egress IP to allow-list at third parties. Null when the NAT gateway is off."
  value       = module.network.nat_gateway_public_ip
}

output "vm_name" {
  description = "Name of the workload VM."
  value       = module.vm.name
}

output "vm_private_ip" {
  description = "Private IP of the VM. It has no public IP."
  value       = module.vm.private_ip_address
}

output "vm_principal_id" {
  description = "Managed identity of the VM, for granting it access to more resources."
  value       = module.vm.principal_id
}

output "storage_account_name" {
  description = "Storage account name, e.g. for az storage commands with --auth-mode login."
  value       = module.storage.name
}

output "storage_blob_endpoint" {
  description = "Blob endpoint. Resolves to the private endpoint from inside the VNet."
  value       = module.storage.primary_blob_endpoint
}

output "log_analytics_workspace_id" {
  description = "Workspace receiving diagnostics, to wire up more resources or dashboards."
  value       = azurerm_log_analytics_workspace.this.id
}

output "web_app_default_hostname" {
  description = "Hostname of the optional web app, or null when it is off."
  value       = one(module.web_app[*].default_hostname)
}
