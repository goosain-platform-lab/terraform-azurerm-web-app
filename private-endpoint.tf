# A private backend. With api_private_endpoint the API has public network
# access off, and this endpoint is the only way in: for its callers, and for
# deployments, because the "sites" endpoint serves the SCM (Kudu) host too.
# GitHub's shared runners can't reach it, so only the private deployment
# runners in the VNet can deploy. The DNS zone group registers both host names
# in the privatelink.azurewebsites.net zone.
resource "azurerm_private_endpoint" "api" {
  count = var.api_private_endpoint == null ? 0 : 1

  name                = local.names.api_endpoint
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.api_private_endpoint.subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = local.names.api_endpoint
    private_connection_resource_id = azurerm_linux_web_app.api.id
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.api_private_endpoint.private_dns_zone_id]
  }
}
