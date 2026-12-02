# Tag enforcement, in three layers:
#   1. variables.tf - plan fails if owner or cost-center is missing.
#   2. locals.tf    - every resource gets the same merged tag map.
#   3. here         - Azure Policy copies the resource group's tags onto any
#                     resource that arrives without them (implicitly created NICs
#                     and disks, or anything made by hand in the portal).
#
# At org level you would also assign "Require a tag on resource groups" (deny) on
# the subscription or management group. That is left out here because it would
# affect every other resource group in the subscription.

locals {
  # Built-in policy: "Inherit a tag from the resource group if missing" (modify).
  inherit_tag_policy_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
}

resource "azurerm_resource_group_policy_assignment" "inherit_tag" {
  for_each = local.inherited_tags

  name                 = "inherit-tag-${each.key}"
  display_name         = "Inherit the '${each.key}' tag from the resource group"
  resource_group_id    = azurerm_resource_group.this.id
  policy_definition_id = local.inherit_tag_policy_id
  location             = azurerm_resource_group.this.location

  parameters = jsonencode({
    tagName = { value = each.key }
  })

  identity {
    type = "SystemAssigned"
  }
}

# Modify policies need an identity that can write tags. Tag Contributor is the
# least privilege that works (the definition suggests Contributor).
resource "azurerm_role_assignment" "policy_tag_contributor" {
  for_each = local.inherited_tags

  scope                = azurerm_resource_group.this.id
  role_definition_name = "Tag Contributor"
  principal_id         = azurerm_resource_group_policy_assignment.inherit_tag[each.key].identity[0].principal_id
  principal_type       = "ServicePrincipal"
}
