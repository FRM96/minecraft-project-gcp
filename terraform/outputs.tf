output "minecraft_server_ip" {
  description = "The external IP address of the Minecraft server"
  value       = google_compute_address.minecraft_ip.address
}

output "minecraft_disk_name" {
  description = "The name of the persistent disk for the Minecraft server"
  value       = google_compute_disk.minecraft_disk.name
}
