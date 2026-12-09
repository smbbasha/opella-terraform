# network

Reusable Azure virtual network module.

- Subnets are passed as a map keyed by role. Each one gets **its own NSG**, built
  from the rules you pass, so a rule for one tier never opens another.
- Default outbound internet access is **off** for every subnet unless you ask for it.
- Optional, all off by default: NAT gateway (static egress IP), route table
  (force traffic through a firewall), private DNS zones, VNet flow logs with
  Traffic Analytics, DDoS protection plan link, VNet encryption.
- A precondition stops the plan if any subnet falls outside the address space.

```hcl
module "network" {
  source = "./modules/network"

  name                = "vnet-opella-dev-eus"
  resource_group_name = "rg-opella-dev-eus"
  location            = "eastus"
  address_space       = ["10.10.0.0/22"]
  private_dns_zones   = ["privatelink.blob.core.windows.net"]

  subnets = {
    workload = {
      name           = "snet-workload"
      address_prefix = "10.10.0.0/24"
      security_rules = {
        allow-ssh-from-vnet = {
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_address_prefix      = "VirtualNetwork"
          destination_address_prefix = "10.10.0.0/24"
          destination_port_range     = "22"
        }
      }
    }
  }

  # optional
  route_table = {
    routes = {
      default-via-firewall = {
        address_prefix         = "0.0.0.0/0"
        next_hop_type          = "VirtualAppliance"
        next_hop_in_ip_address = "10.0.0.4"
      }
    }
  }
}
```

### Why these outputs

| Output | Used for |
|---|---|
| `subnet_ids` / `subnets` | Placing VMs, private endpoints and app integrations in the right subnet |
| `vnet_id` / `vnet_name` | Peering, private DNS links, flow logs |
| `network_security_group_ids` | Adding rules from another module without owning the NSG |
| `private_dns_zone_ids` | DNS zone groups on private endpoints |
| `nat_gateway_public_ip` | Allow-listing the egress IP at partners |
| `address_space`, `route_table_id` | Firewall rules, peering plans, extra route associations |

### Tests

`terraform init -backend=false && terraform test` - 8 plan-only tests with a
mocked provider (no Azure access): defaults, NAT only where asked, route table and
optional features, and rejection of subnets outside the VNet, bad NSG rules,
invalid CIDRs and unknown options.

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
| [azurerm_nat_gateway.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/nat_gateway) | resource |
| [azurerm_nat_gateway_public_ip_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/nat_gateway_public_ip_association) | resource |
| [azurerm_network_security_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_security_group) | resource |
| [azurerm_network_watcher_flow_log.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_watcher_flow_log) | resource |
| [azurerm_private_dns_zone.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone) | resource |
| [azurerm_private_dns_zone_virtual_network_link.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone_virtual_network_link) | resource |
| [azurerm_public_ip.nat](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/public_ip) | resource |
| [azurerm_route_table.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/route_table) | resource |
| [azurerm_subnet.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet) | resource |
| [azurerm_subnet_nat_gateway_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_nat_gateway_association) | resource |
| [azurerm_subnet_network_security_group_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_network_security_group_association) | resource |
| [azurerm_subnet_route_table_association.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_route_table_association) | resource |
| [azurerm_virtual_network.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| address_space | Address space of the VNet. Plan it so environments and regions never overlap; they may be peered later. | `list(string)` | n/a | yes |
| location | Azure region, e.g. eastus. | `string` | n/a | yes |
| name | Name of the virtual network, e.g. vnet-opella-dev-eus. | `string` | n/a | yes |
| resource_group_name | Resource group for every resource in this module. | `string` | n/a | yes |
| subnets | Subnets keyed by role (the key is what callers use to look up IDs in the outputs). Every subnet gets its own NSG built from security_rules, keyed by rule name. attach_nat_gateway / attach_route_table connect the subnet to the optional NAT gateway and route table created by this module. | ```map(object({ name = string address_prefix = string service_endpoints = optional(list(string), []) private_endpoint_network_policies = optional(string, "Enabled") default_outbound_access_enabled = optional(bool, false) attach_nat_gateway = optional(bool, false) attach_route_table = optional(bool, false) delegation = optional(object({ name = string service = string actions = list(string) })) security_rules = optional(map(object({ priority = number direction = string access = string protocol = string source_address_prefix = optional(string) source_address_prefixes = optional(list(string)) source_port_range = optional(string, "*") destination_address_prefix = optional(string) destination_address_prefixes = optional(list(string)) destination_port_range = optional(string) destination_port_ranges = optional(list(string)) description = optional(string) })), {}) }))``` | n/a | yes |
| ddos_protection_plan_id | ID of an existing DDoS Network Protection plan. Plans are expensive and usually shared at org level, so this module only links to one. | `string` | `null` | no |
| dns_servers | Custom DNS servers. Leave empty to use Azure-provided DNS. | `list(string)` | `[]` | no |
| encryption_enforcement | Turn on VNet encryption. AllowUnencrypted or DropUnencrypted; null leaves it off. Needs VM sizes that support it. | `string` | `null` | no |
| flow_log | Optional VNet flow logs (the successor to NSG flow logs), with optional Traffic Analytics. | ```object({ network_watcher_name = string network_watcher_resource_group_name = string storage_account_id = string retention_days = optional(number, 90) traffic_analytics = optional(object({ workspace_id = string workspace_region = string workspace_resource_id = string interval_in_minutes = optional(number, 10) })) })``` | `null` | no |
| private_dns_zones | Private DNS zones to create and link to this VNet, e.g. privatelink.blob.core.windows.net. | `set(string)` | `[]` | no |
| route_table | Optional route table for subnets with attach_route_table = true, e.g. to force egress through a firewall. | ```object({ bgp_route_propagation_enabled = optional(bool, false) routes = map(object({ address_prefix = string next_hop_type = string next_hop_in_ip_address = optional(string) })) })``` | `null` | no |
| tags | Tags applied to every resource in this module. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| address_space | Address space of the VNet, for firewall rules and peering plans. |
| nat_gateway_public_ip | Egress IP of the NAT gateway, to allow-list at third parties. Null when no NAT gateway exists. |
| network_security_group_ids | NSG IDs keyed by subnet role, so callers can add rules without redefining the NSG. |
| private_dns_zone_ids | Private DNS zone IDs keyed by zone name, for private endpoint DNS zone groups. |
| route_table_id | ID of the route table, or null when none was created. |
| subnet_ids | Subnet IDs keyed by role. This is what other resources (VMs, private endpoints) plug into. |
| subnets | ID, name, address prefix and NSG of each subnet, keyed by role. |
| vnet_id | Resource ID of the VNet. Needed for peering, private DNS links and flow logs. |
| vnet_name | Name of the VNet. Needed by resources that reference it by name, such as peerings. |
<!-- END_TF_DOCS -->
