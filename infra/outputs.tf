output "urls" {
  description = "Public URL of each environment"
  value       = { for env, app in azurerm_container_app.app : env => "https://${app.ingress[0].fqdn}" }
}
