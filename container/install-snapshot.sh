#!/bin/bash
# Installs packages and their dependencies from one Arch Linux Archive snapshot: install-snapshot.sh DATE PACKAGE...
# The archive's mirror carries the snapshot's databases and every package, but not the packages under the snapshot's
# own paths, so the databases come from the snapshot and each package from the archive's per-package layout, which
# both hosts serve. A host serves one whole fetch, databases and packages; when it drops or stalls a connection mid-fetch
# the next host gets the next attempt, and each transfer retries its own transient errors first. Only the fetch is
# retried: the install itself reads the fetched cache, so a real install failure is reported once, not repeated.
set -euo pipefail
snapshot=$1
shift

fetch_from() {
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
        --connect-timeout 15 --speed-limit 1 --speed-time 30 --parallel --parallel-max 4 --config - || return
}

for attempt in 1 2 3; do
    for host in archive.archlinux.org umea.archive.pkgbuild.com; do
        echo "install-snapshot: attempt $attempt from $host" >&2
        if fetch_from "$host" "$@"; then
            pacman -Suu --noconfirm --needed "$@"
            find /var/cache/pacman/pkg -mindepth 1 -delete
            exit 0
        fi
    done
done
echo "no Arch Linux Archive host installed the $snapshot snapshot" >&2
exit 1
