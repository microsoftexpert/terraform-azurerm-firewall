output "id" {
  description = "The Azure Resource ID of the firewall."
  value       = azurerm_firewall.this.id
}

output "name" {
  description = "The name of the firewall."
  value       = azurerm_firewall.this.name
}


output "location" {
  description = "Azure region the resource is deployed in, in the canonical form Azure uses. Read from the resource rather than echoed back from var.location: the provider normalises region names, so a caller writing East US and a caller writing eastus both get eastus here. Emitted so a composition can place dependent resources in the same region without re-deriving it."
  value       = azurerm_firewall.this.location
}
output "private_ip_address" {
  description = <<-EOT
    The private IP address of the firewall's first VNet IP configuration. Null
    for the AZFW_Hub SKU (see virtual_hub_private_ip_address instead).
  EOT
  value       = try(azurerm_firewall.this.ip_configuration[0].private_ip_address, null)
}

output "ip_configuration_private_ip_addresses" {
  description = "List of private IP addresses across all of the firewall's VNet IP configurations."
  value       = [for c in azurerm_firewall.this.ip_configuration : c.private_ip_address]
}

output "virtual_hub_private_ip_address" {
  description = "The private IP address associated with an AZFW_Hub firewall. Null for the AZFW_VNet SKU."
  value       = try(azurerm_firewall.this.virtual_hub[0].private_ip_address, null)
}

output "virtual_hub_public_ip_addresses" {
  description = "The list of public IP addresses associated with an AZFW_Hub firewall. Empty for the AZFW_VNet SKU."
  value       = try(azurerm_firewall.this.virtual_hub[0].public_ip_addresses, [])
}

output "network_rule_collection_ids" {
  description = "Map of network rule collection key => resource ID."
  value       = { for k, c in azurerm_firewall_network_rule_collection.this : k => c.id }
}

output "application_rule_collection_ids" {
  description = "Map of application rule collection key => resource ID."
  value       = { for k, c in azurerm_firewall_application_rule_collection.this : k => c.id }
}

output "nat_rule_collection_ids" {
  description = "Map of NAT rule collection key => resource ID."
  value       = { for k, c in azurerm_firewall_nat_rule_collection.this : k => c.id }
}

output "firewall_policy_ids" {
  description = "Map of firewall policy key => resource ID."
  value       = { for k, p in azurerm_firewall_policy.this : k => p.id }
}

output "firewall_policy_rule_collection_group_ids" {
  description = "Map of rule collection group key => resource ID."
  value       = { for k, g in azurerm_firewall_policy_rule_collection_group.this : k => g.id }
}
