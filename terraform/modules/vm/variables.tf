variable "name" {
  description = "Name of the VM"
  type        = string
}

variable "machine_type" {
  description = "Machine type for the VM"
  type        = string
}

variable "zone" {
  description = "Zone where the VM will be created"
  type        = string
}

variable "image" {
  description = "Image for the boot disk"
  type        = string
}

variable "boot_disk_size" {
  description = "Size of the boot disk"
  type        = number
}

variable "boot_disk_type" {
  description = "Type of the boot disk"
  type        = string
}

variable "disk_name" {
  description = "Name of the attached disk"
  type        = string
}

variable "disk_device_name" {
  description = "Device name for the attached disk"
  type        = string
}

variable "network" {
  description = "Network for the VM"
  type        = string
}

variable "nat_ip" {
  description = "NAT IP for the VM"
  type        = string
}

variable "startup_script" {
  description = "Startup script for the VM"
  type        = string
}

variable "network_tags" {
  description = "Network tags for the VM"
  type        = list(string)
  default     = []
}

variable "service_account_email" {
  description = "Email de la cuenta de servicio para la VM"
  type        = string
}