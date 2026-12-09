#!/usr/bin/env bash
# Shared recovery helpers for synthetic drills, not a production restore CLI.
fixture_recover_gzip() {
    local cipher=$1 destination=$2 partial
    [[ ! -e $destination && ! -L $destination ]] || return 1
    partial=$(mktemp "$work/.decrypt.XXXXXXXX")
    if ! "${gpg_cmd[@]}" --decrypt "$cipher" > "$partial" 2>/dev/null || ! gzip -t "$partial" 2>/dev/null; then
        rm -f -- "$partial"; return 1
    fi
    if ! ln -T -- "$partial" "$destination" 2>/dev/null; then rm -f -- "$partial"; return 1; fi
    rm -f -- "$partial"
}
fixture_download_member() {
    local requested=$1 destination=$2 line hash member expected='' count=0
    declare -A seen=()
    [[ $requested =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,179}\.gpg$ \
        && $destination =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,179}\.gpg$ \
        && ! -e $work/download/$destination && ! -L $work/download/$destination ]] || fail 'invalid recovery member destination'
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ ^([a-f0-9]{64})\ \ ([A-Za-z0-9][A-Za-z0-9._-]{0,179}\.gpg)$ ]] || fail 'invalid downloaded manifest entry'
        hash=${BASH_REMATCH[1]}; member=${BASH_REMATCH[2]}
        [[ ! -v seen[$member] ]] || fail 'duplicate downloaded manifest member'
        seen[$member]=1
        count=$((count + 1)); [[ $count -le 16 ]] || fail 'too many downloaded manifest entries'
        [[ $member != "$requested" ]] || expected=$hash
    done < "$work/download/manifest.sha256"
    [[ $expected =~ ^[a-f0-9]{64}$ ]] || fail 'recovery member missing from manifest'
    docker run "${runtime[@]}" --network "$network" -v "$work/restore.conf:/inputs/restore.conf:ro" \
        -v "$work/ca.crt:/inputs/ca.crt:ro" -v "$work/download:/download" --entrypoint rclone "$image" \
        copyto "offsite:napay-test/vps-a/napay/$expected-$requested" "/download/$destination" \
        --config /inputs/restore.conf --ca-cert /inputs/ca.crt --retries 1 --timeout 10s >/dev/null 2>&1
    [[ $(sha256sum "$work/download/$destination" | cut -d' ' -f1) == "$expected" ]] || fail 'downloaded member checksum mismatch'
}
