output "vnet_id" {
  description = "Resource ID of the VNet. Needed for peering, private DNS links and flow logs."
  value       = azurerm_virtual_network.this.id
}

output "vnet_name" {
  description = "Name of the VNet. Needed by resources that reference it by name, such as peerings."
  value       = azurerm_virtual_network.this.name
}

output "address_space" {
  description = "Address space of the VNet, for firewall rules and peering plans."
  value       = azurerm_virtual_network.this.address_space
}

output "subnet_ids" {
  description = "Subnet IDs keyed by role. This is what other resources (VMs, private endpoints) plug into."
  value       = { for key, subnet in azurerm_subnet.this : key => subnet.id }
}

output "subnets" {
  description = "ID, name, address prefix and NSG of each subnet, keyed by role."
  value = {
    for key, subnet in azurerm_subnet.this : key => {
      id             = subnet.id
      name           = subnet.name
      address_prefix = one(subnet.address_prefixes)
      nsg_id         = azurerm_network_security_group.this[key].id
    }
  }
}

output "network_security_group_ids" {
  description = "NSG IDs keyed by subnet role, so callers can add rules without redefining the NSG."
  value       = { for key, nsg in azurerm_network_security_group.this : key => nsg.id }
}

output "private_dns_zone_ids" {
  description = "Private DNS zone IDs keyed by zone name, for private endpoint DNS zone groups."
  value       = { for name, zone in azurerm_private_dns_zone.this : name => zone.id }
}

output "nat_gateway_public_ip" {
  description = "Egress IP of the NAT gateway, to allow-list at third parties. Null when no NAT gateway exists."
  value       = one(azurerm_public_ip.nat[*].ip_address)
}

output "route_table_id" {
  description = "ID of the route table, or null when none was created."
  value       = one(azurerm_route_table.this[*].id)
}
