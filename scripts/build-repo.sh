#!/bin/bash
# Build the site and the APT repository into _site/:
#   - the static site files (index.html, setup.sh, keyring...)
#   - debian/: packages from the newest releases of each project in
#     repos.conf, with Packages and Release indexes, signed with the key in
#     $GPG_KEY_ID (imported beforehand).
# Needs: gh (authenticated), apt-ftparchive (apt-utils), gpg.
# OFFLINE=1 uses releases already in dl/<owner>/<project>/<tag>/ (for tests).
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=_site
KEEP=${KEEP:-3}
ARCHES="amd64 arm64"
NAME_RE='^[a-z0-9][a-z0-9.+-]*$'

rm -rf "$OUT"
mkdir -p "$OUT/debian/pool" dl
cp index.html style.css setup.sh edupkg-archive-keyring.gpg edupkg-archive-keyring.asc "$OUT/"
touch "$OUT/.nojekyll"

state=$(git rev-parse HEAD 2>/dev/null || echo local)$'\n'
targets=$(mktemp)

grep -Ev '^\s*(#|$)' repos.conf | while read -r repo; do
    # Newest releases first; then copy oldest first, so that the newest
    # release wins when two releases contain the same file name.
    if [ "${OFFLINE:-}" = 1 ]; then
        ls -t "dl/$repo"
    else
        gh release list -R "$repo" --limit 100 --exclude-drafts --exclude-pre-releases \
            --json tagName,publishedAt --jq 'sort_by(.publishedAt) | reverse | .[].tagName'
    fi | head -n "$KEEP" | tac | while read -r tag; do
        dir="dl/$repo/$tag"
        mkdir -p "$dir"
        [ "${OFFLINE:-}" = 1 ] || gh release download "$tag" -R "$repo" -D "$dir" -p '*.deb' -p apt.env --skip-existing
        SUITE='' COMPONENT=''
        eval "$(grep -E '^(SUITE|COMPONENT)=[A-Za-z0-9.+-]+$' "$dir/apt.env")"
        [[ $SUITE =~ $NAME_RE && $COMPONENT =~ $NAME_RE ]] || { echo "$repo $tag: bad apt.env" >&2; exit 1; }
        mkdir -p "$OUT/debian/pool/$SUITE/$COMPONENT"
        cp "$dir"/*.deb "$OUT/debian/pool/$SUITE/$COMPONENT/"
        echo "$SUITE $COMPONENT" >> "$targets"
        echo "== $repo $tag -> $SUITE/$COMPONENT: $(ls "$dir"/*.deb | wc -l) packages"
    done
done

cd "$OUT/debian"
for suite in $(cut -d' ' -f1 "$targets" | sort -u); do
    components=$(awk -v s="$suite" '$1 == s { print $2 }' "$targets" | sort -u | xargs)
    for component in $components; do
        # All packages are "Architecture: all": list them for every
        # architecture, and in binary-all for clients that read it.
        for arch in $ARCHES all; do
            dir="dists/$suite/$component/binary-$arch"
            mkdir -p "$dir"
            apt-ftparchive packages "pool/$suite/$component" > "$dir/Packages"
            gzip -9kn "$dir/Packages"
            xz -9k "$dir/Packages"
        done
    done
    apt-ftparchive \
        -o APT::FTPArchive::Release::Origin=edupkg \
        -o APT::FTPArchive::Release::Label=edupkg \
        -o APT::FTPArchive::Release::Suite="$suite" \
        -o APT::FTPArchive::Release::Codename="$suite" \
        -o APT::FTPArchive::Release::Architectures="$ARCHES all" \
        -o APT::FTPArchive::Release::Components="$components" \
        -o APT::FTPArchive::Release::Description="edupkg: unofficial Debian packages for education" \
        release "dists/$suite" > "dists/$suite/Release.tmp"
    mv "dists/$suite/Release.tmp" "dists/$suite/Release"
    gpg --batch --yes --local-user "$GPG_KEY_ID" --clearsign -o "dists/$suite/InRelease" "dists/$suite/Release"
    gpg --batch --yes --local-user "$GPG_KEY_ID" -abs -o "dists/$suite/Release.gpg" "dists/$suite/Release"
    echo "== signed dists/$suite ($components)"
done

# Fingerprint of what was published, to skip redeploying when nothing changed.
state+=$(find pool -name '*.deb' -printf '%P %s\n' | sort)
printf '%s\n' "$state" | sha256sum | cut -d' ' -f1 > state.txt
echo "== state $(cat state.txt)"
