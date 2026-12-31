#!/usr/bin/env bash
#
# Zarya OS boot-menu integration for installations made alongside an existing
# operating system.
#
# The upstream bootc installer replaces the bootloader state but does not add
# entries for other operating systems.  This script runs as a kickstart %post
# script at the end of installation.  It looks for:
#   * BLS-based Linux installations (OSTree or a regular distribution) whose
#     /boot is a separate partition or a directory inside the root filesystem;
#     their kernel and initramfs are copied into the new /boot and ordinary
#     GRUB menuentries are written through /boot/grub2/custom.cfg;
#   * a Windows Boot Manager (EFI/Microsoft/Boot/bootmgfw.efi) on the shared
#     EFI System Partition or on another ESP; GRUB chainloads it.
#
# The new installation keeps its own BLS entry, so it stays the first/default
# menu item.  This is only a boot-menu bridge: it does not modify the other
# system's files and does not delete its partitions.
#
# Not covered: traditional Linux systems without BLS entries (for example
# Debian/Ubuntu GRUB configuration) and legacy BIOS installations of Windows.

set -uo pipefail

LOG=/var/log/zarya-boot-integrate.log
BOOT=/boot
ENTRIES_DIR="$BOOT/loader/entries"
GRUB_DIR="$BOOT/grub2"
CUSTOM_FILE="$GRUB_DIR/custom.cfg"
MANAGED_FILE="$GRUB_DIR/zarya-boot.cfg"
PREVIOUS_DIR="$BOOT/zarya-previous"
WORK=/run/zarya-boot-integrate

log() {
    printf 'zarya-boot-integrate: %s\n' "$*"
}

# Remove only our temporary file and empty directories.  Never remove a
# directory that may still be a mounted previous-system filesystem.
cleanup_work() {
    rm -f "$OUT_TMP" 2>/dev/null || true
    rmdir "$WORK"/* 2>/dev/null || true
    rmdir "$WORK" 2>/dev/null || true
}

mkdir -p "$(dirname "$LOG")" 2>/dev/null || true
exec >>"$LOG" 2>&1

log "start"

if [ ! -d "$ENTRIES_DIR" ]; then
    log "no BLS directory at $ENTRIES_DIR, nothing to do"
    exit 0
fi

# In an installed OSTree system /boot is normally mounted read-only.  During
# kickstart %post it is usually still writable; remount only when needed.
if ! touch "$BOOT/.zarya-write-test" 2>/dev/null; then
    boot_source=""
    if command -v findmnt >/dev/null 2>&1; then
        boot_source="$(findmnt -no SOURCE "$BOOT" 2>/dev/null | head -n 1)"
    fi
    remount_source="$boot_source"
    if [ -n "$remount_source" ] && [ ! -e "$remount_source" ] &&
       [ -e "/proc/1/root$remount_source" ]; then
        remount_source="/proc/1/root$remount_source"
    fi
    if [ -n "$remount_source" ] && mount -o remount,rw "$remount_source" "$BOOT"; then
        log "remounted $BOOT read-write via $remount_source"
    elif ! mount -o remount,rw "$BOOT"; then
        log "cannot make $BOOT writable, skipping"
        exit 0
    fi
    if ! touch "$BOOT/.zarya-write-test" 2>/dev/null; then
        log "still cannot write to $BOOT after remount, skipping"
        exit 0
    fi
    rm -f "$BOOT/.zarya-write-test"
else
    rm -f "$BOOT/.zarya-write-test"
fi

new_boot_uuid=""
current_root_uuids=" "

# Collect identity of the new installation from its own BLS entries.
for conf in "$ENTRIES_DIR"/*.conf; do
    [ -f "$conf" ] || continue
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            options\ *)
                for token in ${line#options }; do
                    case "$token" in
                        boot=UUID=*) new_boot_uuid="${token#boot=UUID=}" ;;
                        root=UUID=*) current_root_uuids+="${token#root=UUID=} " ;;
                    esac
                done
                ;;
        esac
    done <"$conf"
done

if command -v findmnt >/dev/null 2>&1; then
    boot_source="$(findmnt -no SOURCE "$BOOT" 2>/dev/null | head -n 1 || true)"
    boot_access="$boot_source"
    if [ -n "$boot_access" ] && [ ! -e "$boot_access" ] &&
       [ -e "/proc/1/root$boot_access" ]; then
        boot_access="/proc/1/root$boot_access"
    fi
    if [ -z "$new_boot_uuid" ] && [ -n "$boot_access" ] && command -v blkid >/dev/null 2>&1; then
        new_boot_uuid="$(blkid -s UUID -o value "$boot_access" 2>/dev/null || true)"
    fi
    boot_fs="$(findmnt -no FSTYPE "$BOOT" 2>/dev/null || true)"
else
    boot_fs=""
fi

case "$boot_fs" in
    btrfs) boot_module=btrfs ;;
    xfs) boot_module=xfs ;;
    *) boot_module=ext2 ;;
esac

if [ -z "$new_boot_uuid" ]; then
    log "cannot determine the new /boot filesystem UUID, skipping"
    exit 0
fi

# Wait for block-device enumeration, especially after partitioning in the
# installer.
command -v udevadm >/dev/null 2>&1 && udevadm settle 2>/dev/null || true

mkdir -p "$WORK"
OUT_TMP="$WORK/zarya-boot.cfg"
: >"$OUT_TMP"
found=0
windows_esp_uuids=" "

# Add a chainload entry for Windows Boot Manager found on an ESP.
add_windows_entry() {
    esp_dir="$1"
    esp_uuid="$2"
    esp_label="$3"
    [ -n "$esp_uuid" ] || return 1
    [ -f "$esp_dir/EFI/Microsoft/Boot/bootmgfw.efi" ] || return 1
    case "$windows_esp_uuids" in
        *" $esp_uuid "*) return 0 ;;
    esac
    windows_esp_uuids+="$esp_uuid "
    {
        printf "menuentry 'Windows Boot Manager (on %s)' --class windows --class os {\n" "$esp_label"
        printf '    insmod part_gpt\n'
        printf '    insmod fat\n'
        printf '    insmod search_fs_uuid\n'
        printf '    insmod chain\n'
        printf '    search --fs-uuid --set=root %s\n' "$esp_uuid"
        printf '    chainloader /EFI/Microsoft/Boot/bootmgfw.efi\n'
        printf '}\n\n'
    } >>"$OUT_TMP"
    found=$((found + 1))
    log "added Windows Boot Manager on $esp_label"
    return 0
}

# Windows may live on the same ESP that the new installation uses.  That ESP
# is mounted at /boot/efi and is skipped by the generic scan below, so check
# it explicitly.
if [ -d /boot/efi ] && [ -f /boot/efi/EFI/Microsoft/Boot/bootmgfw.efi ] &&
   command -v findmnt >/dev/null 2>&1; then
    esp_source="$(findmnt -no SOURCE /boot/efi 2>/dev/null | head -n 1 || true)"
    esp_access="$esp_source"
    if [ -n "$esp_access" ] && [ ! -e "$esp_access" ] &&
       [ -e "/proc/1/root$esp_access" ]; then
        esp_access="/proc/1/root$esp_access"
    fi
    esp_uuid=""
    if [ -n "$esp_access" ] && command -v blkid >/dev/null 2>&1; then
        esp_uuid="$(blkid -o value -s UUID "$esp_access" 2>/dev/null || true)"
    fi
    if [ -n "$esp_uuid" ]; then
        add_windows_entry /boot/efi "$esp_uuid" "$(basename "${esp_source:-esp}")" || true
    fi
fi

for dev in $(lsblk -nrpo NAME 2>/dev/null); do
    [ -n "$dev" ] || continue

    # The target chroot may have no /dev block nodes and no udev database.
    # Device nodes of the live installer are reachable through /proc/1/root,
    # which lets blkid and mount work without touching the target's /dev.
    access_dev="$dev"
    if [ ! -e "$access_dev" ] && [ -e "/proc/1/root$dev" ]; then
        access_dev="/proc/1/root$dev"
    fi
    if [ ! -e "$access_dev" ]; then
        log "skip $dev: device node unavailable"
        continue
    fi

    # Skip filesystems that are already mounted elsewhere.
    if [ -n "$(findmnt -n -o TARGET -S "$dev" 2>/dev/null || true)" ]; then
        continue
    fi

    fstype="$(blkid -o value -s TYPE "$access_dev" 2>/dev/null || true)"
    uuid="$(blkid -o value -s UUID "$access_dev" 2>/dev/null || true)"
    [ -n "$dev" ] && [ -n "$uuid" ] || continue

    case "$fstype" in
        vfat|fat|msdos)
            # EFI System Partition: look for Windows Boot Manager.
            case "$windows_esp_uuids" in
                *" $uuid "*) continue ;;
            esac
            mount_dir="$WORK/$(basename "$dev")"
            mkdir -p "$mount_dir"
            if ! mount -o ro "$access_dev" "$mount_dir" 2>/dev/null; then
                log "skip $dev: read-only mount failed"
                rmdir "$mount_dir" 2>/dev/null || true
                continue
            fi
            add_windows_entry "$mount_dir" "$uuid" "$(basename "$dev")" || true
            umount "$mount_dir" 2>/dev/null || true
            rmdir "$mount_dir" 2>/dev/null || true
            continue
            ;;
        xfs|ext4|ext3|ext2|btrfs) ;;
        *) continue ;;
    esac

    [ "$uuid" = "$new_boot_uuid" ] && continue
    case "$current_root_uuids" in
        *" $uuid "*) continue ;;
    esac
    mount_dir="$WORK/$(basename "$dev")"
    mkdir -p "$mount_dir"
    if ! mount -o ro "$access_dev" "$mount_dir" 2>/dev/null; then
        log "skip $dev: read-only mount failed"
        rmdir "$mount_dir" 2>/dev/null || true
        continue
    fi

    # A partition may be a dedicated /boot (loader/entries at its root) or a
    # root filesystem with /boot inside it (loader/entries under boot/).
    entries_found=""
    if compgen -G "$mount_dir/loader/entries/*.conf" >/dev/null; then
        entries_found="$mount_dir/loader/entries"
    elif compgen -G "$mount_dir/boot/loader/entries/*.conf" >/dev/null; then
        entries_found="$mount_dir/boot/loader/entries"
    fi
    if [ -z "$entries_found" ]; then
        umount "$mount_dir" 2>/dev/null || true
        rmdir "$mount_dir" 2>/dev/null || true
        continue
    fi

    pretty_name=""
    for release_file in "$mount_dir"/ostree/deploy/*/deploy/*.0/etc/os-release "$mount_dir/etc/os-release"; do
        [ -f "$release_file" ] || continue
        pretty_name="$(sed -n 's/^PRETTY_NAME=//p' "$release_file" | head -n 1 | sed 's/^"//;s/"$//')"
        [ -n "$pretty_name" ] && break
    done

    entry_count="$(compgen -G "$entries_found/*.conf" | wc -l)"
    for conf in "$entries_found"/*.conf; do
        [ -f "$conf" ] || continue
        title=""
        options=""
        linux_path=""
        initrds=()

        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in
                title\ *) title="${line#title }" ;;
                options\ *) options+=" ${line#options }" ;;
                linux\ *) linux_path="${line#linux }" ;;
                initrd\ *) initrds+=("${line#initrd }") ;;
            esac
        done <"$conf"

        [ -n "$linux_path" ] || continue
        [ "${#initrds[@]}" -gt 0 ] || continue

        # Never re-add the new installation itself.
        own_entry=0
        root_uuid=""
        for token in $options; do
            case "$token" in
                root=UUID=*)
                    root_uuid="${token#root=UUID=}"
                    case "$current_root_uuids" in
                        *" $root_uuid "*) own_entry=1 ;;
                    esac
                    ;;
                boot=UUID=*)
                    [ "${token#boot=UUID=}" = "$new_boot_uuid" ] && own_entry=1
                    ;;
            esac
        done
        [ "$own_entry" = 0 ] || continue

        case "$linux_path" in
            /*) kernel_source="$mount_dir$linux_path" ;;
            *) kernel_source="$mount_dir/$linux_path" ;;
        esac
        [ -f "$kernel_source" ] || kernel_source="$mount_dir/boot$linux_path"
        if [ ! -f "$kernel_source" ]; then
            log "skip $conf: kernel not found at $linux_path"
            continue
        fi

        staging_dir="$PREVIOUS_DIR/$uuid"
        mkdir -p "$staging_dir"
        kernel_base="$(basename "$linux_path")"
        if ! cp -f "$kernel_source" "$staging_dir/$kernel_base"; then
            log "skip $conf: cannot copy kernel"
            continue
        fi

        initrd_bases=""
        initrd_ok=1
        for initrd_path in "${initrds[@]}"; do
            case "$initrd_path" in
                /*) initrd_source="$mount_dir$initrd_path" ;;
                *) initrd_source="$mount_dir/$initrd_path" ;;
            esac
            [ -f "$initrd_source" ] || initrd_source="$mount_dir/boot$initrd_path"
            if [ ! -f "$initrd_source" ]; then
                log "skip $conf: initrd not found at $initrd_path"
                initrd_ok=0
                break
            fi
            initrd_base="$(basename "$initrd_path")"
            if ! cp -f "$initrd_source" "$staging_dir/$initrd_base"; then
                log "skip $conf: cannot copy initrd"
                initrd_ok=0
                break
            fi
            initrd_bases+=" $initrd_base"
        done
        [ "$initrd_ok" = 1 ] || continue

        label="${pretty_name:-$title}"
        if [ "$entry_count" -gt 1 ] || [ -z "$pretty_name" ]; then
            label="$title"
        fi
        [ -n "$label" ] || label="Linux"

        # Name the entry after the partition of the old root filesystem when
        # it can be resolved (especially useful when /boot is a separate
        # partition).  Fall back to the scanned device.
        label_dev="$(basename "$dev")"
        if [ -n "$root_uuid" ]; then
            resolved="$(lsblk -nrpo NAME,UUID 2>/dev/null | awk -v u="$root_uuid" '$2 == u {print $1; exit}')"
            [ -n "$resolved" ] && label_dev="$(basename "$resolved")"
        fi
        label="$(printf '%s (previous installation on %s)' "$label" "$label_dev" | tr -d "'")"

        {
            printf "menuentry '%s' --class zarya --class gnu-linux --class gnu --class os {\n" "$label"
            printf '    insmod part_gpt\n'
            printf '    insmod %s\n' "$boot_module"
            printf '    insmod search_fs_uuid\n'
            printf '    search --fs-uuid --set=root %s\n' "$new_boot_uuid"
            printf '    linux /zarya-previous/%s/%s%s\n' "$uuid" "$kernel_base" "$options"
            for initrd_base in $initrd_bases; do
                printf '    initrd /zarya-previous/%s/%s\n' "$uuid" "$initrd_base"
            done
            printf '}\n\n'
        } >>"$OUT_TMP"

        found=$((found + 1))
        log "added $dev entry: $label"
    done

    umount "$mount_dir" 2>/dev/null || true
    rmdir "$mount_dir" 2>/dev/null || true
done

if [ "$found" -eq 0 ]; then
    log "no previous BLS Linux or Windows systems found; boot menu left unchanged"
    cleanup_work
    exit 0
fi

mkdir -p "$GRUB_DIR"
{
    printf '# Managed by zarya-boot-integrate. Do not edit by hand.\n'
    printf '# The new installation keeps its BLS entry; previous systems are\n'
    printf '# listed here and appear after the firmware menu entry.\n'
    printf 'set timeout=10\n'
    printf 'set timeout_style=menu\n\n'
    cat "$OUT_TMP"
} >"$MANAGED_FILE"
chmod 0644 "$MANAGED_FILE"

hook='source $prefix/zarya-boot.cfg'
if [ ! -f "$CUSTOM_FILE" ]; then
    printf '%s\n' "$hook" >"$CUSTOM_FILE"
else
    grep -Fqx "$hook" "$CUSTOM_FILE" || printf '\n%s\n' "$hook" >>"$CUSTOM_FILE"
fi
chmod 0644 "$CUSTOM_FILE"

log "integrated $found menu entry(ies); $MANAGED_FILE is in place"
cleanup_work
exit 0
