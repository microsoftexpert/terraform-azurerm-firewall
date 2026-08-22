# SCOPE — terraform-azurerm-firewall

## Design intent
Manages an Azure Firewall as a single owned unit together with the rule-management
records that share its lifecycle. The keystone `azurerm_firewall` is named `this`;
owned children are rendered with `for_each` over keyed maps so adding or removing one
child never re-indexes the rest. The module supports both rule-management models the
platform offers — classic rule collections attached directly to the firewall, and the
newer firewall-policy model with rule collection groups — and leaves cross-cutting
concerns (diagnostics, private connectivity, RBAC) to sibling modules. Secure by
default: the empty call yields a hardened firewall (threat intelligence set to `Deny`),
and every relaxation is an explicit caller opt-in.

## In scope
- `azurerm_firewall.this` — keystone (single).
- `azurerm_firewall_network_rule_collection.this` — `for_each` over a keyed map.
- `azurerm_firewall_application_rule_collection.this` — `for_each` over a keyed map.
- `azurerm_firewall_nat_rule_collection.this` — `for_each` over a keyed map.
- `azurerm_firewall_policy.this` — `for_each` over a keyed map.
- `azurerm_firewall_policy_rule_collection_group.this` — `for_each` over a keyed map.

## Out of scope / consumed by id
- The resource group (consumed via `resource_group_name`; this module does not create it).
- The VNet and its `AzureFirewallSubnet` / `AzureFirewallManagementSubnet` — owned by
  `terraform-azurerm-virtual-network`; consumed here by subnet `id`.
- Public IP addresses — owned by `terraform-azurerm-public-ip`; consumed by `id`.
- Route tables that force egress through the firewall — owned by
  `terraform-azurerm-route-table`; they consume this firewall's `private_ip_address`.
- Diagnostic settings — compose `terraform-azurerm-monitor-diagnostic-setting` against
  this resource's `id` and a Log Analytics workspace `id`.
- RBAC role assignments — compose `terraform-azurerm-role-assignments` at this
  resource's scope.

## Consumes
| Input | Type | From |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` output `name` |
| `location` | `string` | caller / resource group `location` |
| `ip_configuration[*].subnet_id` | `string` | `terraform-azurerm-virtual-network` (`AzureFirewallSubnet` id) |
| `ip_configuration[*].public_ip_address_id` | `string` | `terraform-azurerm-public-ip` output `id` |
| `management_ip_configuration.subnet_id` | `string` | `terraform-azurerm-virtual-network` (`AzureFirewallManagementSubnet` id) |
| `firewall_policy_id` | `string` | external policy `id`, or an owned `azurerm_firewall_policy` |

## 🔑 Required Azure RBAC Roles / Permissions
- `Network Contributor` on the target resource group (create/update the firewall,
  policies, and rule records), **or** a custom role with
  `Microsoft.Network/azureFirewalls/*`, `Microsoft.Network/firewallPolicies/*`, and
  `Microsoft.Network/firewallPolicies/ruleCollectionGroups/*`, scoped to the resource
  group.
- When a firewall policy attaches a user-assigned identity or a Key Vault TLS
  certificate, the caller additionally needs the ability to reference those resources
  (for example `Managed Identity Operator` on the identity and a Key Vault access grant
  on the certificate secret).

## Azure Prerequisites
- An existing resource group in a supported US Azure region.
- The `Microsoft.Network` resource provider registered on the target subscription.
- For the `AZFW_VNet` SKU: a virtual network containing a subnet named exactly
  `AzureFirewallSubnet` (and, for forced tunneling, a subnet named exactly
  `AzureFirewallManagementSubnet`), plus one or more Standard SKU public IP addresses.
- For the `AZFW_Hub` SKU: an existing Virtual WAN secured hub and a firewall policy to
  attach.
- The caller configures the `provider "azurerm" { features {} }` block, auth, and
  subscription; the module declares none of these.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| `id` | Firewall Resource ID (first) | diagnostic settings and role assignments at this scope |
| `name` | Firewall name | diagnostics / tagging conventions |
| `location` | Azure region, in the canonical form Azure uses. | compositions placing dependent resources |
| `private_ip_address` | Private IP of the first VNet IP configuration | route tables (UDR next hop) |
| `ip_configuration_private_ip_addresses` | List of private IPs across all VNet IP configurations | routing / documentation |
| `virtual_hub_private_ip_address` | Private IP for an `AZFW_Hub` firewall | Virtual WAN routing |
| `virtual_hub_public_ip_addresses` | Public IPs for an `AZFW_Hub` firewall | egress documentation |
| `network_rule_collection_ids` | map: key → network rule collection ID | downstream |
| `application_rule_collection_ids` | map: key → application rule collection ID | downstream |
| `nat_rule_collection_ids` | map: key → NAT rule collection ID | downstream |
| `firewall_policy_ids` | map: key → firewall policy ID | policy attachment, RBAC |
| `firewall_policy_rule_collection_group_ids` | map: key → rule collection group ID | downstream |

> No plaintext secret is emitted; any unavoidable secret output is marked `sensitive = true`.

## Provider gotchas
- `name`, `resource_group_name`, `location`, and `sku_name` (`AZFW_VNet` / `AZFW_Hub`)
  are immutable — changing any forces replacement.
- `zones` is immutable — changing the availability-zone set forces a new firewall, and
  zones are only supported in AZ-enabled regions.
- Adding, removing, or changing the `subnet_id` of `management_ip_configuration` forces
  replacement, because it toggles forced-tunneling mode.
- `sku_tier` (`Standard` / `Premium` / `Basic`) is updatable in place; it does not force
  replacement, but only `Premium` supports IDPS and TLS inspection via an attached
  policy.
- On `azurerm_firewall_policy`, `name`, `resource_group_name`, `location`, and `sku`
  (`Standard` / `Premium` / `Basic`) are immutable; a policy's `sku` must match the
  firewall's `sku_tier` capabilities for features such as IDPS.
- A firewall uses **either** a `firewall_policy_id` **or** classic rule collections,
  never both at once; mixing them produces conflicting configuration.
- Classic rule collections key off the firewall `name` (`azure_firewall_name`), so their
  own `name`, `azure_firewall_name`, and `resource_group_name` are immutable.
- `azurerm_firewall_policy_rule_collection_group` `name` and `firewall_policy_id` are
  immutable; changing the target policy forces replacement.
- The provider will not initialize without a caller-side `features {}` block; that is
  expected and belongs to the root module, not here.

## Design decisions
- Per this module suite's composite-module convention, the keystone is named `this` and
  children use `for_each` over keyed maps so a key rename never re-creates an unrelated
  child.
- Per this suite's secure-by-default convention, `threat_intel_mode` defaults to `Deny`
  (block, not merely alert) and owned firewall policies default their
  `threat_intelligence_mode` to `Deny`; each relaxation (`Alert`, `Off`, public exposure)
  is an explicit caller opt-out.
- Rule collection groups may target an owned policy through a `policy_key` (resolved to
  the owned policy's `id`) or an external policy through `firewall_policy_id`, keeping the
  composite self-contained while remaining composable.
- Cross-cutting concerns (diagnostics, private endpoints, RBAC) are deliberately left to
  sibling modules and consumed by `id`, keeping this module composable.
- These are this module suite's conventions; all argument facts are confirmed against the
  live provider schema.
