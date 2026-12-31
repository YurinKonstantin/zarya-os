#!/usr/bin/env bash
#
# Runs as kickstart %post --nochroot in the live installer environment, after
# bootc has installed the new system and registered its UEFI boot entry.
#
# The firmware often keeps the USB installer or Windows Boot Manager ahead of
# the new "Fedora" entry, so the first reboot returns to the installer and a
# later boot goes straight to Windows.  Put the new entry first and set
# BootNext once; the installed GRUB menu (zarya-boot.cfg) can then chainload
# Windows and show the OS choice.
#
# The entry is identified by the PARTUUID of the target ESP, never by label
# alone, because the live USB may register an entry with the same label.

set -u

LOG=/tmp/zarya-uefi-boot-order.log
TARGET_LOG=""
for d in /var/mnt/sysroot /mnt/sysimage; do
    if [ -d "$d/var/log" ]; then
        TARGET_LOG="$d/var/log/zarya-uefi-boot-order.log"
    fi
done

log() {
    printf '%s\n' "$*" >>"$LOG" 2>/dev/null
    if [ -n "$TARGET_LOG" ]; then
        printf '%s\n' "$*" >>"$TARGET_LOG" 2>/dev/null
    fi
}

esp_mounted_by_us=0
cleanup_esp() {
    if [ "$esp_mounted_by_us" = 1 ] && [ -n "${esp:-}" ]; then
        umount "$esp" 2>/dev/null || true
    fi
}
trap cleanup_esp EXIT

: >"$LOG" 2>/dev/null || true
log "zarya-uefi-boot-order: start"

if ! command -v efibootmgr >/dev/null 2>&1; then
    log "efibootmgr is not available; boot order left unchanged"
    exit 0
fi
if [ ! -d /sys/firmware/efi ]; then
    log "system is not booted in UEFI mode; boot order left unchanged"
    exit 0
fi

esp=""
for d in /mnt/sysimage/boot/efi /var/mnt/sysimage/boot/efi \
         /mnt/sysroot/boot/efi /var/mnt/sysroot/boot/efi; do
    if [ -d "$d/EFI/fedora" ] || [ -f "$d/EFI/BOOT/BOOTX64.EFI" ]; then
        esp="$d"
        break
    fi
done
if [ -z "$esp" ]; then
    # Target filesystems may already be unmounted by the time %post --nochroot
    # runs.  Find the installed system's ESP by its EFI/fedora directory,
    # skipping the disk that hosts the live boot medium.
    live_src="$(findmnt -no SOURCE /run/initramfs/live 2>/dev/null | head -n 1)"
    live_disk=""
    if [ -n "$live_src" ]; then
        live_disk="$(lsblk -no PKNAME "$live_src" 2>/dev/null | head -n 1)"
    fi
    for dev in $(lsblk -nrpo NAME,TYPE 2>/dev/null | awk '$2 == "part" { print $1 }'); do
        fstype="$(blkid -o value -s TYPE "$dev" 2>/dev/null || true)"
        [ "$fstype" = "vfat" ] || continue
        disk="$(lsblk -no PKNAME "$dev" 2>/dev/null | head -n 1)"
        if [ -n "$live_disk" ] && [ "$disk" = "$live_disk" ]; then
            continue
        fi
        mkdir -p /run/zarya-uefi-esp
        if mount -o ro "$dev" /run/zarya-uefi-esp 2>/dev/null; then
            if [ -f /run/zarya-uefi-esp/EFI/fedora/shimx64.efi ] ||
               [ -f /run/zarya-uefi-esp/EFI/fedora/grubx64.efi ]; then
                esp=/run/zarya-uefi-esp
                esp_mounted_by_us=1
                log "target ESP was not mounted; found $dev with EFI/fedora"
                break
            fi
            umount /run/zarya-uefi-esp 2>/dev/null || true
        fi
    done
fi
if [ -z "$esp" ]; then
    log "target ESP not found; boot order left unchanged"
    exit 0
fi

esp_src="$(findmnt -no SOURCE "$esp" 2>/dev/null | head -n 1)"
if [ -z "$esp_src" ]; then
    log "cannot resolve the device of $esp; boot order left unchanged"
    exit 0
fi
partuuid="$(findmnt -no PARTUUID "$esp" 2>/dev/null | head -n 1)"
if [ -z "$partuuid" ]; then
    partuuid="$(lsblk -no PARTUUID "$esp_src" 2>/dev/null | head -n 1)"
fi
if [ -z "$partuuid" ]; then
    log "cannot determine PARTUUID of $esp_src; boot order left unchanged"
    exit 0
fi
disk="$(lsblk -no PKNAME "$esp_src" 2>/dev/null | head -n 1)"
esp_base="$(basename "$esp_src")"
partnum="$(cat "/sys/class/block/$esp_base/partition" 2>/dev/null || true)"
log "target ESP: $esp ($esp_src, PARTUUID $partuuid, disk $disk, partition $partnum)"

efi_out="$(efibootmgr -v 2>/dev/null)"
if [ -z "$efi_out" ]; then
    log "efibootmgr -v returned nothing; boot order left unchanged"
    exit 0
fi

# Find an existing entry that points at the target ESP.
find_entry() {
    local num="$1"
    if [ -n "$num" ]; then
        printf '%s\n' "$efi_out" | grep -E "^Boot$num" | head -n 1
        return 0
    fi
    local matches
    matches="$(printf '%s\n' "$efi_out" | grep -i -F "$partuuid" | grep -E '^Boot[0-9A-Fa-f]{4}')"
    local line
    # The ESP can be shared with other distributions (for example, an older
    # ubuntu entry on the same disk).  Match the loader directory installed by
    # bootc, not just any shim/grub on this ESP, otherwise the wrong OS could
    # be moved to the front.
    line="$(printf '%s\n' "$matches" | grep -i -E 'EFI.fedora.(shimx64|grubx64|grub)' | head -n 1)"
    if [ -z "$line" ]; then
        line="$(printf '%s\n' "$matches" | grep -i -E 'EFI.zarya.(shimx64|grubx64|grub)' | head -n 1)"
    fi
    printf '%s\n' "$line"
}

target_line="$(find_entry "")"
if [ -n "$target_line" ]; then
    target_num="${target_line:4:4}"
    log "found existing boot entry Boot$target_num for the target ESP"
else
    loader=""
    if [ -f "$esp/EFI/fedora/shimx64.efi" ]; then
        loader='\EFI\fedora\shimx64.efi'
    elif [ -f "$esp/EFI/fedora/grubx64.efi" ]; then
        loader='\EFI\fedora\grubx64.efi'
    elif [ -f "$esp/EFI/zarya/shimx64.efi" ]; then
        loader='\EFI\zarya\shimx64.efi'
    elif [ -f "$esp/EFI/zarya/grubx64.efi" ]; then
        loader='\EFI\zarya\grubx64.efi'
    fi
    if [ -z "$loader" ] || [ -z "$disk" ] || [ -z "$partnum" ]; then
        log "no matching entry and no loader/disk info; boot order left unchanged"
        exit 0
    fi
    log "creating UEFI entry for $loader on /dev/$disk partition $partnum"
    efibootmgr -c -d "/dev/$disk" -p "$partnum" -L "Zarya OS" -l "$loader" >>"$LOG" 2>&1
    efi_out="$(efibootmgr -v 2>/dev/null)"
    target_line="$(find_entry "")"
    target_num="${target_line:4:4}"
    if [ -z "$target_num" ]; then
        log "failed to create a boot entry; boot order left unchanged"
        exit 0
    fi
    log "created boot entry Boot$target_num"
fi

order="$(efibootmgr 2>/dev/null | sed -n 's/^BootOrder:[[:space:]]*//p' | head -n 1 | tr -d ' \r')"
rest=""
if [ -n "$order" ]; then
    rest="$(printf '%s' "$order" | tr ',' '\n' | grep -v -i -x "$target_num" | tr '\n' ',' | sed 's/,$//')"
fi
new_order="$target_num"
if [ -n "$rest" ]; then
    new_order="$target_num,$rest"
fi

if efibootmgr -o "$new_order" >>"$LOG" 2>&1; then
    log "BootOrder set to $new_order"
else
    log "failed to set BootOrder"
fi
if efibootmgr -n "$target_num" >>"$LOG" 2>&1; then
    log "BootNext set to $target_num"
else
    log "failed to set BootNext"
fi

{
    printf '%s\n' "=== efibootmgr -v after changes ==="
    efibootmgr -v 2>&1
} >>"$LOG" 2>/dev/null
if [ -n "$TARGET_LOG" ]; then
    {
        printf '%s\n' "=== efibootmgr -v after changes ==="
        efibootmgr -v 2>&1
    } >>"$TARGET_LOG" 2>/dev/null
fi

log "zarya-uefi-boot-order: done"
exit 0
