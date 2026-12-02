locals {
  # ---------------------------------------------------------------------------
  # Naming: <type>-<workload>-<environment>-<region code>, e.g. vnet-opella-dev-eus.
  # Regions not listed fall back to the full name.
  # ---------------------------------------------------------------------------
  region_codes = {
    eastus        = "eus"
    eastus2       = "eus2"
    centralus     = "cus"
    westus2       = "wus2"
    westus3       = "wus3"
    northeurope   = "neu"
    westeurope    = "weu"
    uksouth       = "uks"
    centralindia  = "cin"
    southeastasia = "sea"
  }

  region_code = lookup(local.region_codes, var.location, var.location)
  name_suffix = "${var.workload}-${var.environment}-${local.region_code}"

  # Storage account names allow no hyphens and must be globally unique.
  storage_account_name = "${substr("st${var.workload}${var.environment}${local.region_code}", 0, 20)}${random_string.suffix.result}"

  # Every resource gets the business tags plus these. Policy copies the
  # inherited ones from the resource group onto anything created outside Terraform.
  tags = merge(var.tags, {
    environment = var.environment
    region      = var.location
    workload    = var.workload
    managed-by  = "terraform"
  })
  inherited_tags = toset(["environment", "owner", "cost-center"])

  # ---------------------------------------------------------------------------
  # Subnets are carved from the first address block, so an environment only
  # chooses its range. For a /22:
  #
  #   x.x.0.0/24    snet-workload           VMs
  #   x.x.1.0/25    snet-private-endpoints  private endpoints
  #   x.x.1.128/25  (free)
  #   x.x.2.0/24    snet-app-integration    only when the web app is on
  #   x.x.3.0/24    (free)                  e.g. AzureBastionSubnet later
  # ---------------------------------------------------------------------------
  vnet_cidr   = var.address_space[0]
  vnet_prefix = tonumber(split("/", local.vnet_cidr)[1])

  workload_prefix          = cidrsubnet(local.vnet_cidr, 24 - local.vnet_prefix, 0)
  private_endpoints_prefix = cidrsubnet(local.vnet_cidr, 25 - local.vnet_prefix, 2)
  app_integration_prefix   = cidrsubnet(local.vnet_cidr, 24 - local.vnet_prefix, 2)

  deny_all_inbound = {
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
    description                = "Overrides the default AllowVnetInBound rule."
  }

  base_subnets = {
    workload = {
      name                            = "snet-workload"
      address_prefix                  = local.workload_prefix
      attach_nat_gateway              = var.nat_gateway_enabled
      default_outbound_access_enabled = !var.nat_gateway_enabled
      security_rules = {
        allow-ssh-from-vnet = {
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_address_prefix      = "VirtualNetwork"
          destination_address_prefix = local.workload_prefix
          destination_port_range     = "22"
          description                = "SSH from inside the VNet only (Bastion, VPN or peered networks)."
        }
        deny-all-inbound = local.deny_all_inbound
      }
    }

    private_endpoints = {
      name           = "snet-private-endpoints"
      address_prefix = local.private_endpoints_prefix
      security_rules = {
        allow-https-from-vnet = {
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_address_prefix      = "VirtualNetwork"
          destination_address_prefix = local.private_endpoints_prefix
          destination_port_range     = "443"
          description                = "HTTPS to private endpoints from inside the VNet."
        }
        deny-all-inbound = local.deny_all_inbound
      }
    }
  }

  web_app_subnets = var.web_app.enabled ? {
    app_integration = {
      name                            = "snet-app-integration"
      address_prefix                  = local.app_integration_prefix
      attach_nat_gateway              = var.nat_gateway_enabled
      default_outbound_access_enabled = !var.nat_gateway_enabled
      delegation = {
        name    = "app-service"
        service = "Microsoft.Web/serverFarms"
        actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
      }
      security_rules = {
        deny-all-inbound = local.deny_all_inbound
      }
    }
  } : {}

  subnets = merge(local.base_subnets, local.web_app_subnets)

  private_dns_zones = concat(
    ["privatelink.blob.core.windows.net"],
    var.web_app.enabled ? ["privatelink.azurewebsites.net"] : [],
  )
}
