output "id" {
  description = "Resource ID of the storage account, for role assignments."
  value       = azurerm_storage_account.this.id
}

output "name" {
  description = "Name of the storage account."
  value       = azurerm_storage_account.this.name
}

output "primary_blob_endpoint" {
  description = "Blob endpoint. Resolves to the private endpoint from inside the VNet."
  value       = azurerm_storage_account.this.primary_blob_endpoint
}

output "container_names" {
  description = "Names of the containers created."
  value       = sort([for c in azurerm_storage_container.this : c.name])
}

output "private_endpoint_ip" {
  description = "Private IP of the blob private endpoint, or null when none was created."
  value       = one(azurerm_private_endpoint.blob[*].private_service_connection[0].private_ip_address)
}
