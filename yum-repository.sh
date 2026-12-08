#!/bin/bash

set -ex

# Variables
USB_DEVICE="/dev/sr0"
MOUNT_POINT="/data/mountpoint"
REPO_PATH="/data/rockplace/01_Instance_Setting/local-repo"

# Create directories
mkdir -p "$MOUNT_POINT"
mkdir -p "$REPO_PATH"

# Mount RHEL installation media
mount -o ro "$USB_DEVICE" "$MOUNT_POINT"

# Display mounted files
ls -al "$MOUNT_POINT"

# Check BaseOS and AppStream
if [ ! -d "$MOUNT_POINT/BaseOS" ] || [ ! -d "$MOUNT_POINT/AppStream" ]; then
    echo "ERROR: BaseOS or AppStream directory not found."
    umount "$MOUNT_POINT"
    exit 1
fi

# Copy repository files
echo "[INFO] Copying BaseOS and AppStream..."
cp -au "$MOUNT_POINT/BaseOS" "$MOUNT_POINT/AppStream" "$REPO_PATH/"
echo "[OK] Repository files copied."

# Unmount installation media
echo "[INFO] Unmounting installation media..."
umount "$MOUNT_POINT"
echo "[OK] Unmount completed."

# Configure local repository
cat > /etc/yum.repos.d/rockplace-poc.repo <<EOF
[BaseOS]
name=BaseOS-rhel9.8
baseurl=file://$REPO_PATH/BaseOS
enabled=1
gpgcheck=0

[AppStream]
name=AppStream-rhel9.8
baseurl=file://$REPO_PATH/AppStream
enabled=1
gpgcheck=0
EOF

# Clean cache and check repository
dnf clean all
dnf --disablerepo='*' --enablerepo=BaseOS,AppStream makecache
dnf --disablerepo='*' --enablerepo=BaseOS,AppStream repolist

# Install Ansible and required packages
dnf --disablerepo='*' --enablerepo=BaseOS,AppStream install -y \
    ansible-core \
    vim-enhanced \
    bind \
    bind-utils \
    haproxy \
    nmstate \
    nfs-utils \
    unzip

# Display results
du -sh "$REPO_PATH/BaseOS" "$REPO_PATH/AppStream"

ansible --version

echo "===== Bastion bootstrap completed ====="