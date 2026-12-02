variable "name" {
  description = "Name of the virtual network, e.g. vnet-opella-dev-eus."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}[a-zA-Z0-9_]$", var.name))
    error_message = "name must be 2-64 characters: letters, digits, '.', '-' or '_', starting with a letter or digit."
  }
}

variable "resource_group_name" {
  description = "Resource group for every resource in this module."
  type        = string
}

variable "location" {
  description = "Azure region, e.g. eastus."
  type        = string
}

variable "address_space" {
  description = "Address space of the VNet. Plan it so environments and regions never overlap; they may be peered later."
  type        = list(string)

  validation {
    condition     = length(var.address_space) > 0 && alltrue([for cidr in var.address_space : can(cidrhost(cidr, 0))])
    error_message = "address_space must contain at least one valid CIDR block."
  }
}

variable "dns_servers" {
  description = "Custom DNS servers. Leave empty to use Azure-provided DNS."
  type        = list(string)
  default     = []
}

variable "subnets" {
  description = <<-EOT
    Subnets keyed by role (the key is what callers use to look up IDs in the outputs).
    Every subnet gets its own NSG built from security_rules, keyed by rule name.
    attach_nat_gateway / attach_route_table connect the subnet to the optional
    NAT gateway and route table created by this module.
  EOT
  type = map(object({
    name                              = string
    address_prefix                    = string
    service_endpoints                 = optional(list(string), [])
    private_endpoint_network_policies = optional(string, "Enabled")
    default_outbound_access_enabled   = optional(bool, false)
    attach_nat_gateway                = optional(bool, false)
    attach_route_table                = optional(bool, false)
    delegation = optional(object({
      name    = string
      service = string
      actions = list(string)
    }))
    security_rules = optional(map(object({
      priority                     = number
      direction                    = string
      access                       = string
      protocol                     = string
      source_address_prefix        = optional(string)
      source_address_prefixes      = optional(list(string))
      source_port_range            = optional(string, "*")
      destination_address_prefix   = optional(string)
      destination_address_prefixes = optional(list(string))
      destination_port_range       = optional(string)
      destination_port_ranges      = optional(list(string))
      description                  = optional(string)
    })), {})
  }))

  validation {
    condition     = length(var.subnets) > 0
    error_message = "Define at least one subnet."
  }

  validation {
    condition     = alltrue([for s in values(var.subnets) : can(cidrhost(s.address_prefix, 0))])
    error_message = "Every subnet address_prefix must be a valid CIDR block."
  }

  validation {
    condition = alltrue([
      for s in values(var.subnets) :
      contains(["Enabled", "Disabled", "NetworkSecurityGroupEnabled", "RouteTableEnabled"], s.private_endpoint_network_policies)
    ])
    error_message = "private_endpoint_network_policies must be Enabled, Disabled, NetworkSecurityGroupEnabled or RouteTableEnabled."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.subnets) : [
        for r in values(s.security_rules) :
        r.priority >= 100 && r.priority <= 4096 &&
        contains(["Inbound", "Outbound"], r.direction) &&
        contains(["Allow", "Deny"], r.access) &&
        contains(["Tcp", "Udp", "Icmp", "Esp", "Ah", "*"], r.protocol)
      ]
    ]))
    error_message = "Each NSG rule needs priority 100-4096, direction Inbound|Outbound, access Allow|Deny and a valid protocol."
  }
}

# ---------------------------------------------------------------------------
# Optional features. All off by default.
# ---------------------------------------------------------------------------

variable "route_table" {
  description = "Optional route table for subnets with attach_route_table = true, e.g. to force egress through a firewall."
  type = object({
    bgp_route_propagation_enabled = optional(bool, false)
    routes = map(object({
      address_prefix         = string
      next_hop_type          = string
      next_hop_in_ip_address = optional(string)
    }))
  })
  default = null

  validation {
    condition = var.route_table == null ? true : alltrue([
      for r in values(var.route_table.routes) :
      contains(["VirtualNetworkGateway", "VnetLocal", "Internet", "VirtualAppliance", "None"], r.next_hop_type)
    ])
    error_message = "next_hop_type must be VirtualNetworkGateway, VnetLocal, Internet, VirtualAppliance or None."
  }
}

variable "private_dns_zones" {
  description = "Private DNS zones to create and link to this VNet, e.g. privatelink.blob.core.windows.net."
  type        = set(string)
  default     = []
}

variable "ddos_protection_plan_id" {
  description = "ID of an existing DDoS Network Protection plan. Plans are expensive and usually shared at org level, so this module only links to one."
  type        = string
  default     = null
}

variable "encryption_enforcement" {
  description = "Turn on VNet encryption. AllowUnencrypted or DropUnencrypted; null leaves it off. Needs VM sizes that support it."
  type        = string
  default     = null

  validation {
    condition     = var.encryption_enforcement == null ? true : contains(["AllowUnencrypted", "DropUnencrypted"], var.encryption_enforcement)
    error_message = "encryption_enforcement must be null, AllowUnencrypted or DropUnencrypted."
  }
}

variable "flow_log" {
  description = "Optional VNet flow logs (the successor to NSG flow logs), with optional Traffic Analytics."
  type = object({
    network_watcher_name                = string
    network_watcher_resource_group_name = string
    storage_account_id                  = string
    retention_days                      = optional(number, 90)
    traffic_analytics = optional(object({
      workspace_id          = string
      workspace_region      = string
      workspace_resource_id = string
      interval_in_minutes   = optional(number, 10)
    }))
  })
  default = null
}

variable "tags" {
  description = "Tags applied to every resource in this module."
  type        = map(string)
  default     = {}
}
