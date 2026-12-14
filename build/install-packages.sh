#!/usr/bin/env bash
# Installs the packages listed in packages.txt (passed as $1).
#
# Anything built from a source package the image already ships (KDE, Qt, KF6...)
# is pinned to the exact build the image runs: the -devel packages must match
# it, or the Tahoe KWin effects and MangoOS apps are built against the wrong
# KDE. Bazzite version-locks KDE and can lag behind Fedora, so when Fedora's
# repos no longer carry that exact build it is fetched from Fedora's Koji.
set -euo pipefail

mapfile -t PKGS < <(grep -v '^\s*#' "$1" | grep -v '^\s*$')

# Source package -> "version-release" of everything installed in the image.
declare -A INSTALLED
while read -r srpm; do
    [[ $srpm =~ ^(.+)-([^-]+)-([^-]+)\.src\.rpm$ ]] && INSTALLED[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}-${BASH_REMATCH[3]}"
done < <(rpm -qa --qf '%{SOURCERPM}\n' | sort -u)

# Every version of those packages the repos offer.
declare -A AVAILABLE
while read -r nvra; do AVAILABLE[$nvra]=1; done < <(
    dnf5 -q repoquery --arch=x86_64,noarch --qf '%{name}-%{version}-%{release}.%{arch}\n' "${PKGS[@]}")

mkdir -p /tmp/koji
specs=()
declare -A RESOLVED
while read -r name src arch; do
    RESOLVED[$name]=1
    vr=${INSTALLED[$src]:-}
    if [[ -z $vr ]]; then specs+=("$name"); continue; fi      # nothing from this source ships in the image
    rpm -q "$name-$vr.$arch" &>/dev/null && continue           # already installed
    if [[ -n ${AVAILABLE[$name-$vr.$arch]:-} ]]; then specs+=("$name-$vr.$arch"); continue; fi
    v=${vr%-*}; r=${vr##*-}
    echo "Fetching $name-$vr.$arch from Koji (the repos no longer carry the image's build)"
    curl -fsSL --retry 3 -o "/tmp/koji/$name-$vr.$arch.rpm" \
        "https://kojipkgs.fedoraproject.org/packages/$src/$v/$r/$arch/$name-$vr.$arch.rpm"
    specs+=("/tmp/koji/$name-$vr.$arch.rpm")
done < <(dnf5 -q repoquery --latest-limit=1 --arch=x86_64,noarch \
             --qf '%{name} %{source_name} %{arch}\n' "${PKGS[@]}" | sort -u)

# A name the repos don't know at all would otherwise be skipped silently.
missing=()
for p in "${PKGS[@]}"; do
    [[ -n ${RESOLVED[$p]:-} ]] || rpm -q --whatprovides "$p" &>/dev/null || missing+=("$p")
done
if (( ${#missing[@]} )); then
    echo "!! Not found in any repo: ${missing[*]}"; exit 1
fi

rpm -qa --qf '%{NAME} %{EVR}\n' | sort > /tmp/rpms-before

# Lock everything the image ships to the version it ships while installing, so
# dependencies that aren't listed above (other -devel packages, libraries) are
# picked to match the image instead of upgrading it to newer Fedora builds.
# The image's own lock file is put back afterwards.
LOCKS=/etc/dnf/versionlock.toml
had_locks=0; [[ -f $LOCKS ]] && { cp -a "$LOCKS" /tmp/versionlock.toml.orig; had_locks=1; }
restore_locks() {
    if (( had_locks )); then mv -f /tmp/versionlock.toml.orig "$LOCKS"; else rm -f "$LOCKS"; fi
}
trap restore_locks EXIT
rpm -qa --qf '%{NAME}\n' | grep -vx gpg-pubkey | sort -u | xargs dnf5 -q versionlock add >/dev/null

(( ${#specs[@]} )) && dnf5 -y install --setopt=install_weak_deps=False "${specs[@]}"
restore_locks; trap - EXIT
rpm -qa --qf '%{NAME} %{EVR}\n' | sort > /tmp/rpms-after

# Names that were installed before and now have a version they didn't have.
# (Not join: packages installed more than once, like gpg-pubkey, would pair up
# every old version with every new one and look changed.)
changed=$(comm -13 /tmp/rpms-before /tmp/rpms-after | awk '{print $1}' | sort -u \
    | grep -Fxf <(awk '{print $1}' /tmp/rpms-before) | grep -vx gpg-pubkey || true)
rm -rf /tmp/koji /tmp/rpms-before /tmp/rpms-after
if [[ -n "$changed" ]]; then
    echo "!! Installing packages changed ones that ship in the image:"
    echo "$changed"
    if grep -qE '^(kwin|libplasma|plasma-|kdecoration|qt6-|kf6-|layer-shell)' <<<"$changed"; then
        echo "!! Refusing to build against different KDE/Qt versions than the image runs."
        exit 1
    fi
fi
