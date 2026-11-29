#!/bin/bash
# Installs packages and their dependencies from one Arch Linux Archive snapshot: install-snapshot.sh DATE PACKAGE...
# The archive's mirror carries the snapshot's databases and every package, but not the packages under the snapshot's
# own paths, so the databases come from the snapshot and each package from the archive's per-package layout, which
# both hosts serve. A host serves one whole attempt, databases and packages; when it drops a connection mid-attempt
# the next host gets the next attempt, and each transfer retries its own transient errors first.
set -euo pipefail
snapshot=$1
shift

install_from() {
    local host=$1
    shift
    echo "Server = https://$host/repos/$snapshot/\$repo/os/\$arch" > /etc/pacman.d/mirrorlist
    pacman -Syy || return
    pacman -Suu --needed --print --print-format '%n %f' "$@" | while read -r name file; do
        for part in "$file" "$file.sig"; do
            printf 'url = "https://%s/packages/%.1s/%s/%s"\noutput = "/var/cache/pacman/pkg/%s"\n' \
                "$host" "$name" "$name" "$part" "$part"
        done
    done | curl --fail --silent --show-error --location --retry 5 --retry-all-errors --retry-delay 2 \
        --parallel --parallel-max 4 --config - || return
    pacman -Suu --noconfirm --needed "$@"
}

for attempt in 1 2 3; do
    for host in archive.archlinux.org umea.archive.pkgbuild.com; do
        echo "install-snapshot: attempt $attempt from $host" >&2
        if install_from "$host" "$@"; then
            find /var/cache/pacman/pkg -mindepth 1 -delete
            exit 0
        fi
    done
done
echo "no Arch Linux Archive host installed the $snapshot snapshot" >&2
exit 1
