# Hostname the apps connect to (TLS, port 10000)
output "redis_hostname" {
  value = azurerm_managed_redis.redis.hostname
}

output "redis_id" {
  value = azurerm_managed_redis.redis.id
}
