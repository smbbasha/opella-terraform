locals {
  short_name = trimprefix(var.name, "vnet-")

  nat_subnets   = { for key, subnet in var.subnets : key => subnet if subnet.attach_nat_gateway }
  route_subnets = { for key, subnet in var.subnets : key => subnet if subnet.attach_route_table }
  create_nat    = length(local.nat_subnets) > 0

  # A subnet fits when its prefix is at least as long as the VNet range and both
  # share the same network address at the VNet's prefix length.
  subnets_outside_vnet = [
    for key, subnet in var.subnets : key
    if !anytrue([
      for space in var.address_space :
      tonumber(split("/", subnet.address_prefix)[1]) >= tonumber(split("/", space)[1]) &&
      cidrsubnet("${cidrhost(subnet.address_prefix, 0)}/${split("/", space)[1]}", 0, 0) == cidrsubnet(space, 0, 0)
    ])
  ]
}

resource "azurerm_virtual_network" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = var.address_space
  dns_servers         = var.dns_servers
  tags                = var.tags

  dynamic "ddos_protection_plan" {
    for_each = var.ddos_protection_plan_id == null ? [] : [var.ddos_protection_plan_id]

    content {
      id     = ddos_protection_plan.value
      enable = true
    }
  }

  dynamic "encryption" {
    for_each = var.encryption_enforcement == null ? [] : [var.encryption_enforcement]

    content {
      enforcement = encryption.value
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.subnets_outside_vnet) == 0
      error_message = "These subnets are outside the VNet address space: ${join(", ", local.subnets_outside_vnet)}."
    }

    precondition {
      condition     = length(local.route_subnets) == 0 || var.route_table != null
      error_message = "A subnet sets attach_route_table = true but no route_table was given."
    }
  }
}

resource "azurerm_subnet" "this" {
  for_each = var.subnets

  name                 = each.value.name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [each.value.address_prefix]
  service_endpoints    = each.value.service_endpoints

  private_endpoint_network_policies = each.value.private_endpoint_network_policies
  default_outbound_access_enabled   = each.value.default_outbound_access_enabled

  dynamic "delegation" {
    for_each = each.value.delegation == null ? [] : [each.value.delegation]

    content {
      name = delegation.value.name

      service_delegation {
        name    = delegation.value.service
        actions = delegation.value.actions
      }
    }
  }
}

# One NSG per subnet, so a rule for one tier never opens another.
resource "azurerm_network_security_group" "this" {
  for_each = var.subnets

  name                = "nsg-${trimprefix(each.value.name, "snet-")}-${local.short_name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  dynamic "security_rule" {
    for_each = each.value.security_rules

    content {
      name                         = security_rule.key
      priority                     = security_rule.value.priority
      direction                    = security_rule.value.direction
      access                       = security_rule.value.access
      protocol                     = security_rule.value.protocol
      description                  = security_rule.value.description
      source_port_range            = security_rule.value.source_port_range
      source_address_prefix        = security_rule.value.source_address_prefix
      source_address_prefixes      = security_rule.value.source_address_prefixes
      destination_address_prefix   = security_rule.value.destination_address_prefix
      destination_address_prefixes = security_rule.value.destination_address_prefixes
      destination_port_range       = security_rule.value.destination_port_range
      destination_port_ranges      = security_rule.value.destination_port_ranges
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = var.subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

# ---------------------------------------------------------------------------
# NAT gateway: one static egress IP for subnets that have default outbound
# access turned off. Created only when a subnet asks for it.
# ---------------------------------------------------------------------------

resource "azurerm_public_ip" "nat" {
  count = local.create_nat ? 1 : 0

  name                = "pip-ng-${local.short_name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "this" {
  count = local.create_nat ? 1 : 0

  name                    = "ng-${local.short_name}"
  resource_group_name     = var.resource_group_name
  location                = var.location
  sku_name                = "Standard"
  idle_timeout_in_minutes = 4
  tags                    = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  count = local.create_nat ? 1 : 0

  nat_gateway_id       = azurerm_nat_gateway.this[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "this" {
  for_each = local.nat_subnets

  subnet_id      = azurerm_subnet.this[each.key].id
  nat_gateway_id = azurerm_nat_gateway.this[0].id
}

# ---------------------------------------------------------------------------
# Route table
# ---------------------------------------------------------------------------

resource "azurerm_route_table" "this" {
  count = var.route_table == null ? 0 : 1

  name                          = "rt-${local.short_name}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  bgp_route_propagation_enabled = var.route_table.bgp_route_propagation_enabled
  tags                          = var.tags

  dynamic "route" {
    for_each = var.route_table.routes

    content {
      name                   = route.key
      address_prefix         = route.value.address_prefix
      next_hop_type          = route.value.next_hop_type
      next_hop_in_ip_address = route.value.next_hop_in_ip_address
    }
  }
}

resource "azurerm_subnet_route_table_association" "this" {
  for_each = var.route_table == null ? {} : local.route_subnets

  subnet_id      = azurerm_subnet.this[each.key].id
  route_table_id = azurerm_route_table.this[0].id
}

# ---------------------------------------------------------------------------
# Private DNS
# ---------------------------------------------------------------------------

resource "azurerm_private_dns_zone" "this" {
  for_each = var.private_dns_zones

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = var.private_dns_zones

  name                  = "link-${var.name}"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.this[each.key].name
  virtual_network_id    = azurerm_virtual_network.this.id
  registration_enabled  = false
  tags                  = var.tags
}

# ---------------------------------------------------------------------------
# VNet flow logs
# ---------------------------------------------------------------------------

resource "azurerm_network_watcher_flow_log" "this" {
  #checkov:skip=CKV_AZURE_12:Retention comes from var.flow_log.retention_days, which defaults to 90 days. Checkov can't read optional() defaults.
  count = var.flow_log == null ? 0 : 1

  name                 = "fl-${var.name}"
  network_watcher_name = var.flow_log.network_watcher_name
  resource_group_name  = var.flow_log.network_watcher_resource_group_name
  target_resource_id   = azurerm_virtual_network.this.id
  storage_account_id   = var.flow_log.storage_account_id
  enabled              = true
  version              = 2
  tags                 = var.tags

  retention_policy {
    enabled = true
    days    = var.flow_log.retention_days
  }

  dynamic "traffic_analytics" {
    for_each = var.flow_log.traffic_analytics == null ? [] : [var.flow_log.traffic_analytics]

    content {
      enabled               = true
      workspace_id          = traffic_analytics.value.workspace_id
      workspace_region      = traffic_analytics.value.workspace_region
      workspace_resource_id = traffic_analytics.value.workspace_resource_id
      interval_in_minutes   = traffic_analytics.value.interval_in_minutes
    }
  }
}
