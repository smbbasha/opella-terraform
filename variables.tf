# ---------------------------------------------------------------------------
# Where to deploy. Never stored in the repo: pass them as TF_VAR_subscription_id
# and TF_VAR_tenant_id, or let Terraform prompt.
# ---------------------------------------------------------------------------

variable "subscription_id" {
  description = "Subscription to deploy into."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.subscription_id))
    error_message = "subscription_id must be a subscription GUID."
  }
}

variable "tenant_id" {
  description = "Entra ID tenant that owns the subscription."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.tenant_id))
    error_message = "tenant_id must be a tenant GUID."
  }
}

# ---------------------------------------------------------------------------
# Identity of the deployment. These drive every name and tag.
# ---------------------------------------------------------------------------

variable "workload" {
  description = "Short workload name used in every resource name."
  type        = string
  default     = "opella"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,9}$", var.workload))
    error_message = "workload must be 2-10 lowercase letters or digits and start with a letter."
  }
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["dev", "test", "uat", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, uat, prod."
  }
}

variable "location" {
  description = "Azure region (short name), e.g. eastus."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+$", var.location))
    error_message = "Use the short region name, e.g. eastus."
  }
}

variable "tags" {
  description = "Business tags. owner and cost-center are mandatory; environment, region, workload and managed-by are added automatically."
  type        = map(string)

  validation {
    condition     = alltrue([for key in ["owner", "cost-center"] : length(trimspace(lookup(var.tags, key, ""))) > 0])
    error_message = "tags must include non-empty owner and cost-center values."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : can(regex("^[a-z][a-z0-9-]{1,31}$", key))])
    error_message = "Tag keys must be lowercase kebab-case, e.g. cost-center."
  }
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

variable "address_space" {
  description = "VNet address space. Must be a /22 or larger; subnets are carved from the first block (see locals.tf)."
  type        = list(string)

  validation {
    condition = length(var.address_space) > 0 && alltrue([for cidr in var.address_space : can(cidrhost(cidr, 0))]) && (
      can(cidrhost(var.address_space[0], 0)) ? tonumber(split("/", var.address_space[0])[1]) <= 22 : false
    )
    error_message = "address_space must hold valid CIDR blocks and the first one must be /22 or larger."
  }
}

variable "nat_gateway_enabled" {
  description = "Send outbound traffic through a NAT gateway with a static IP. When off, subnets fall back to Azure's default outbound access."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Virtual machine
# ---------------------------------------------------------------------------

variable "vm" {
  description = "Settings for the workload VM."
  type = object({
    size           = optional(string, "Standard_B1s")
    zone           = optional(string)
    admin_username = optional(string, "azureuser")
    os_disk = optional(object({
      storage_account_type = optional(string, "Premium_LRS")
      size_gb              = optional(number, 64)
    }), {})
    auto_shutdown = optional(object({
      enabled  = optional(bool, true)
      time     = optional(string, "1900")
      timezone = optional(string, "UTC")
    }), {})
  })
  default = {}
}

variable "admin_ssh_public_key" {
  description = "SSH public key for the VM admin user. Pass it as TF_VAR_admin_ssh_public_key."
  type        = string
}

variable "vm_admin_principal_ids" {
  description = "Entra users or groups allowed to sign in to the VM as admin."
  type        = set(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------

variable "storage" {
  description = "Settings for the blob storage account."
  type = object({
    replication_type = optional(string, "LRS")
    containers       = optional(set(string), ["data"])
    soft_delete_days = optional(number, 7)
  })
  default = {}
}

# ---------------------------------------------------------------------------
# Optional web app (off by default)
# ---------------------------------------------------------------------------

variable "web_app" {
  description = "Optional private Linux App Service with VNet integration. Off by default."
  type = object({
    enabled                = optional(bool, false)
    sku_name               = optional(string, "B1")
    worker_count           = optional(number, 1)
    zone_balancing_enabled = optional(bool, false)
    health_check_path      = optional(string, "/healthz")
    app_settings           = optional(map(string), {})
    application_stack = optional(object({
      python_version      = optional(string)
      node_version        = optional(string)
      dotnet_version      = optional(string)
      docker_image_name   = optional(string)
      docker_registry_url = optional(string)
    }), { python_version = "3.12" })
  })
  default = {}

  validation {
    condition     = can(regex("^(B[1-3]|S[1-3]|P[0-3]v[23]|P[1-5]mv3|I[1-6]v2)$", var.web_app.sku_name))
    error_message = "web_app.sku_name must be Basic or higher; Free and Shared tiers can't use VNet integration."
  }
}

# ---------------------------------------------------------------------------
# Operations
# ---------------------------------------------------------------------------

variable "log_retention_days" {
  description = "Retention for the Log Analytics workspace."
  type        = number
  default     = 30

  validation {
    condition     = var.log_retention_days >= 30 && var.log_retention_days <= 730
    error_message = "log_retention_days must be between 30 and 730."
  }
}

variable "enable_delete_lock" {
  description = "CanNotDelete lock on the resource group. Use it in prod; it blocks terraform destroy until removed."
  type        = bool
  default     = false
}
