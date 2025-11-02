variable "name" {
  description = "Name of the firewall rule"
  type        = string
}

variable "network" {
  description = "Network for the firewall rule"
  type        = string
}

variable "ports" {
  description = "Ports to allow in the firewall rule"
  type        = list(string)
}

variable "target_tags" {
  description = "Target network tags for the firewall rule"
  type        = list(string)
}