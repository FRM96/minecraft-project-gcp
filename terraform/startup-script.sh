#!/bin/bash
set -euo pipefail

# Variables required for the Minecraft server and Mods Poller
# Allow these to be injected (from Terraform) and only set sensible defaults
# if they are not already defined.
minecraft_download_url="${minecraft_download_url}"
forge_download_url="${forge_download_url}"
# Default BUCKET points to the /mods prefix so gsutil rsync won't create nested mods/mods
mods_bucket_uri="${mods_bucket_uri}"
rcon_port="${rcon_port}"
rcon_password="${rcon_password}"

# Ensure gsutil and gcloud use the VM's service account
# No additional configuration is required here.

# Check and format the persistent disk if needed
blkid /dev/disk/by-id/google-minecraft-disk || mkfs.ext4 -F /dev/disk/by-id/google-minecraft-disk

# Create the mount point if it does not exist
mkdir -p /mnt/minecraft-server

# Mount the disk
mount /dev/disk/by-id/google-minecraft-disk /mnt/minecraft-server

# Ensure the disk is mounted automatically on reboot
grep -q "/mnt/minecraft-server" /etc/fstab || echo "/dev/disk/by-id/google-minecraft-disk /mnt/minecraft-server ext4 defaults 0 2" >> /etc/fstab

# Update and install dependencies
apt update
apt install -y openjdk-17-jre-headless build-essential git

# Create minecraft user and directories
useradd -m -r -d /srv/minecraft minecraft || true
mkdir -p /mnt/minecraft-server
chown -R minecraft:minecraft /mnt/minecraft-server

# Ensure correct permissions for the 'minecraft' user on the persistent disk
chown -R minecraft:minecraft /mnt/minecraft-server
chmod -R u+rw /mnt/minecraft-server

# Create the server directory directly on the persistent disk
mkdir -p /mnt/minecraft-server

# Download and install Minecraft server directly to the persistent disk
wget -O /mnt/minecraft-server/server.jar "${minecraft_download_url}"

# Download and install Forge directly to the persistent disk
wget -O /mnt/minecraft-server/forge-installer.jar "${forge_download_url}"
java -jar /mnt/minecraft-server/forge-installer.jar --installServer /mnt/minecraft-server

# Check if the mcrcon directory already exists
if [ -d "/mnt/minecraft-server/mcrcon" ]; then
  rm -rf /mnt/minecraft-server/mcrcon
fi

# Download and install mcrcon on the persistent disk
git clone https://github.com/Tiiffi/mcrcon.git /mnt/minecraft-server/mcrcon
cd /mnt/minecraft-server/mcrcon
make
make install

# JVM arguments
cat <<EOL > /mnt/minecraft-server/user_jvm_args.txt
-Xms4G
-Xmx12G
-XX:+UseG1GC
-XX:+UnlockExperimentalVMOptions
-XX:G1NewSizePercent=20
-XX:G1ReservePercent=20
-XX:MaxGCPauseMillis=50
-XX:G1HeapRegionSize=32M
-XX:+ParallelRefProcEnabled
-XX:+AlwaysPreTouch
-XX:+UseLargePages
EOL

# Create the systemd service for the Minecraft server
cat <<EOL | tee /etc/systemd/system/minecraft.service
[Unit]
Description=Minecraft Server
After=network.target

[Service]
User=minecraft
WorkingDirectory=/mnt/minecraft-server
Nice=5
KillMode=control-group
Restart=on-failure
RestartSec=5
ExecStart=/usr/bin/bash /mnt/minecraft-server/run.sh --nogui

[Install]
WantedBy=multi-user.target
EOL

# Automatically accept the EULA
cat <<EOL > /mnt/minecraft-server/eula.txt
eula=true
EOL

# Enable the service to start automatically
systemctl enable minecraft.service

# Start the service to generate server.properties
systemctl start minecraft.service

# Wait until server.properties is created
while [ ! -f "/mnt/minecraft-server/server.properties" ]; do
  sleep 2
  echo "Waiting for server.properties to be generated..."
done

# Stop the service before modifying server.properties
systemctl stop minecraft.service

# Modify or add RCON settings in server.properties
sed -i '/^enable-rcon=/c\enable-rcon=true' /mnt/minecraft-server/server.properties
sed -i '/^rcon.password=/c\rcon.password=Lotar123' /mnt/minecraft-server/server.properties
sed -i '/^rcon.port=/c\rcon.port=25575' /mnt/minecraft-server/server.properties
sed -i '/^rcon.port=/c\allow-flight=true' /mnt/minecraft-server/server.properties
sed -i '/^motd=/c\motd=ABUELOS SERVER' /mnt/minecraft-server/server.properties

# Enable and start the service
systemctl start minecraft.service

# Mods Poller configuration
MINE_USER=minecraft
MODS_DIR=/mnt/minecraft-server/mods
BUCKET_URI=${mods_bucket_uri}
INTERVAL=30
LOG=/mnt/minecraft-server/logs/minecraft-poller.log
RCON_HOST="127.0.0.1"
RCON_PORT=${rcon_port}
RCON_PASSWORD=${rcon_password}

# Create directories and the log file
sudo -u "$MINE_USER" mkdir -p "$MODS_DIR"
mkdir -p "$(dirname "$LOG")"
sudo -u "$MINE_USER" touch "$LOG"
sudo chmod 644 "$LOG"
sudo chown "$MINE_USER:$MINE_USER" "$LOG"

# Allow the 'minecraft' user to restart the minecraft.service without a password
# This prevents sudo from prompting for a password when the poller attempts to restart the server.
cat > /etc/sudoers.d/minecraft-systemctl <<'SUDO_EOF'
minecraft ALL=(root) NOPASSWD: /bin/systemctl restart minecraft.service
SUDO_EOF
chmod 0440 /etc/sudoers.d/minecraft-systemctl

# Mods Poller script
cat <<'EOL' > /mnt/minecraft-server/mods-poller.sh
#!/bin/bash
set -euo pipefail

log() {
  echo "[$(date -Iseconds)] $*" >> "$LOG"
}

sync_mods() {
  # Normalize BUCKET_URI to ensure it points to the mods prefix and has no double-slashes.
  GS_SRC="${BUCKET_URI%/}/"
  log "Synchronizing mods from $GS_SRC (deleting local files not present in bucket)"
  # Use -d to delete files in destination that are not present in source.
  gsutil -m rsync -r -d "$GS_SRC" "$MODS_DIR/" >> "$LOG" 2>&1 || log "Error syncing mods"
}

lists_differ() {
  # Compare normalized, sorted filenames between remote prefix and local mods dir.
  GS_SRC="${BUCKET_URI%/}/"

  if ! gsutil ls "$GS_SRC" > /dev/null 2>&1; then
    log "Bucket or /mods prefix does not exist. No changes will be detected."
    return 1
  fi

  # Remote: list objects under prefix, strip path and ignore folder markers
  remote_list=$(gsutil ls "$GS_SRC" 2>/dev/null | sed 's:.*/::' | grep -v '^$' | grep -v '/$' | sort || true)
  # Local: list filenames in mods dir
  local_list=$(ls -1 "$MODS_DIR" 2>/dev/null | sort || true)

  if [ -z "$remote_list" ] && [ -z "$local_list" ]; then
    return 1
  fi

  if [ "$remote_list" != "$local_list" ]; then
    return 0
  else
    return 1
  fi
}

restart_minecraft_if_needed() {
  if lists_differ; then
    log "Changes detected in mods. Restarting minecraft.service"
    i=30
    while [ "$i" -ge 1 ]; do
      mcrcon -H "$RCON_HOST" -P "$RCON_PORT" -p "$RCON_PASSWORD" "say [INFO] SERVER RESTART IN $i SECONDS..."
      sleep 1
      i=$((i - 1))
    done
    sudo /bin/systemctl restart minecraft.service >> "$LOG" 2>&1 || log "Error restarting minecraft.service"
  fi
}

restart_minecraft_now() {
  log "Restarting minecraft.service"
  i=30
  while [ "$i" -ge 1 ]; do
    mcrcon -H "$RCON_HOST" -P "$RCON_PORT" -p "$RCON_PASSWORD" "say [INFO] SERVER RESTART IN $i SECONDS..."
    sleep 1
    i=$((i - 1))
  done
  sudo /bin/systemctl restart minecraft.service >> "$LOG" 2>&1 || log "Error restarting minecraft.service"
}

log "Starting mods poller"
while true; do
  # Check for differences before syncing so we can detect changes that
  # will be applied by sync and then restart the server.
  if lists_differ; then
    log "Changes detected in mods. Synchronizing and restarting..."
    sync_mods
    restart_minecraft_now
  fi
  sleep "$INTERVAL"
done
EOL

sudo chmod +x /mnt/minecraft-server/mods-poller.sh


# Create the systemd service for the Mods Poller
cat <<EOL | tee /etc/systemd/system/mods-poller.service
[Unit]
Description=Minecraft Mods Poller
After=minecraft.service
Requires=minecraft.service

[Service]
Type=simple
User=minecraft
Environment="MINE_USER=minecraft"
Environment="MODS_DIR=/mnt/minecraft-server/mods"
Environment="BUCKET_URI=$mods_bucket_uri"
Environment="INTERVAL=30"
Environment="LOG=/mnt/minecraft-server/logs/minecraft-poller.log"
Environment="RCON_HOST=127.0.0.1"
Environment="RCON_PORT=$rcon_port"
Environment="RCON_PASSWORD=$rcon_password"
ExecStart=/bin/bash /mnt/minecraft-server/mods-poller.sh
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOL

systemctl daemon-reload
systemctl enable mods-poller.service
systemctl start mods-poller.service