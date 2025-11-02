provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_compute_disk" "minecraft_disk" {
  name  = "minecraft-disk"
  type  = "pd-ssd"
  zone  = var.zone
  size  = 200
}

resource "google_compute_address" "minecraft_ip" {
  name = "minecraft-ip"
}

module "vm" {
  source            = "./modules/vm"
  name              = "minecraft-server"
  machine_type      = var.machine_type
  zone              = var.zone
  image             = "debian-cloud/debian-11"
  boot_disk_size    = 10
  boot_disk_type    = "pd-balanced"
  disk_name         = google_compute_disk.minecraft_disk.name
  disk_device_name  = "minecraft-disk"
  network           = "default"
  nat_ip            = google_compute_address.minecraft_ip.address
  startup_script    = <<EOT
        minecraft_download_url="${var.minecraft_download_url}"
        forge_download_url="${var.forge_download_url}"
  mods_bucket_uri="gs://${var.bucket_name}/mods"
        rcon_port="25575"
        rcon_password="${var.mcrcon_password}"
        ${file("startup-script.sh")}
        EOT
  network_tags      = ["minecraft-server"]
  service_account_email = google_service_account.minecraft_mods_poller.email
}

module "firewall" {
  source      = "./modules/firewall"
  name        = "minecraft-firewall"
  network     = "default"
  ports       = ["25565", "22"]
  target_tags = ["minecraft-server"]
}

module "bucket" {
  source   = "./modules/bucket"
  name     = var.bucket_name
  location = var.region
}

resource "google_service_account" "minecraft_mods_poller" {
  account_id   = "minecraft-mods-poller"
  display_name = "Minecraft Mods Poller Service Account"
}

resource "google_storage_bucket_iam_member" "mods_poller_access" {
  bucket = module.bucket.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.minecraft_mods_poller.email}"
}