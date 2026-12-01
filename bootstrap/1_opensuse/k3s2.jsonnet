// Agama unattended-install profile for one k3s node (openSUSE Leap 16).
// Jsonnet is JSON plus comments. Boot the installer with inst.auto=<URL of this file>.
// k3s1/k3s2/k3s3 differ only in hostname and IP address.
{
  "product": {
    "id": "openSUSE_Leap"
  },

  "hostname": {
    "static": "node2.k3s"
  },

  // Placeholder password, replaced after install. SSH login uses the key.
  "root": {
    "hashedPassword": false,
    "password": "changeit",
    "sshPublicKey": "ssh-rsa AAAAB3NzaC1yc2EAAAABJQAAAQEAsCaKUzXes0z4WMqY8tQ9PsTEFmYVIyj7nYd4F9iZXSHZfDv6AbyCudGVXHdrdAe4VnMmoWVg6j8k546KQzFZ3bQl5UJdWrqulwCvFrH8yEyouqmA6OeSSAz7ALG85FBYiVWVKWrlzLqAIT/Gn+Ud57Pu3d4OowH00EXqksKdeux/eT+nyGuC7Je2ecvXLqETOhOJDhAicZf8SEcu5Rsbz7dEqZPnXC+4zfibqDuldzKDEkYL4Pyc4mcG+F15yxmW0OyjMLUI93kcgtmwXVKRPV2k0ceuqa7a3zlhbwae/ofgC7AwsUBZYdxxSfxmkGIXZYfoaN1PxiXj+aiMFdis5w=="
  },

  "localization": {
    "language": "en_US.UTF-8",
    "keyboard": "us",
    "timezone": "Europe/Budapest"
  },

  // Only what k3s and the bootstrap need. k3s bundles its own containerd, runc,
  // CNI plugins and iptables, so none of those come from the OS.
  // onlyRequired skips recommended packages; hard dependencies still get installed.
  "software": {
    "patterns": [
      "minimal_base",
      "selinux"
    ],
    "onlyRequired": true,
    "packages": [
      // Boot and storage tools for the layout below
      "grub2",
      "dosfstools",           // EFI system partition
      "lvm2",
      "xfsprogs",

      // Base services
      "NetworkManager",       // applies the static connection below
      "openssh",              // root login with the key above
      "chrony",               // etcd needs synced clocks

      // SELinux
      "container-selinux",    // base for the k3s-selinux policy the k3s installer adds
      "selinux-autorelabel",  // relabels the filesystem on first boot
      "audit",                // logs SELinux denials to /var/log/audit (ausearch)

      // Storage
      "open-iscsi",           // kubelet logs in to the ZFS zvols on the host (iSCSI PersistentVolumes)

      // Bootstrap
      "curl",                 // runs the k3s install script
      "helm",                 // one-time Cilium install

      // Operator tools, not needed by k3s
      "mc",
      "vim",
      "htop"
    ]
  },

  "network": {
    "connections": [
      // NIC1, LAN (br-ext). Bound by the MAC set when the VM is created. The kernel names it
      // ens3, which the L2 announcement policy (infrastructure/networking/cilium/) matches.
      {
        "id": "lan",
        "macAddress": "52:54:00:1e:1d:d1",
        "method4": "manual",
        "method6": "disabled",
        "addresses": ["192.168.69.21/24"],
        "gateway4": "192.168.69.254",
        "nameservers": ["192.168.69.254"],
        "autoconnect": true
      },
      // NIC2, storage (br-strg): iSCSI to the ZFS host at 10.15.15.1 only.
      // Bound by MAC, which is set when the VM is created (its kernel name depends on the PCI slot).
      // No gateway and no DNS, so the default route and the node's cluster IP stay on the LAN.
      {
        "id": "storage",
        "macAddress": "52:54:00:15:15:21",
        "method4": "manual",
        "method6": "disabled",
        "addresses": ["10.15.15.21/24"],
        "autoconnect": true
      }
    ]
  },

  // SELinux as the security module; IPv6 off (the cluster is IPv4-only).
  "bootloader": {
    "timeout": 5,
    "stopOnBootMenu": false,
    "extraKernelParams": "security=selinux selinux=1 ipv6.disable=1"
  },

  // Wipes /dev/vda. boot.configure lets Agama add the EFI or BIOS-boot partition.
  "storage": {
    "drives": [
      {
        "search": "/dev/vda",
        "ptableType": "gpt",
        "partitions": [
          {
            "search": "*",
            "delete": true
          },

          {
            "size": "1 GiB",
            "filesystem": {
              "path": "/boot",
              "type": "xfs"
            }
          },
          {
            "alias": "pv-system",
            "id": "lvm",
            "size": { "min": "1 GiB" }
          }
        ]
      }
    ],
    "volumeGroups": [
      {
        "name": "system",
        "physicalVolumes": ["pv-system"],
        "logicalVolumes": [
          {
            "name": "root",
            "size": "5 GiB",
            "filesystem": {
              "path": "/",
              "type": "xfs"
            }
          },
          // Hardening: /home, /tmp, /usr and /var/tmp are separate, with restrictive mount options.
          {
            "name": "home",
            "size": "2 GiB",
            "filesystem": {
              "path": "/home",
              "type": "xfs",
              "mountOptions": ["nodev", "nosuid", "noexec", "noatime"]
            }
          },
          {
            "name": "tmp",
            "size": "2 GiB",
            "filesystem": {
              "path": "/tmp",
              "type": "xfs",
              "mountOptions": ["nodev", "nosuid", "noexec", "noatime"]
            }
          },
          {
            "name": "usr",
            "size": "4 GiB",
            "filesystem": {
              "path": "/usr",
              "type": "xfs",
              "mountOptions": ["nodev", "noatime"]
            }
          },
          // Holds the kubelet's data (/var/lib/kubelet, including emptyDir volumes) and pod logs
          // (/var/log/pods). If it fills up, the kubelet evicts pods.
          {
            "name": "var",
            "size": "8 GiB",
            "filesystem": {
              "path": "/var",
              "type": "xfs",
              "mountOptions": ["nodev", "nosuid"]
            }
          },
          {
            "name": "vartmp",
            "size": "2 GiB",
            "filesystem": {
              "path": "/var/tmp",
              "type": "xfs",
              "mountOptions": ["nodev", "nosuid", "noexec"]
            }
          },
          // k3s data (container images, etcd) takes the rest of the disk.
          {
            "name": "k3s",
            "size": { "min": "30 GiB" },
            "filesystem": {
              "path": "/var/lib/rancher",
              "type": "xfs",
              "mountOptions": ["nodev"]
            }
          }
        ]
      }
    ],
    "boot": {
      "configure": true
    }
  },

  "scripts": {
    // pre scripts run before Agama scans the disks. Wiping here makes a reinstall
    // start from a blank disk, like a fresh VM. (Agama's in-place teardown of the
    // old LVM hung once on a reinstall.)
    "pre": [
      {
        "name": "wipe-disk.sh",
        "content": |||
          #!/bin/bash
          # Release old LVM volumes, then erase each partition's signatures and the partition table.
          vgchange -an
          for part in /dev/vda?*; do
            [ -b "$part" ] && wipefs -a "$part"
          done
          wipefs -a /dev/vda
          udevadm settle
        |||
      }
    ],

    // init scripts run once, on the first boot of the installed system.
    "init": [
      {
        "name": "setup-services.sh",
        "content": |||
          #!/bin/bash
          systemctl enable --now chronyd auditd iscsid
        |||
      },
      {
        "name": "setup-issue.sh",
        "content": |||
          #!/bin/bash
          cat > /etc/issue << 'EOF'
          *********************************************
          *  Authorized access only!                  *
          *  Unauthorized use is prohibited and will  *
          *  be prosecuted!                           *
          *********************************************
          EOF
        |||
      }
    ]
  },

  // Hungarian NTP pool for chrony.
  "files": [
    {
      "destination": "/etc/chrony.d/ntp-hu.conf",
      "content": |||
        server 0.hu.pool.ntp.org iburst
        server 1.hu.pool.ntp.org iburst
        server 2.hu.pool.ntp.org iburst
        server 3.hu.pool.ntp.org iburst
      |||
    }
  ]
}
