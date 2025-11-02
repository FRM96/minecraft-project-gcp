variable "project_id" {
  description = "The GCP project ID"
  type        = string
}

variable "region" {
  description = "The GCP region"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "The GCP zone"
  type        = string
  default     = "us-central1-a"
}

variable "minecraft_version" {
  description = "Minecraft Java version"
  type        = string
  default     = "1.20.1"
}

variable "forge_version" {
  description = "Forge version"
  type        = string
  default     = "47.4.0"
}

variable "minecraft_download_url" {
  description = "URL to download the Minecraft server jar"
  type        = string
  default     = "https://piston-data.mojang.com/v1/objects/84194a2f286ef7c14ed7ce0090dba59902951553/server.jar"
}

variable "forge_download_url" {
  description = "URL to download the Forge installer"
  type        = string
  default     = "https://maven.minecraftforge.net/net/minecraftforge/forge/1.20.1-47.4.0/forge-1.20.1-47.4.0-installer.jar"
}

variable "mcrcon_password" {
  description = "Password for mcrcon"
  type        = string
  default     = "my-password"
}

variable "bucket_name" {
  description = "Name of the GCS bucket for mods"
  type        = string
  default     = "minecraft-mods-bucket"
}

variable "machine_type" {
  description = "Machine type for the VM"
  type        = string
  default     = "e2-standard-4"
}