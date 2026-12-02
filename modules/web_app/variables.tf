variable "name" {
  description = "Name of the web app. Must be globally unique."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,58}[a-z0-9]$", var.name))
    error_message = "name must be 2-60 lowercase letters, digits or hyphens and must not start or end with a hyphen."
  }
}

variable "service_plan_name" {
  description = "Name of the App Service plan."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for every resource in this module."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "sku_name" {
  description = "App Service plan SKU."
  type        = string
}

variable "worker_count" {
  description = "Number of plan instances."
  type        = number
  default     = 1
}

variable "zone_balancing_enabled" {
  description = "Spread instances across availability zones."
  type        = bool
  default     = false
}

variable "application_stack" {
  description = "Runtime. Exactly one of python_version, node_version, dotnet_version or docker_image_name."
  type = object({
    python_version      = optional(string)
    node_version        = optional(string)
    dotnet_version      = optional(string)
    docker_image_name   = optional(string)
    docker_registry_url = optional(string)
  })
}

variable "app_settings" {
  description = "Application settings. Use Key Vault references for secrets."
  type        = map(string)
  default     = {}
}

variable "health_check_path" {
  description = "Health probe path."
  type        = string
  default     = "/healthz"
}

variable "minimum_tls_version" {
  description = "Lowest TLS version accepted by the app and its SCM site."
  type        = string
  default     = "1.2"
}

variable "public_network_access_enabled" {
  description = "Allow traffic from the internet."
  type        = bool
  default     = false
}

variable "integration_subnet_id" {
  description = "Subnet delegated to Microsoft.Web/serverFarms for outbound VNet integration."
  type        = string
}

variable "private_endpoint_subnet_id" {
  description = "Subnet that holds the private endpoint NIC."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Private DNS zone(s) for privatelink.azurewebsites.net."
  type        = list(string)
}

variable "application_insights_connection_string" {
  description = "Application Insights connection string."
  type        = string
  sensitive   = true
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives the diagnostic logs."
  type        = string
}

variable "diagnostic_log_categories" {
  description = "App Service log categories sent to Log Analytics."
  type        = list(string)
  default = [
    "AppServiceHTTPLogs",
    "AppServiceConsoleLogs",
    "AppServiceAppLogs",
    "AppServiceAuditLogs",
    "AppServiceIPSecAuditLogs",
    "AppServicePlatformLogs",
  ]
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
