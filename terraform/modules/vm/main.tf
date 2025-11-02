resource "google_compute_instance" "minecraft_server" {
  name         = var.name
  machine_type = var.machine_type
  zone         = var.zone

  boot_disk {
    initialize_params {
      image = var.image
      size  = var.boot_disk_size
      type  = var.boot_disk_type
    }
  }

  attached_disk {
    source      = var.disk_name
    device_name = var.disk_device_name
  }

  network_interface {
    network = var.network

    access_config {
      nat_ip = var.nat_ip
    }
  }

  metadata_startup_script = var.startup_script

  tags = var.network_tags

  service_account {
    email  = var.service_account_email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }
}