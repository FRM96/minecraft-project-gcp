resource "google_storage_bucket" "minecraft_bucket" {
  name     = var.name
  location = var.location

  uniform_bucket_level_access = true
  # Allow Terraform to destroy the bucket even if it contains objects. This
  # is useful for tear-down in test/dev environments. WARNING: this will
  # permanently delete all objects in the bucket when the bucket resource is
  # destroyed.
  force_destroy = true
}

# Create a zero-length object with the name "mods/" so the bucket contains
# a folder-like prefix for Terraform/gsutil operations and for the mods-poller.
resource "google_storage_bucket_object" "mods_prefix" {
  name   = "mods/"
  # Reference the bucket resource directly so Terraform creates the bucket
  # before attempting to upload the object. Using var.name provides no
  # implicit dependency and can lead to a race where the object is created
  # before the bucket exists.
  bucket = google_storage_bucket.minecraft_bucket.name
  # Upload an empty local file so the provider creates the "mods/" prefix.
  source = "${path.module}/mods_placeholder"
}